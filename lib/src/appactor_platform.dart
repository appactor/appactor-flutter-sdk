import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'models/appactor_error.dart';

class AppActorPlatform {
  static const _channel = MethodChannel('appactor_flutter');

  static final _customerInfoController =
      StreamController<Map<String, dynamic>>.broadcast();
  static final _receiptEventController =
      StreamController<Map<String, dynamic>>.broadcast();
  // Sync, so delivery stops the moment a listener cancels from its callback
  // (`.first`, `take`): whatever it hasn't been handed stays in
  // `_pendingPurchaseIntents` for the next one. A listener that pauses instead
  // (`await for` with `break`) has the ones queued behind the first discarded.
  // The microtask: `listen` hasn't returned the subscription yet in `onListen`.
  static final _purchaseIntentController =
      StreamController<Map<String, dynamic>>.broadcast(
    sync: true,
    onListen: () => scheduleMicrotask(_deliverPendingPurchaseIntents),
  );
  static final _deferredPurchaseController =
      StreamController<Map<String, dynamic>>.broadcast();
  // Sync so presentation state updates (such as early buffering and dismissal)
  // apply immediately in FIFO order before the next channel message settles.
  static final _screenEventController =
      StreamController<Map<String, dynamic>>.broadcast(sync: true);
  static final _screenActionRequestedController =
      StreamController<Map<String, dynamic>>.broadcast();
  static final _screenUrlOpenRequestedController =
      StreamController<Map<String, dynamic>>.broadcast();
  static final _identityTokenRequestedController =
      StreamController<Map<String, dynamic>>.broadcast();

  static Stream<Map<String, dynamic>> get customerInfoEvents =>
      _customerInfoController.stream;
  static Stream<Map<String, dynamic>> get receiptPipelineEvents =>
      _receiptEventController.stream;
  static Stream<Map<String, dynamic>> get purchaseIntentEvents =>
      _purchaseIntentController.stream;
  static Stream<Map<String, dynamic>> get deferredPurchaseEvents =>
      _deferredPurchaseController.stream;
  static Stream<Map<String, dynamic>> get screenEvents =>
      _screenEventController.stream;
  static Stream<Map<String, dynamic>> get screenActionRequestedEvents =>
      _screenActionRequestedController.stream;
  static Stream<Map<String, dynamic>> get screenUrlOpenRequestedEvents =>
      _screenUrlOpenRequestedController.stream;
  static Stream<Map<String, dynamic>> get identityTokenRequestedEvents =>
      _identityTokenRequestedController.stream;

  // The App Store hands an intent over once, and a broadcast stream drops events
  // no one listens to: an app that subscribes only on its paywall would lose the
  // intent a promoted purchase launched it with. They wait for a listener, capped
  // and expired like the native `PurchaseIntentStore`.
  static final _pendingPurchaseIntents =
      <({DateTime receivedAt, Map<String, dynamic> json})>[];
  static const _maxPendingPurchaseIntents = 10;
  static const _purchaseIntentTtl = Duration(minutes: 5);

  @visibleForTesting
  static DateTime Function() now = DateTime.now;

  static bool _initialized = false;
  static Future<void>? _listeningFuture;
  // A normal reset keeps the isolate's UI handlers alive. A hot restart does not.
  static bool _hasConnectedInIsolate = false;

  static void ensureInitialized() {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_handleNativeEvent);
    // Native sends events only to engines that ask.
    unawaited(ensureListening().catchError((_) {}));
  }

  /// Ensures the native event handler is attached and `'listen'` has completed.
  static Future<void> ensureListening() {
    if (!_initialized) {
      _initialized = true;
      _channel.setMethodCallHandler(_handleNativeEvent);
    }
    final existing = _listeningFuture;
    if (existing != null) return existing;
    final future = _channel.invokeMethod<void>('listen', {
      'cold_start': !_hasConnectedInIsolate,
    }).then<void>(
      (_) {
        _hasConnectedInIsolate = true;
      },
      onError: (Object error, StackTrace stackTrace) {
        _listeningFuture = null;
        if (error is MissingPluginException) {
          Error.throwWithStackTrace(
            AppActorError(
              code: AppActorError.codeNativeBridge,
              message: error.message ?? 'AppActor native plugin is missing',
            ),
            stackTrace,
          );
        }
        if (error is PlatformException) {
          Error.throwWithStackTrace(
            AppActorError(
              code: AppActorError.codeNativeBridge,
              message: error.message ?? 'Native call failed',
              detail: error.code,
            ),
            stackTrace,
          );
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _listeningFuture = future;
    return future;
  }

  static void resetState() {
    _initialized = false;
    _listeningFuture = null;
    _pendingPurchaseIntents.clear();
  }

  @visibleForTesting
  static void resetStateForTest() {
    resetState();
    _hasConnectedInIsolate = false;
  }

  static void _holdPurchaseIntent(Map<String, dynamic> json) {
    if (_pendingPurchaseIntents.length == _maxPendingPurchaseIntents) {
      _pendingPurchaseIntents.removeAt(0);
    }
    _pendingPurchaseIntents.add((receivedAt: now(), json: json));
    _deliverPendingPurchaseIntents();
  }

  static void _deliverPendingPurchaseIntents() {
    while (_pendingPurchaseIntents.isNotEmpty &&
        _purchaseIntentController.hasListener) {
      final intent = _pendingPurchaseIntents.removeAt(0);
      if (now().difference(intent.receivedAt) < _purchaseIntentTtl) {
        _purchaseIntentController.add(intent.json);
      }
    }
  }

  static Future<dynamic> _handleNativeEvent(MethodCall call) async {
    if (call.method != 'event') return;
    try {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      final name = args['name'] as String;
      if (name == 'sdk_log') {
        if (kDebugMode) {
          final data =
              jsonDecode(args['json'] as String) as Map<String, dynamic>;
          final level = (data['level'] as String? ?? 'info').toUpperCase();
          final category = data['category'] as String? ?? '';
          final message = data['message'] as String? ?? '';
          debugPrint('[AppActor/$level] $category: $message');
        }
        return;
      }
      final data = jsonDecode(args['json'] as String) as Map<String, dynamic>;
      switch (name) {
        case 'customer_info_updated':
          _customerInfoController.add(data);
        case 'receipt_pipeline_event':
          _receiptEventController.add(data);
        case 'purchase_intent_received':
          _holdPurchaseIntent(data);
        case 'deferred_purchase_resolved':
          _deferredPurchaseController.add(data);
        case 'screen_event':
          _screenEventController.add(data);
        case 'screen_action_requested':
          _screenActionRequestedController.add(data);
        case 'screen_url_open_requested':
          _screenUrlOpenRequestedController.add(data);
        case 'identity_token_requested':
          _identityTokenRequestedController.add(data);
      }
    } catch (e, st) {
      // Drop malformed native events to avoid crashing the isolate,
      // but log in debug mode so problems are not invisible.
      debugPrint('AppActor: failed to handle native event: $e\n$st');
    }
  }

  static Future<Map<String, dynamic>> execute(
    String method, [
    Map<String, dynamic>? params,
  ]) async {
    final json = params != null ? jsonEncode(params) : '{}';
    try {
      final response = await _channel.invokeMethod<String>('execute', {
        'method': method,
        'json': json,
      });
      if (response == null) {
        throw const AppActorError(
          code: AppActorError.codeNullResponse,
          message: 'Null response from native',
        );
      }
      final decoded = jsonDecode(response) as Map<String, dynamic>;
      if (decoded.containsKey('error')) {
        throw AppActorError.fromJson(decoded['error'] as Map<String, dynamic>);
      }
      final success = decoded['success'];
      if (success is Map<String, dynamic>) return success;
      return {'value': success};
    } on MissingPluginException catch (e) {
      throw AppActorError(
        code: AppActorError.codeNativeBridge,
        message: e.message ?? 'AppActor native plugin is missing',
      );
    } on PlatformException catch (e) {
      throw AppActorError(
        code: AppActorError.codeNativeBridge,
        message: e.message ?? 'Native call failed',
        detail: e.code,
      );
    } on FormatException catch (e) {
      throw AppActorError(
        code: AppActorError.codeInvalidJson,
        message: 'Invalid JSON from native',
        detail: e.message,
      );
    } on TypeError catch (e) {
      throw AppActorError(
        code: AppActorError.codeInvalidJson,
        message: 'Invalid response type from native',
        detail: e.toString(),
      );
    }
  }
}
