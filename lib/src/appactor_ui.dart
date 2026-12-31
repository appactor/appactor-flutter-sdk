import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'appactor_platform.dart';
import 'internal/method_names.dart';
import 'models/appactor_error.dart';
import 'models/attributes.dart';
import 'models/screen_events.dart';
import 'models/screen_models.dart';

typedef _ScreenActionHandler = FutureOr<AppActorScreenCustomActionResult>
    Function(AppActorScreenActionContext);
typedef _ScreenUrlOpener = FutureOr<bool> Function(AppActorScreenUrlRequest);

class _PresentationEntry {
  final String? placementKey;
  final bool dismissOnPurchase;
  final void Function(AppActorScreenEvent)? onEvent;
  bool autoDismissRequested = false;

  _PresentationEntry({
    required this.placementKey,
    required this.dismissOnPurchase,
    required this.onEvent,
  });
}

/// Clears active presentation tracking without removing app-wide callback handlers.
/// Internal — hidden from the public package export.
void clearAppActorUIPresentations() {
  AppActorUI._instance?._clearActivePresentations();
}

/// Entry point for presenting, preloading, and handling callbacks for AppActor screens.
class AppActorUI {
  static const int _minTimeoutMs = 1;
  static const int _maxTimeoutMs = 3600000;
  static const int _maxBufferedPresentationIds = 8;
  static const int _maxBufferedEventsPerId = 16;

  static AppActorUI? _instance;

  /// Shared singleton instance.
  static AppActorUI get instance => _instance ??= AppActorUI._();

  final StreamController<AppActorScreenEvent> _screenEventController =
      StreamController<AppActorScreenEvent>.broadcast();

  final Map<String, _PresentationEntry> _presentations = {};
  final Map<String, List<AppActorScreenEvent>> _bufferedEvents = {};
  int _pendingPresentations = 0;
  int _presentationGeneration = 0;

  final Map<String, _ScreenActionHandler> _actionHandlers = {};
  _ScreenUrlOpener? _urlOpener;

  /// Global callback invoked for tracked screen events.
  ///
  /// `placementKey` is `null` for preview presentations. Survives [configure]
  /// and presentation resets; cleared by [resetForTesting].
  void Function(String? placementKey, AppActorScreenEvent event)? onEvent;

  AppActorUI._() {
    AppActorPlatform.screenEvents.listen(_handleRawScreenEvent);
    AppActorPlatform.screenActionRequestedEvents
        .listen(_handleActionRequested);
    AppActorPlatform.screenUrlOpenRequestedEvents
        .listen(_handleUrlOpenRequested);
  }

  /// Whether an active tracked presentation currently exists.
  bool get isPresenting => _presentations.isNotEmpty;

  /// Broadcast stream of screen lifecycle, commerce, and action events.
  Stream<AppActorScreenEvent> get onScreenEvent =>
      _screenEventController.stream;

  /// Returns contract version, platform, SDK version, and supported capabilities.
  Future<AppActorUIBridgeInfo> getBridgeInfo() async {
    final result = await AppActorPlatform.execute(MethodNames.getUiBridgeInfo);
    return AppActorUIBridgeInfo.fromJson(result);
  }

  /// Checks whether the native screen bridge supports all [required] capabilities.
  Future<AppActorUICapabilityCheck> checkCapabilities(
    List<String> required,
  ) async {
    final result = await AppActorPlatform.execute(
      MethodNames.checkUiCapabilities,
      {'required': required},
    );
    return AppActorUICapabilityCheck.fromJson(result);
  }

  /// Configures native screen delivery environment and optional offline fallbacks.
  Future<void> configure({
    AppActorScreenEnvironment environment =
        AppActorScreenEnvironment.production,
    String? appId,
    Map<String, Uint8List>? fallbackScreens,
  }) async {
    Map<String, String>? encodedFallbacks;
    if (fallbackScreens != null) {
      encodedFallbacks = {};
      for (final entry in fallbackScreens.entries) {
        if (entry.key.trim().isEmpty) {
          throw ArgumentError.value(
            entry.key,
            'fallbackScreens',
            'Fallback screen placement keys must not be blank.',
          );
        }
        if (entry.value.isEmpty) {
          throw ArgumentError.value(
            entry.value,
            'fallbackScreens[${entry.key}]',
            'Fallback screen bytes must not be empty.',
          );
        }
        encodedFallbacks[entry.key] = base64Encode(entry.value);
      }
    }
    await AppActorPlatform.execute(MethodNames.configureUi, {
      'environment': environment.wireValue,
      if (appId != null) 'app_id': appId,
      if (encodedFallbacks != null) 'fallback_screens': encodedFallbacks,
    });
  }

  /// Preloads the screen resolved for [placementKey] without presenting it.
  Future<void> preloadPlacement(
    String placementKey, {
    Map<String, dynamic>? attributes,
    int? timeoutMs,
  }) async {
    _validateNonBlank(placementKey, 'placementKey');
    _validateTimeoutMs(timeoutMs);
    await AppActorPlatform.execute(MethodNames.preloadPlacement, {
      'placement_key': placementKey,
      if (attributes != null) 'attributes': _normalizeAttributes(attributes),
      if (timeoutMs != null) 'timeout_ms': timeoutMs,
    });
  }

  /// Resolves and presents the screen assigned to [placementKey].
  Future<void> presentPlacement(
    String placementKey, {
    Map<String, dynamic>? attributes,
    int? timeoutMs,
    bool? animated,
    bool dismissOnPurchase = true,
    void Function(AppActorScreenEvent)? onEvent,
  }) {
    _validateNonBlank(placementKey, 'placementKey');
    _validateTimeoutMs(timeoutMs);
    final normalizedAttributes =
        attributes != null ? _normalizeAttributes(attributes) : null;
    return _present(
      () => AppActorPlatform.execute(MethodNames.presentPlacement, {
        'placement_key': placementKey,
        if (normalizedAttributes != null) 'attributes': normalizedAttributes,
        if (timeoutMs != null) 'timeout_ms': timeoutMs,
        if (animated != null) 'animated': animated,
      }),
      placementKey: placementKey,
      dismissOnPurchase: dismissOnPurchase,
      onEvent: onEvent,
    );
  }

  /// Presents a preview screen from a preview token or link.
  Future<void> presentPreview(
    String tokenOrUrl, {
    int? timeoutMs,
    bool? animated,
    bool dismissOnPurchase = true,
    void Function(AppActorScreenEvent)? onEvent,
  }) {
    _validateNonBlank(tokenOrUrl, 'tokenOrUrl');
    _validateTimeoutMs(timeoutMs);
    return _present(
      () => AppActorPlatform.execute(MethodNames.presentPreview, {
        'token_or_url': tokenOrUrl,
        if (timeoutMs != null) 'timeout_ms': timeoutMs,
        if (animated != null) 'animated': animated,
      }),
      placementKey: null,
      dismissOnPurchase: dismissOnPurchase,
      onEvent: onEvent,
    );
  }

  /// Dismisses the active screen, even if Flutter lost track of it on restart.
  ///
  /// Returns `false` if the native bridge reports nothing was dismissed or
  /// if the bridge call fails.
  /// Tracking remains active until the native `dismissed` event arrives so
  /// callbacks still receive it.
  Future<bool> dismiss() async {
    final presentationId = _presentations.keys.lastOrNull;
    final entry = _presentations[presentationId];
    final Map<String, dynamic> result;
    try {
      result = await AppActorPlatform.execute(
        MethodNames.dismissScreen,
        {if (presentationId != null) 'presentation_id': presentationId},
      );
    } catch (_) {
      return false;
    }
    final dismissed = result['dismissed'] == true;
    if (dismissed && entry != null) {
      entry.autoDismissRequested = true;
    }
    return dismissed;
  }

  /// Registers a custom action [handler] for [name].
  Future<void> registerScreenAction(
    String name,
    FutureOr<AppActorScreenCustomActionResult> Function(
      AppActorScreenActionContext,
    ) handler,
  ) async {
    _validateNonBlank(name, 'name');
    final trimmed = name.trim();
    await AppActorPlatform.ensureListening();
    final previous = _actionHandlers[trimmed];
    _actionHandlers[trimmed] = handler;
    try {
      await AppActorPlatform.execute(
        MethodNames.registerScreenAction,
        {'name': trimmed},
      );
    } catch (_) {
      if (identical(_actionHandlers[trimmed], handler)) {
        if (previous == null) {
          _actionHandlers.remove(trimmed);
        } else {
          _actionHandlers[trimmed] = previous;
        }
      }
      rethrow;
    }
  }

  /// Unregisters the custom action handler for [name].
  Future<void> unregisterScreenAction(String name) async {
    _validateNonBlank(name, 'name');
    final trimmed = name.trim();
    _actionHandlers.remove(trimmed);
    await AppActorPlatform.execute(
      MethodNames.unregisterScreenAction,
      {'name': trimmed},
    );
  }

  /// Registers or clears the external URL and deep-link [handler].
  Future<void> registerUrlOpener(
    FutureOr<bool> Function(AppActorScreenUrlRequest)? handler,
  ) async {
    if (handler != null) {
      await AppActorPlatform.ensureListening();
      final previous = _urlOpener;
      _urlOpener = handler;
      try {
        await AppActorPlatform.execute(
          MethodNames.setUrlOpenerEnabled,
          {'enabled': true},
        );
      } catch (_) {
        if (identical(_urlOpener, handler)) {
          _urlOpener = previous;
        }
        rethrow;
      }
      return;
    }
    _urlOpener = null;
    await AppActorPlatform.execute(
      MethodNames.setUrlOpenerEnabled,
      {'enabled': false},
    );
  }

  /// Resets all presentation tracking and registered callback handlers for tests.
  @visibleForTesting
  void resetForTesting() {
    _clearActivePresentations();
    _actionHandlers.clear();
    _urlOpener = null;
    onEvent = null;
  }

  void _clearActivePresentations() {
    _presentationGeneration++;
    _presentations.clear();
    _bufferedEvents.clear();
    _pendingPresentations = 0;
  }

  Future<void> _present(
    Future<Map<String, dynamic>> Function() invoke, {
    required String? placementKey,
    required bool dismissOnPurchase,
    required void Function(AppActorScreenEvent)? onEvent,
  }) async {
    await AppActorPlatform.ensureListening();
    final generation = _presentationGeneration;
    _pendingPresentations++;
    try {
      final result = await invoke();
      final presentationId = result['presentation_id'] as String?;
      if (presentationId == null || presentationId.trim().isEmpty) {
        throw const AppActorError(
          code: AppActorError.codeInvalidJson,
          message: 'Missing presentation_id from native response',
        );
      }
      if (generation != _presentationGeneration) {
        unawaited(
          AppActorPlatform.execute(
            MethodNames.dismissScreen,
            {'presentation_id': presentationId},
          ).catchError((_) => <String, dynamic>{}),
        );
        return;
      }
      final entry = _PresentationEntry(
        placementKey: placementKey,
        dismissOnPurchase: dismissOnPurchase,
        onEvent: onEvent,
      );
      _presentations[presentationId] = entry;
      final buffered = _bufferedEvents.remove(presentationId);
      if (buffered != null) {
        for (final event in buffered) {
          _dispatchEventToEntry(event, entry);
        }
      }
    } finally {
      if (generation == _presentationGeneration) {
        if (_pendingPresentations > 0) {
          _pendingPresentations--;
        }
        if (_pendingPresentations == 0 && _bufferedEvents.isNotEmpty) {
          final remaining = _bufferedEvents.values
              .expand((events) => events)
              .toList();
          _bufferedEvents.clear();
          for (final event in remaining) {
            _screenEventController.add(event);
          }
        }
      }
    }
  }

  void _handleRawScreenEvent(Map<String, dynamic> data) {
    final event = AppActorScreenEvent.fromJson(data);
    if (event.presentationId.isEmpty) return;

    final entry = _presentations[event.presentationId];
    if (entry != null) {
      _dispatchEventToEntry(event, entry);
      return;
    }

    if (_pendingPresentations > 0) {
      final buffer = _bufferedEvents[event.presentationId];
      if (buffer != null) {
        if (buffer.length >= _maxBufferedEventsPerId) {
          buffer.removeAt(0);
        }
        buffer.add(event);
      } else {
        if (_bufferedEvents.length >= _maxBufferedPresentationIds) {
          _bufferedEvents.remove(_bufferedEvents.keys.first);
        }
        _bufferedEvents[event.presentationId] = [event];
      }
      return;
    }

    _screenEventController.add(event);
  }

  void _dispatchEventToEntry(
    AppActorScreenEvent event,
    _PresentationEntry entry,
  ) {
    if (event.type == AppActorScreenEventType.dismissed) {
      _presentations.remove(event.presentationId);
    }

    final localOnEvent = entry.onEvent;
    if (localOnEvent != null) {
      try {
        localOnEvent(event);
      } catch (e, st) {
        debugPrint('AppActorUI: onEvent callback threw: $e\n$st');
      }
    }

    final globalOnEvent = onEvent;
    if (globalOnEvent != null) {
      try {
        globalOnEvent(entry.placementKey, event);
      } catch (e, st) {
        debugPrint('AppActorUI: global onEvent callback threw: $e\n$st');
      }
    }

    _screenEventController.add(event);

    if (entry.dismissOnPurchase &&
        !entry.autoDismissRequested &&
        _shouldAutoDismiss(event)) {
      entry.autoDismissRequested = true;
      // Schedule after the stream's microtask so local -> global -> stream
      // completes before native dismiss_screen is invoked.
      scheduleMicrotask(() async {
        if (!identical(_presentations[event.presentationId], entry)) return;
        try {
          final result = await AppActorPlatform.execute(
            MethodNames.dismissScreen,
            {'presentation_id': event.presentationId},
          );
          if (result['dismissed'] == true) return;
        } catch (e, st) {
          debugPrint('AppActorUI: failed to auto-dismiss screen: $e\n$st');
        }
        if (identical(_presentations[event.presentationId], entry)) {
          entry.autoDismissRequested = false;
        }
      });
    }
  }

  static bool _shouldAutoDismiss(AppActorScreenEvent event) {
    switch (event.type) {
      case AppActorScreenEventType.purchase:
        return event.purchaseOutcome == AppActorScreenPurchaseOutcome.success ||
            event.purchaseOutcome == AppActorScreenPurchaseOutcome.queued;
      case AppActorScreenEventType.restore:
        if (event.restoreOutcome != AppActorScreenRestoreOutcome.success) {
          return false;
        }
        return (event.activeEntitlementCount ?? 0) > 0 ||
            (event.activeEntitlementKeys?.isNotEmpty ?? false);
      default:
        return false;
    }
  }

  Future<void> _handleActionRequested(Map<String, dynamic> data) async {
    final callId = data['call_id'] as String?;
    final actionId = data['action_id'] as String?;
    final name = data['name'] as String?;
    if (callId == null ||
        callId.trim().isEmpty ||
        name == null ||
        name.trim().isEmpty) {
      return;
    }
    final handler = _actionHandlers[name] ?? _actionHandlers[name.trim()];

    AppActorScreenCustomActionResult result;
    try {
      result = handler == null
          ? const AppActorScreenCustomActionResult.unavailable()
          : await handler(AppActorScreenActionContext.fromJson(data));
    } catch (e) {
      result = AppActorScreenCustomActionResult.failed(message: e.toString());
    }

    try {
      await AppActorPlatform.execute(MethodNames.completeScreenAction, {
        'call_id': callId,
        if (actionId != null && actionId.trim().isNotEmpty)
          'action_id': actionId,
        ...result.toJson(),
      });
    } catch (e, st) {
      debugPrint('AppActorUI: failed to complete screen action: $e\n$st');
    }
  }

  Future<void> _handleUrlOpenRequested(Map<String, dynamic> data) async {
    final callId = data['call_id'] as String?;
    final url = data['url'] as String?;
    if (callId == null || callId.trim().isEmpty || url == null) return;

    final handler = _urlOpener;
    bool opened;
    try {
      opened = handler != null &&
          await handler(AppActorScreenUrlRequest.fromJson(data));
    } catch (_) {
      opened = false;
    }

    try {
      await AppActorPlatform.execute(MethodNames.completeUrlOpen, {
        'call_id': callId,
        'opened': opened,
      });
    } catch (e, st) {
      debugPrint('AppActorUI: failed to complete URL open request: $e\n$st');
    }
  }

  static void _validateNonBlank(String value, String name) {
    if (value.trim().isEmpty) {
      throw ArgumentError.value(value, name, '$name must not be blank.');
    }
  }

  static void _validateTimeoutMs(int? timeoutMs) {
    if (timeoutMs == null) return;
    if (timeoutMs < _minTimeoutMs || timeoutMs > _maxTimeoutMs) {
      throw RangeError.range(
        timeoutMs,
        _minTimeoutMs,
        _maxTimeoutMs,
        'timeoutMs',
      );
    }
  }

  static Map<String, Object> _normalizeAttributes(
    Map<String, dynamic> attributes,
  ) {
    return attributes.map(
      (key, value) => MapEntry(
        key,
        normalizeAttributeValue(value, name: 'attributes[$key]'),
      ),
    );
  }
}
