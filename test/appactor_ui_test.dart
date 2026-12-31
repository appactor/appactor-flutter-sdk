import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:appactor/appactor.dart';
import 'package:appactor/src/appactor_platform.dart';
import 'package:appactor/src/internal/method_names.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('appactor_flutter');
  final events = <String>[];
  final listenColdStarts = <bool>[];
  final calls = <({String method, Map<String, dynamic> payload})>[];
  Future<String> Function(String method, Map<String, dynamic> payload)?
      executeOverride;
  Future<void> Function()? listenOverride;

  Future<dynamic> handleCall(MethodCall call) async {
    if (call.method == 'listen') {
      events.add('listen');
      listenColdStarts.add((call.arguments as Map)['cold_start'] as bool);
      if (listenOverride != null) {
        await listenOverride!();
      }
      return null;
    }
    if (call.method != 'execute') return null;

    final args = Map<String, dynamic>.from(call.arguments as Map);
    final method = args['method'] as String;
    final payload = jsonDecode(args['json'] as String) as Map<String, dynamic>;
    events.add('execute:$method');
    calls.add((method: method, payload: payload));

    if (executeOverride != null) {
      return executeOverride!(method, payload);
    }

    switch (method) {
      case 'get_ui_bridge_info':
        return jsonEncode({
          'success': {
            'contract_version': 1,
            'sdk_version': '0.1.3',
            'platform': 'ios',
            'capabilities': ['modal_presentation', 'screen_events'],
          },
        });
      case 'check_ui_capabilities':
        return jsonEncode({
          'success': {'supported': true, 'missing': <String>[]},
        });
      case 'present_placement':
      case 'present_preview':
        return jsonEncode({
          'success': {'presentation_id': 'pres_1'},
        });
      case 'dismiss_screen':
        return jsonEncode({
          'success': {'dismissed': true},
        });
      case 'recover_presentation':
        return jsonEncode({
          'success': {'presentation_id': payload['presentation_id'], 'state': 'active'},
        });
      case 'complete_screen_action':
      case 'complete_url_open':
        return jsonEncode({
          'success': {'accepted': true},
        });
      default:
        return jsonEncode({'success': true});
    }
  }

  Future<void> emitNativeEvent(
    String name,
    Map<String, dynamic> payload,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final done = Completer<void>();
    messenger.handlePlatformMessage(
      channel.name,
      channel.codec.encodeMethodCall(
        MethodCall('event', {'name': name, 'json': jsonEncode(payload)}),
      ),
      (_) => done.complete(),
    );
    await done.future;
  }

  setUp(() async {
    events.clear();
    listenColdStarts.clear();
    calls.clear();
    executeOverride = null;
    listenOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handleCall);
    AppActorPlatform.resetStateForTest();
    AppActorUI.instance.resetForTesting();
  });

  tearDown(() {
    AppActorPlatform.resetStateForTest();
    AppActorUI.instance.resetForTesting();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('matches contract/bridge.json UI methods, events, and error codes', () {
    final raw = File('contract/bridge.json').readAsStringSync();
    final contract = jsonDecode(raw) as Map<String, dynamic>;
    final uiBridge = contract['ui_bridge'] as Map<String, dynamic>;

    expect(
      uiBridge['methods'],
      [
        MethodNames.getUiBridgeInfo,
        MethodNames.checkUiCapabilities,
        MethodNames.configureUi,
        MethodNames.preloadPlacement,
        MethodNames.presentPlacement,
        MethodNames.presentPreview,
        MethodNames.dismissScreen,
        MethodNames.registerScreenAction,
        MethodNames.unregisterScreenAction,
        MethodNames.completeScreenAction,
        MethodNames.setUrlOpenerEnabled,
        MethodNames.completeUrlOpen,
        MethodNames.recoverPresentation,
      ],
    );

    expect(
      uiBridge['events'],
      [
        'screen_event',
        'screen_action_requested',
        'screen_url_open_requested',
      ],
    );

    final errorCodes = uiBridge['error_codes'] as Map<String, dynamic>;
    expect(errorCodes['screen_not_configured'], AppActorError.codeScreenNotConfigured);
    expect(errorCodes['screen_timeout'], AppActorError.codeScreenTimeout);
    expect(errorCodes['screen_skipped'], AppActorError.codeScreenSkipped);
    expect(errorCodes['screen_already_presented'], AppActorError.codeScreenAlreadyPresented);
    expect(errorCodes['screen_no_presenter'], AppActorError.codeScreenNoPresenter);
    expect(errorCodes['screen_failed'], AppActorError.codeScreenFailed);
    expect(errorCodes['unsupported_capability'], AppActorError.codeUnsupportedCapability);
    expect(errorCodes['process_lost'], AppActorError.codeProcessLost);

    expect(const AppActorError(code: 3001, message: 'x').isScreenError, isTrue);
    expect(const AppActorError(code: 2001, message: 'x').isScreenError, isFalse);
    expect(const AppActorError(code: 3008, message: 'x').isSdkError, isTrue);
  });

  test('getBridgeInfo and checkCapabilities decode responses', () async {
    final info = await AppActorUI.instance.getBridgeInfo();
    expect(info.contractVersion, 1);
    expect(info.sdkVersion, '0.1.3');
    expect(info.platform, 'ios');
    expect(info.capabilities, ['modal_presentation', 'screen_events']);

    final check = await AppActorUI.instance.checkCapabilities(['modal_presentation']);
    expect(check.supported, isTrue);
    expect(check.missing, isEmpty);
    expect(calls.last.payload, {'required': ['modal_presentation']});
  });

  test('configure encodes fallback screens in strict base64 and validates inputs',
      () async {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    await AppActorUI.instance.configure(
      environment: AppActorScreenEnvironment.sandbox,
      appId: 'app_123',
      fallbackScreens: {'onboarding': bytes},
    );

    expect(calls.single.method, 'configure_ui');
    expect(calls.single.payload, {
      'environment': 'sandbox',
      'app_id': 'app_123',
      'fallback_screens': {'onboarding': base64Encode(bytes)},
    });

    await expectLater(
      AppActorUI.instance.configure(fallbackScreens: {'  ': bytes}),
      throwsArgumentError,
    );
    await expectLater(
      AppActorUI.instance.configure(fallbackScreens: {'home': Uint8List(0)}),
      throwsArgumentError,
    );
  });

  test('preloadPlacement validates arguments and normalizes attributes', () async {
    final date = DateTime.utc(2026, 5, 1, 12);
    await AppActorUI.instance.preloadPlacement(
      'paywall_main',
      attributes: {'tier': 'pro', 'signup': date},
      timeoutMs: 5000,
    );

    expect(calls.single.method, 'preload_placement');
    expect(calls.single.payload, {
      'placement_key': 'paywall_main',
      'attributes': {
        'tier': 'pro',
        'signup': {'value': date.toIso8601String(), 'valueType': 'date'},
      },
      'timeout_ms': 5000,
    });

    expect(
      () => AppActorUI.instance.preloadPlacement('   '),
      throwsArgumentError,
    );
    expect(
      () => AppActorUI.instance.preloadPlacement('home', timeoutMs: 0),
      throwsRangeError,
    );
    expect(
      () => AppActorUI.instance.preloadPlacement('home', timeoutMs: 3600001),
      throwsRangeError,
    );
  });

  test('presentPlacement awaits listen before execute and replays early events',
      () async {
    final listenCompleter = Completer<void>();
    final presentCompleter = Completer<String>();
    listenOverride = () => listenCompleter.future;
    executeOverride = (method, payload) {
      if (method == 'present_placement') return presentCompleter.future;
      return Future.value(jsonEncode({'success': true}));
    };

    final callbackEvents = <AppActorScreenEvent>[];
    final globalEvents = <(String?, AppActorScreenEventType)>[];
    final streamEvents = <AppActorScreenEvent>[];
    AppActorUI.instance.onEvent = (placementKey, event) {
      globalEvents.add((placementKey, event.type));
    };
    final sub = AppActorUI.instance.onScreenEvent.listen(streamEvents.add);

    final presentFuture = AppActorUI.instance.presentPlacement(
      'launch',
      attributes: {'step': 2},
      animated: false,
      onEvent: callbackEvents.add,
    );

    await pumpEventQueue();
    expect(events, ['listen']);
    expect(AppActorUI.instance.isPresenting, isFalse);

    listenCompleter.complete();
    await pumpEventQueue();
    expect(events, ['listen', 'execute:present_placement']);

    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_early',
      'type': 'presented',
    });
    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_early',
      'type': 'custom_action',
      'name': 'login_tapped',
      'payload': 'home',
    });
    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_early',
      'type': 'dismissed',
    });

    expect(callbackEvents, isEmpty);
    presentCompleter.complete(
      jsonEncode({
        'success': {'presentation_id': 'pres_early'},
      }),
    );

    await presentFuture;
    await pumpEventQueue();

    expect(AppActorUI.instance.isPresenting, isFalse);
    expect(
      callbackEvents.map((e) => e.type),
      [
        AppActorScreenEventType.presented,
        AppActorScreenEventType.customAction,
        AppActorScreenEventType.dismissed,
      ],
    );
    expect(callbackEvents[1].name, 'login_tapped');
    expect(callbackEvents[1].payload, 'home');
    expect(globalEvents, [
      ('launch', AppActorScreenEventType.presented),
      ('launch', AppActorScreenEventType.customAction),
      ('launch', AppActorScreenEventType.dismissed),
    ]);
    expect(
      streamEvents.map((e) => e.type),
      [
        AppActorScreenEventType.presented,
        AppActorScreenEventType.customAction,
        AppActorScreenEventType.dismissed,
      ],
    );
    await sub.cancel();
  });

  test('presentPreview emits unclaimed buffered events to stream when presentation fails', () async {
    final previewCompleter = Completer<String>();
    executeOverride = (method, payload) {
      if (method == 'present_preview') return previewCompleter.future;
      return Future.value(jsonEncode({'success': true}));
    };

    final globalEvents = <(String?, AppActorScreenEventType)>[];
    AppActorUI.instance.onEvent = (placementKey, event) {
      globalEvents.add((placementKey, event.type));
    };
    final streamEvents = <AppActorScreenEvent>[];
    final sub = AppActorUI.instance.onScreenEvent.listen(streamEvents.add);

    final previewFuture = AppActorUI.instance.presentPreview('tok_123');
    await pumpEventQueue();

    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_fail',
      'type': 'presented',
    });
    previewCompleter.complete(
      jsonEncode({
        'error': {'code': 3006, 'message': 'Failed'},
      }),
    );

    await expectLater(
      previewFuture,
      throwsA(
        isA<AppActorError>()
            .having((e) => e.code, 'code', AppActorError.codeScreenFailed),
      ),
    );
    await pumpEventQueue();
    expect(
      streamEvents.map((e) => (e.presentationId, e.type)),
      [('pres_fail', AppActorScreenEventType.presented)],
    );
    expect(globalEvents, isEmpty);
    expect(AppActorUI.instance.isPresenting, isFalse);

    // Subsequent presentation with the same id must not see stale buffered events.
    executeOverride = (method, payload) async => jsonEncode({
          'success': {'presentation_id': 'pres_fail'},
        });
    final received = <AppActorScreenEvent>[];
    await AppActorUI.instance.presentPreview('tok_456', onEvent: received.add);
    await pumpEventQueue();
    expect(received, isEmpty);
    expect(AppActorUI.instance.isPresenting, isTrue);
    await sub.cancel();
  });

  test('event delivery order is local -> global -> stream and untracked skips global',
      () async {
    final order = <String>[];
    AppActorUI.instance.onEvent = (placementKey, event) {
      order.add('global:${placementKey ?? "null"}:${event.rawType}');
      if (event.type == AppActorScreenEventType.presented) {
        throw StateError('global boom');
      }
    };
    final sub = AppActorUI.instance.onScreenEvent.listen((event) {
      order.add('stream:${event.presentationId}:${event.rawType}');
    });

    await AppActorUI.instance.presentPreview(
      'tok_preview',
      onEvent: (event) {
        order.add('local:${event.rawType}');
        if (event.type == AppActorScreenEventType.presented) {
          throw StateError('local boom');
        }
      },
    );
    expect(AppActorUI.instance.isPresenting, isTrue);

    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_1',
      'type': 'presented',
    });
    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_1',
      'type': 'dismissed',
    });
    await emitNativeEvent('screen_event', {
      'presentation_id': 'untracked_99',
      'type': 'custom_action',
      'name': 'ping',
    });
    await pumpEventQueue();

    expect(AppActorUI.instance.isPresenting, isFalse);
    expect(order, [
      'local:presented',
      'global:null:presented',
      'stream:pres_1:presented',
      'local:dismissed',
      'global:null:dismissed',
      'stream:pres_1:dismissed',
      'stream:untracked_99:custom_action',
    ]);
    await sub.cancel();
  });

  test('answers_collected delivers typed answers to the presentation', () async {
    final received = <AppActorScreenEvent>[];
    await AppActorUI.instance.presentPlacement('survey', onEvent: received.add);
    const answers = {
      'choices': ['a', 'b'],
      'age': 25,
      'comment': null,
    };
    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_1',
      'type': 'answers_collected',
      'answers': answers,
    });
    await pumpEventQueue();

    final event = received.single;
    expect(event.type, AppActorScreenEventType.answersCollected);
    expect(event.type.wireValue, 'answers_collected');
    expect(event.answers, answers);
    expect(AppActorScreenEvent.fromJson({'type': 'presented'}).answers, isNull);
  });

  test('screen actions receive collected answers or an empty map', () async {
    final contexts = <AppActorScreenActionContext>[];
    await AppActorUI.instance.registerScreenAction('submit', (context) {
      contexts.add(context);
      return const AppActorScreenCustomActionResult.completed();
    });
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'with_answers',
      'name': 'submit',
      'answers': {'opt_in': true, 'comment': null},
    });
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'without_answers',
      'name': 'submit',
    });
    await pumpEventQueue();

    expect(contexts.first.answers, {'opt_in': true, 'comment': null});
    expect(contexts.last.answers, isEmpty);
    expect(contexts.last, const AppActorScreenActionContext(name: 'submit'));
    expect(contexts.first, isNot(contexts.last));
  });

  test('dismiss without tracking asks native to dismiss the active screen',
      () async {
    expect(await AppActorUI.instance.dismiss(), isTrue);
    expect(calls.single.method, 'dismiss_screen');
    expect(calls.single.payload, isEmpty);
    expect(AppActorUI.instance.isPresenting, isFalse);

    executeOverride = (_, _) async => jsonEncode({
      'success': {'dismissed': false},
    });
    expect(await AppActorUI.instance.dismiss(), isFalse);
  });

  test('dismiss targets the tracked presentation until dismissed', () async {
    var dismissResponse = jsonEncode({
      'success': {'dismissed': true},
    });
    executeOverride = (method, payload) async {
      switch (method) {
        case 'present_placement':
          return jsonEncode({
            'success': {'presentation_id': 'pres_a'},
          });
        case 'dismiss_screen':
          return dismissResponse;
        default:
          return jsonEncode({'success': true});
      }
    };

    final globalEvents = <(String?, AppActorScreenEventType)>[];
    final localEvents = <AppActorScreenEventType>[];
    AppActorUI.instance.onEvent = (placementKey, event) {
      globalEvents.add((placementKey, event.type));
    };

    await AppActorUI.instance.presentPlacement(
      'main',
      onEvent: (event) => localEvents.add(event.type),
    );
    expect(AppActorUI.instance.isPresenting, isTrue);

    // Native false and error keep entry tracked.
    dismissResponse = jsonEncode({
      'success': {'dismissed': false},
    });
    expect(await AppActorUI.instance.dismiss(), isFalse);
    expect(AppActorUI.instance.isPresenting, isTrue);

    dismissResponse = jsonEncode({
      'error': {'code': 3006, 'message': 'transient'},
    });
    expect(await AppActorUI.instance.dismiss(), isFalse);
    expect(AppActorUI.instance.isPresenting, isTrue);

    // Native true still keeps entry until dismissed event arrives.
    dismissResponse = jsonEncode({
      'success': {'dismissed': true},
    });
    calls.clear();
    expect(await AppActorUI.instance.dismiss(), isTrue);
    expect(calls.single.method, 'dismiss_screen');
    expect(calls.single.payload, {'presentation_id': 'pres_a'});
    expect(AppActorUI.instance.isPresenting, isTrue);

    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_a',
      'type': 'dismissed',
    });
    expect(AppActorUI.instance.isPresenting, isFalse);
    expect(localEvents, [AppActorScreenEventType.dismissed]);
    expect(globalEvents, [('main', AppActorScreenEventType.dismissed)]);
  });

  for (final failure in ['error', 'dismissed: false']) {
    test('auto-dismiss retries on the next restore after $failure', () async {
      await AppActorUI.instance.presentPlacement('main');
      calls.clear();
      executeOverride = (_, _) async => jsonEncode({
        if (failure == 'error')
          'error': {'code': 3006, 'message': 'transient'}
        else
          'success': {'dismissed': false},
      });
      await emitNativeEvent('screen_event', {
        'presentation_id': 'pres_1',
        'type': 'purchase',
        'outcome': 'success',
      });
      await pumpEventQueue();
      expect(calls.single.method, 'dismiss_screen');

      executeOverride = null;
      await emitNativeEvent('screen_event', {
        'presentation_id': 'pres_1',
        'type': 'restore',
        'outcome': 'success',
        'active_entitlement_count': 1,
      });
      await pumpEventQueue();
      expect(calls, hasLength(2));
      expect(calls.last.method, 'dismiss_screen');
      expect(calls.last.payload, {'presentation_id': 'pres_1'});
    });
  }

  test('dismissOnPurchase handles purchase and restore outcomes and delivers event before dismiss_screen',
      () async {
    Future<void> runCase({
      required String placementKey,
      required bool dismissOnPurchase,
      required List<Map<String, dynamic>> nativeEvents,
      required bool shouldDismiss,
    }) async {
      AppActorUI.instance.resetForTesting();
      calls.clear();
      final order = <String>[];

      executeOverride = (method, payload) async {
        if (method == 'present_placement') {
          return jsonEncode({
            'success': {'presentation_id': 'pres_case'},
          });
        }
        if (method == 'dismiss_screen') {
          order.add('dismiss_screen:${payload['presentation_id']}');
          return jsonEncode({
            'success': {'dismissed': true},
          });
        }
        return jsonEncode({'success': true});
      };

      final globalEvents = <(String?, AppActorScreenEventType)>[];
      AppActorUI.instance.onEvent = (key, event) {
        order.add('global:${key ?? "null"}:${event.rawType}');
        globalEvents.add((key, event.type));
      };
      final localEvents = <AppActorScreenEventType>[];
      final sub = AppActorUI.instance.onScreenEvent.listen((event) {
        order.add('stream:${event.rawType}');
      });

      await AppActorUI.instance.presentPlacement(
        placementKey,
        dismissOnPurchase: dismissOnPurchase,
        onEvent: (event) {
          order.add('local:${event.rawType}');
          localEvents.add(event.type);
        },
      );

      for (final nativeEvent in nativeEvents) {
        await emitNativeEvent('screen_event', {
          'presentation_id': 'pres_case',
          ...nativeEvent,
        });
      }
      await pumpEventQueue();

      final dismissCalls =
          calls.where((c) => c.method == 'dismiss_screen').toList();
      if (shouldDismiss) {
        expect(dismissCalls, hasLength(1));
        expect(dismissCalls.single.payload, {'presentation_id': 'pres_case'});
        final firstType = nativeEvents.first['type'] as String;
        expect(
          order.indexOf('local:$firstType') <
              order.indexOf('global:$placementKey:$firstType'),
          isTrue,
        );
        expect(
          order.indexOf('global:$placementKey:$firstType') <
              order.indexOf('stream:$firstType'),
          isTrue,
        );
        expect(
          order.indexOf('stream:$firstType') <
              order.indexOf('dismiss_screen:pres_case'),
          isTrue,
        );
        // Entry stays tracked until native emits dismissed.
        expect(AppActorUI.instance.isPresenting, isTrue);

        await emitNativeEvent('screen_event', {
          'presentation_id': 'pres_case',
          'type': 'dismissed',
        });
        await pumpEventQueue();
        expect(AppActorUI.instance.isPresenting, isFalse);
        expect(localEvents.last, AppActorScreenEventType.dismissed);
        expect(
          globalEvents.last,
          (placementKey, AppActorScreenEventType.dismissed),
        );
      } else {
        expect(dismissCalls, isEmpty);
        expect(AppActorUI.instance.isPresenting, isTrue);
      }

      await sub.cancel();
    }

    // Purchase outcomes
    await runCase(
      placementKey: 'paywall_ok',
      dismissOnPurchase: true,
      nativeEvents: [
        {'type': 'purchase', 'outcome': 'success'},
        {'type': 'purchase', 'outcome': 'queued'},
      ],
      shouldDismiss: true,
    );
    await runCase(
      placementKey: 'paywall_queued',
      dismissOnPurchase: true,
      nativeEvents: [
        {'type': 'purchase', 'outcome': 'queued'},
      ],
      shouldDismiss: true,
    );
    await runCase(
      placementKey: 'paywall_disabled',
      dismissOnPurchase: false,
      nativeEvents: [
        {'type': 'purchase', 'outcome': 'success'},
      ],
      shouldDismiss: false,
    );
    for (final outcome in ['cancelled', 'failed', 'pending']) {
      await runCase(
        placementKey: 'paywall_$outcome',
        dismissOnPurchase: true,
        nativeEvents: [
          {'type': 'purchase', 'outcome': outcome},
        ],
        shouldDismiss: false,
      );
    }

    // Restore outcomes
    await runCase(
      placementKey: 'restore_count',
      dismissOnPurchase: true,
      nativeEvents: [
        {'type': 'restore', 'outcome': 'success', 'active_entitlement_count': 1},
      ],
      shouldDismiss: true,
    );
    await runCase(
      placementKey: 'restore_keys',
      dismissOnPurchase: true,
      nativeEvents: [
        {
          'type': 'restore',
          'outcome': 'success',
          'active_entitlement_count': 0,
          'active_entitlement_keys': ['pro'],
        },
      ],
      shouldDismiss: true,
    );
    await runCase(
      placementKey: 'restore_empty',
      dismissOnPurchase: true,
      nativeEvents: [
        {
          'type': 'restore',
          'outcome': 'success',
          'active_entitlement_count': 0,
          'active_entitlement_keys': <String>[],
        },
      ],
      shouldDismiss: false,
    );
    await runCase(
      placementKey: 'restore_failed',
      dismissOnPurchase: true,
      nativeEvents: [
        {'type': 'restore', 'outcome': 'failed', 'active_entitlement_count': 2},
      ],
      shouldDismiss: false,
    );
    await runCase(
      placementKey: 'restore_no_purchases',
      dismissOnPurchase: true,
      nativeEvents: [
        {'type': 'restore', 'outcome': 'no_purchases'},
      ],
      shouldDismiss: false,
    );
  });

  test('configure after reset reconnects without a cold start', () async {
    await AppActor.instance.configure('pk_test');
    await AppActorPlatform.ensureListening();
    await AppActor.instance.reset();
    await AppActor.instance.configure('pk_test');

    expect(listenColdStarts, [true, false]);
  });

  test('global onEvent survives configure and reset, and clears in resetForTesting',
      () async {
    final globalEvents = <(String?, AppActorScreenEventType)>[];
    AppActorUI.instance.onEvent = (placementKey, event) {
      globalEvents.add((placementKey, event.type));
    };
    await AppActorUI.instance.registerScreenAction(
      'open_help',
      (ctx) => const AppActorScreenCustomActionResult.completed(value: 'ok'),
    );

    await AppActorUI.instance.configure(
      environment: AppActorScreenEnvironment.sandbox,
    );
    await AppActorUI.instance.presentPlacement('main');
    expect(AppActorUI.instance.isPresenting, isTrue);

    await AppActor.instance.reset();
    expect(AppActorUI.instance.isPresenting, isFalse);

    await AppActorUI.instance.presentPlacement('after_reset');
    await emitNativeEvent('screen_event', {
      'presentation_id': 'pres_1',
      'type': 'presented',
    });
    expect(globalEvents, [('after_reset', AppActorScreenEventType.presented)]);

    calls.clear();
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'call_after_reset',
      'action_id': 'act_1',
      'name': 'open_help',
      'screen_id': 'scr_1',
      'params': {'section': 'billing'},
      'payload': null,
    });
    await pumpEventQueue();

    expect(calls.single.method, 'complete_screen_action');
    expect(calls.single.payload, {
      'call_id': 'call_after_reset',
      'action_id': 'act_1',
      'status': 'completed',
      'value': 'ok',
    });

    AppActorUI.instance.resetForTesting();
    expect(AppActorUI.instance.onEvent, isNull);
  });

  test('requests without handlers complete immediately', () async {
    await AppActorPlatform.ensureListening();
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'call_foreign',
      'action_id': 'act_foreign',
      'name': 'foreign_action',
    });
    await emitNativeEvent('screen_url_open_requested', {
      'call_id': 'url_missing',
      'url': 'myapp://upgrade',
    });
    await pumpEventQueue();

    expect(calls, hasLength(2));
    expect(calls.first.method, 'complete_screen_action');
    expect(calls.first.payload, {
      'call_id': 'call_foreign',
      'action_id': 'act_foreign',
      'status': 'unavailable',
    });
    expect(calls.last.method, 'complete_url_open');
    expect(calls.last.payload, {'call_id': 'url_missing', 'opened': false});
  });

  test('failed action replacement restores the previous handler', () async {
    await AppActorUI.instance.registerScreenAction(
      'open_help',
      (_) => const AppActorScreenCustomActionResult.completed(value: 'original'),
    );
    executeOverride = (_, _) async => jsonEncode({
      'error': {'code': 2003, 'message': 'Registration failed'},
    });
    await expectLater(
      AppActorUI.instance.registerScreenAction(
        ' open_help ',
        (_) => const AppActorScreenCustomActionResult.cancelled(),
      ),
      throwsA(isA<AppActorError>()),
    );
    executeOverride = null;
    calls.clear();
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'call_retry',
      'name': 'open_help',
    });
    await pumpEventQueue();

    expect(calls.single.method, 'complete_screen_action');
    expect(calls.single.payload, {
      'call_id': 'call_retry',
      'status': 'completed',
      'value': 'original',
    });
  });

  test('correlated action and URL callbacks handle success and errors', () async {
    await AppActorUI.instance.registerScreenAction('ok_action', (ctx) {
      expect(ctx.params, {'k': 'v'});
      expect(ctx.screenId, 'scr_1');
      return const AppActorScreenCustomActionResult.completed(value: 'done');
    });
    await AppActorUI.instance.registerScreenAction('throw_action', (ctx) {
      throw StateError('boom');
    });
    await AppActorUI.instance.registerUrlOpener((req) async {
      if (req.url.contains('fail')) throw Exception('cannot open');
      return req.isDeepLink;
    });

    expect(events.first, 'listen');
    calls.clear();

    await emitNativeEvent('screen_action_requested', {
      'call_id': 'call_ok',
      'action_id': 'act_ok',
      'name': 'ok_action',
      'screen_id': 'scr_1',
      'params': {'k': 'v'},
      'payload': '{"k":"v"}',
    });
    await emitNativeEvent('screen_action_requested', {
      'call_id': 'call_err',
      'action_id': 'act_err',
      'name': 'throw_action',
      'screen_id': null,
      'params': <String, dynamic>{},
      'payload': null,
    });
    await emitNativeEvent('screen_url_open_requested', {
      'call_id': 'url_ok',
      'url': 'myapp://upgrade',
      'is_deep_link': true,
      'screen_id': null,
    });
    await emitNativeEvent('screen_url_open_requested', {
      'call_id': 'url_err',
      'url': 'https://fail.example',
      'is_deep_link': false,
      'screen_id': null,
    });
    await pumpEventQueue();

    expect(calls, hasLength(4));
    expect(calls[0].method, 'complete_screen_action');
    expect(calls[0].payload, {
      'call_id': 'call_ok',
      'action_id': 'act_ok',
      'status': 'completed',
      'value': 'done',
    });
    expect(calls[1].method, 'complete_screen_action');
    expect(calls[1].payload['call_id'], 'call_err');
    expect(calls[1].payload['action_id'], 'act_err');
    expect(calls[1].payload['status'], 'failed');
    expect(calls[1].payload['message'], contains('boom'));

    expect(calls[2].method, 'complete_url_open');
    expect(calls[2].payload, {'call_id': 'url_ok', 'opened': true});
    expect(calls[3].method, 'complete_url_open');
    expect(calls[3].payload, {'call_id': 'url_err', 'opened': false});
  });

  test('parses iOS and Android explicit-null purchase and restore event payloads', () {
    final iosPurchase = AppActorScreenEvent.fromJson({
      'presentation_id': 'p_ios',
      'type': 'purchase',
      'outcome': 'success',
      'package_key': 'annual',
      'product_id': null,
      'transaction_id': 'tx_1',
      'active_entitlement_keys': null,
      'code': null,
      'message': null,
    });
    expect(iosPurchase.purchaseOutcome, AppActorScreenPurchaseOutcome.success);
    expect(iosPurchase.packageKey, 'annual');
    expect(iosPurchase.transactionId, 'tx_1');
    expect(iosPurchase.productId, isNull);
    expect(iosPurchase.activeEntitlementKeys, isNull);

    final androidPurchase = AppActorScreenEvent.fromJson({
      'presentation_id': 'p_and',
      'type': 'purchase',
      'outcome': 'failed',
      'package_key': null,
      'product_id': 'pro_yearly',
      'transaction_id': null,
      'active_entitlement_keys': null,
      'code': 'billing_error',
      'message': 'Declined',
    });
    expect(androidPurchase.purchaseOutcome, AppActorScreenPurchaseOutcome.failed);
    expect(androidPurchase.productId, 'pro_yearly');
    expect(androidPurchase.code, 'billing_error');
    expect(androidPurchase.message, 'Declined');

    final iosRestore = AppActorScreenEvent.fromJson({
      'presentation_id': 'p_ios',
      'type': 'restore',
      'outcome': 'cancelled',
      'active_entitlement_count': null,
      'active_entitlement_keys': null,
      'message': null,
    });
    expect(iosRestore.restoreOutcome, AppActorScreenRestoreOutcome.cancelled);
    expect(iosRestore.activeEntitlementCount, isNull);
    expect(iosRestore.activeEntitlementKeys, isNull);

    final androidRestore = AppActorScreenEvent.fromJson({
      'presentation_id': 'p_and',
      'type': 'restore',
      'outcome': 'success',
      'active_entitlement_count': 2,
      'active_entitlement_keys': ['plus', 'pro'],
      'message': null,
    });
    expect(androidRestore.restoreOutcome, AppActorScreenRestoreOutcome.success);
    expect(androidRestore.activeEntitlementCount, 2);
    expect(androidRestore.activeEntitlementKeys, ['plus', 'pro']);
  });

  test('reset during in-flight presentPreview dismisses late presentation id',
      () async {
    final previewCompleter = Completer<String>();
    executeOverride = (method, payload) {
      if (method == 'present_preview') return previewCompleter.future;
      if (method == 'dismiss_screen') {
        return Future.value(jsonEncode({
          'success': {'dismissed': true},
        }));
      }
      return Future.value(jsonEncode({'success': true}));
    };

    final presentFuture = AppActorUI.instance.presentPreview('tok_late');
    await pumpEventQueue();

    await AppActor.instance.reset();
    calls.clear();

    previewCompleter.complete(
      jsonEncode({
        'success': {'presentation_id': 'pres_late'},
      }),
    );

    await presentFuture;
    await pumpEventQueue();

    expect(AppActorUI.instance.isPresenting, isFalse);
    expect(calls.single.method, 'dismiss_screen');
    expect(calls.single.payload, {'presentation_id': 'pres_late'});
  });
}
