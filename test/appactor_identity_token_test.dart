import 'dart:async';
import 'dart:convert';

import 'package:appactor/appactor.dart';
import 'package:appactor/src/appactor_platform.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('appactor_flutter');
  final calls = <({String method, Map<String, dynamic> payload})>[];
  Future<String> Function(String method, Map<String, dynamic> payload)?
      executeOverride;

  Future<dynamic> handleCall(MethodCall call) async {
    if (call.method == 'listen') return null;
    if (call.method != 'execute') return null;

    final args = Map<String, dynamic>.from(call.arguments as Map);
    final method = args['method'] as String;
    final payload = jsonDecode(args['json'] as String) as Map<String, dynamic>;
    calls.add((method: method, payload: payload));

    if (executeOverride != null) {
      return executeOverride!(method, payload);
    }

    switch (method) {
      case 'log_in_with_identity_token':
        return jsonEncode({
          'success': {
            'app_user_id': 'jwt_user_42',
            'active_entitlement_keys': ['pro'],
          },
        });
      case 'set_identity_token_provider_enabled':
      case 'complete_identity_token_request':
      case 'configure':
      case 'reset':
        return jsonEncode({'success': true});
      default:
        return jsonEncode({'success': null});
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
    calls.clear();
    executeOverride = null;
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handleCall);
    AppActorPlatform.resetState();
    await AppActor.instance.reset();
    calls.clear();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('setIdentityTokenProvider handles token, null, error, and forceRefresh',
      () async {
    final seenForceRefresh = <bool>[];
    var step = 0;

    await AppActor.instance.setIdentityTokenProvider((forceRefresh) async {
      seenForceRefresh.add(forceRefresh);
      step++;
      if (step == 1) return 'tok_fresh';
      if (step == 2) return null;
      throw StateError('token fetch failed');
    });

    expect(calls.single.method, 'set_identity_token_provider_enabled');
    expect(calls.single.payload, {'enabled': true});
    calls.clear();

    await emitNativeEvent('identity_token_requested', {
      'call_id': 'c1',
      'force_refresh': false,
    });
    await emitNativeEvent('identity_token_requested', {
      'call_id': 'c2',
      'force_refresh': true,
    });
    await emitNativeEvent('identity_token_requested', {
      'call_id': 'c3',
    });
    await pumpEventQueue();

    expect(seenForceRefresh, [false, true, false]);
    expect(calls, hasLength(3));
    expect(calls[0].method, 'complete_identity_token_request');
    expect(calls[0].payload, {'call_id': 'c1', 'token': 'tok_fresh'});
    expect(calls[1].method, 'complete_identity_token_request');
    expect(calls[1].payload, {'call_id': 'c2', 'token': null});
    expect(calls[2].method, 'complete_identity_token_request');
    expect(calls[2].payload['call_id'], 'c3');
    expect(calls[2].payload['error'], 'Identity token provider failed');
    expect(calls[2].payload.containsKey('token'), isFalse);
  });

  test('setIdentityTokenProvider(null) clears provider and disables native',
      () async {
    var invoked = false;
    await AppActor.instance.setIdentityTokenProvider((_) async {
      invoked = true;
      return 'tok_never';
    });
    calls.clear();

    await AppActor.instance.setIdentityTokenProvider(null);
    expect(calls.single.method, 'set_identity_token_provider_enabled');
    expect(calls.single.payload, {'enabled': false});
    calls.clear();

    await emitNativeEvent('identity_token_requested', {
      'call_id': 'after_clear',
      'force_refresh': true,
    });
    await pumpEventQueue();

    expect(invoked, isFalse);
    expect(calls, isEmpty);
  });

  test('setIdentityTokenProvider rolls back local state on native error',
      () async {
    executeOverride = (method, payload) async {
      if (method == 'set_identity_token_provider_enabled') {
        return jsonEncode({
          'error': {'code': 2000, 'message': 'bridge rejected'},
        });
      }
      return jsonEncode({'success': true});
    };

    var invoked = false;
    await expectLater(
      AppActor.instance.setIdentityTokenProvider((_) async {
        invoked = true;
        return 'tok_fail';
      }),
      throwsA(isA<AppActorError>()),
    );
    calls.clear();

    await emitNativeEvent('identity_token_requested', {
      'call_id': 'after_rollback',
      'force_refresh': false,
    });
    await pumpEventQueue();

    expect(invoked, isFalse);
    expect(calls, isEmpty);
  });

  test('configure wires identityTokenProvider before native configure',
      () async {
    Future<String?> provider(bool forceRefresh) async => 'tok_cfg';
    final options = AppActorOptions(
      logLevel: AppActorLogLevel.info,
      identityTokenProvider: provider,
    );

    expect(options.toJson(), {'log_level': 'info'});
    expect(options.toString(), isNot(contains('Closure')));

    await AppActor.instance.configure('pk_test_123', options: options);

    expect(calls.map((c) => c.method).toList(), [
      'set_identity_token_provider_enabled',
      'configure',
    ]);
    expect(calls[0].payload, {'enabled': true});
    expect(
      Map<String, dynamic>.from(calls[1].payload['options'] as Map)
          .containsKey('identity_token_provider'),
      isFalse,
    );
  });

  test('configure rolls back provider when native configure fails', () async {
    executeOverride = (method, payload) async {
      if (method == 'configure') {
        return jsonEncode({
          'error': {'code': 2000, 'message': 'configure failed'},
        });
      }
      if (method == 'set_identity_token_provider_enabled' &&
          payload['enabled'] == false) {
        return jsonEncode({
          'error': {'code': 2000, 'message': 'disable failed'},
        });
      }
      return jsonEncode({'success': true});
    };

    var invoked = false;
    await expectLater(
      AppActor.instance.configure(
        'pk_test_123',
        options: AppActorOptions(
          identityTokenProvider: (_) async {
            invoked = true;
            return 'tok_cfg_fail';
          },
        ),
      ),
      throwsA(
        isA<AppActorError>()
            .having((e) => e.message, 'message', 'configure failed'),
      ),
    );

    expect(calls.map((c) => c.method).toList(), [
      'set_identity_token_provider_enabled',
      'configure',
      'set_identity_token_provider_enabled',
    ]);
    expect(calls[0].payload, {'enabled': true});
    expect(calls[2].payload, {'enabled': false});
    calls.clear();

    await emitNativeEvent('identity_token_requested', {
      'call_id': 'after_cfg_fail',
      'force_refresh': false,
    });
    await pumpEventQueue();

    expect(invoked, isFalse);
    expect(calls, isEmpty);
  });

  test('reset clears active identity token provider', () async {
    var invoked = false;
    await AppActor.instance.setIdentityTokenProvider((_) async {
      invoked = true;
      return 'tok_reset';
    });

    await AppActor.instance.reset();
    calls.clear();

    await emitNativeEvent('identity_token_requested', {
      'call_id': 'after_reset',
      'force_refresh': false,
    });
    await pumpEventQueue();

    expect(invoked, isFalse);
    expect(calls, isEmpty);
  });

  test('logInWithIdentityToken invokes native method and parses CustomerInfo',
      () async {
    final info = await AppActor.instance.logInWithIdentityToken();

    expect(calls.single.method, 'log_in_with_identity_token');
    expect(calls.single.payload, isEmpty);
    expect(info.appUserId, 'jwt_user_42');
    expect(info.hasActiveEntitlement('pro'), isTrue);
  });
}
