import 'dart:convert';
import 'dart:io';

import 'package:appactor/appactor.dart';
import 'package:appactor/src/appactor_platform.dart';
import 'package:flutter/foundation.dart'
    show TargetPlatform, debugDefaultTargetPlatformOverride;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final contract = jsonDecode(File('contract/bridge.json').readAsStringSync())
      as Map<String, dynamic>;
  const channel = MethodChannel('appactor_flutter');
  final recordedCalls = <MethodCall>[];

  Future<dynamic> handleCall(MethodCall call) async {
    if (call.method != 'execute') return null;

    final args = Map<String, dynamic>.from(call.arguments as Map);
    final method = args['method'] as String;
    recordedCalls.add(call);
    if (method == 'log_in') {
      return jsonEncode({
        'success': {'app_user_id': 'identified_user'},
      });
    }
    if (method == 'log_out') {
      return jsonEncode({
        'success': {'value': true},
      });
    }
    return jsonEncode({'success': null});
  }

  List<String> wireMethods() {
    return recordedCalls
        .map((call) => Map<String, dynamic>.from(call.arguments as Map))
        .map((args) => args['method'] as String)
        .toList();
  }

  Map<String, dynamic> executePayloadFor(String method) {
    final args = recordedCalls
        .map((call) => Map<String, dynamic>.from(call.arguments as Map))
        .firstWhere((entry) => entry['method'] == method);
    return jsonDecode(args['json'] as String) as Map<String, dynamic>;
  }

  List<Map<String, dynamic>> executePayloadsFor(String method) {
    return recordedCalls
        .map((call) => Map<String, dynamic>.from(call.arguments as Map))
        .where((entry) => entry['method'] == method)
        .map(
          (entry) =>
              jsonDecode(entry['json'] as String) as Map<String, dynamic>,
        )
        .toList();
  }

  setUp(() async {
    recordedCalls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handleCall);
    await AppActor.instance.reset();
    recordedCalls.clear();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('system keys stay reserved while unprefixed custom keys still work',
      () async {
    final attributes = {
      for (final key in ['manufacturer', 'osBuild', 'osApiLevel'])
        key: 'custom',
    };
    for (final key in attributes.keys) {
      await expectLater(AppActor.instance.setAttribute('\$$key', 'custom'),
          throwsArgumentError);
    }
    expect(recordedCalls, isEmpty);
    await AppActor.instance.setAttributes(attributes);
    expect(executePayloadFor('set_attributes'), {'attributes': attributes});
  });

  test('matches native null clears and error envelopes', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    final calls = <Map<String, dynamic>>[];
    int? error;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map;
      calls.add({
        'method': args['method'],
        'payload': jsonDecode(args['json'] as String)
      });
      return jsonEncode(error == null
          ? {'success': true}
          : {
              'error': {'code': error, 'message': 'Plugin error'}
            });
    });
    final sdk = AppActor.instance;
    await sdk.setEmail(null);
    await sdk.setDisplayName(null);
    await sdk.setPhoneNumber(null);
    await sdk.setIntegrationConsent(
      AppActorIntegrationConsentPurpose.attribution,
      AppActorIntegrationConsentDecision.granted,
    );
    await sdk.setIntegrationIdentifier(
      AppActorIntegrationIdentifier.appsFlyerId,
      'af123',
    );
    await sdk.setIntegrationIdentifiers({
      AppActorIntegrationIdentifier.appsFlyerId: 'af123',
    });
    await sdk.clearIntegrationIdentifier(
      AppActorIntegrationIdentifier.appsFlyerId,
    );
    await sdk.collectDeviceIdentifiers();
    expect(calls, contract['calls']);

    for (final rawEntry in contract['errors'] as List) {
      final entry = Map<String, dynamic>.from(rawEntry as Map);
      final method = entry['method'] as String;
      final payload = Map<String, dynamic>.from(entry['payload'] as Map);
      error = entry['code'] as int;
      calls.clear();
      await expectLater(
        AppActorPlatform.execute(method, payload),
        throwsA(isA<AppActorError>().having((e) => e.code, 'code', error)),
      );
      expect(calls, [
        {'method': method, 'payload': payload},
      ]);
    }
  });

  test(
    'removed third-party wire methods are absent from SDK sources and map 1003',
    () async {
      const removedWireMethods = [
        'enable_install_referrer',
        'set_push_token',
        'set_ad_consent',
        'collect_attribution_from_url',
        'collect_iab_tcf_consent',
        'update_attribution',
      ];
      final libSources = Directory('lib')
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .map((file) => file.readAsStringSync())
          .join('\n');

      for (final method in removedWireMethods) {
        expect(libSources.contains("'$method'"), isFalse, reason: method);
        expect(libSources.contains('"$method"'), isFalse, reason: method);
      }
      expect(
        libSources.contains("'enable_apple_search_ads_tracking'"),
        isTrue,
      );

      final calls = <Map<String, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        final args = call.arguments as Map;
        calls.add({
          'method': args['method'],
          'payload': jsonDecode(args['json'] as String),
        });
        return jsonEncode({
          'error': {'code': 1003, 'message': 'Unknown method'},
        });
      });

      for (final method in removedWireMethods) {
        calls.clear();
        await expectLater(
          AppActorPlatform.execute(method, const {}),
          throwsA(isA<AppActorError>().having((e) => e.code, 'code', 1003)),
        );
        expect(calls, [
          {'method': method, 'payload': <String, dynamic>{}},
        ]);
      }
    },
  );

  test(
    'setAttributes normalizes values and uses the set_attributes wire method',
    () async {
      await AppActor.instance.setAttributes({
        'plan': const AppActorAttributeValue.string('pro'),
        'age': const AppActorAttributeValue.number(42),
        'trial': const AppActorAttributeValue.boolean(true),
        'categories': const AppActorAttributeValue.stringList([
          'watch_faces',
          'widgets',
        ]),
        'flags': const AppActorAttributeValue.boolList([true, false]),
        'last_seen': DateTime.utc(2026, 5, 16, 12),
      });

      expect(wireMethods(), ['set_attributes']);
      expect(executePayloadFor('set_attributes'), {
        'attributes': {
          'plan': 'pro',
          'age': 42,
          'trial': true,
          'categories': ['watch_faces', 'widgets'],
          'flags': [true, false],
          'last_seen': {
            'value': '2026-05-16T12:00:00.000Z',
            'valueType': 'date',
          },
        },
      });
    },
  );

  test(
    'DateTime and bool-list values keep backend-compatible envelopes',
    () async {
      await AppActor.instance.setAttribute(
        'last_seen',
        DateTime.parse('2026-05-16T15:00:00+03:00'),
      );
      await AppActor.instance.setAttribute(
        'created_at',
        AppActorAttributeValue.dateTime(DateTime.utc(2026, 5, 16, 12, 30)),
      );
      await AppActor.instance.setAttribute(
        'flags',
        const AppActorAttributeValue.boolList([true, false, true]),
      );

      final payloads = executePayloadsFor('set_attribute');
      expect(payloads[0], {
        'key': 'last_seen',
        'value': {'value': '2026-05-16T12:00:00.000Z', 'valueType': 'date'},
      });
      expect(payloads[1], {
        'key': 'created_at',
        'value': {'value': '2026-05-16T12:30:00.000Z', 'valueType': 'date'},
      });
      expect(payloads[2], {
        'key': 'flags',
        'value': [true, false, true],
      });
    },
  );

  test(
    'single attribute APIs use custom key validation and expected payloads',
    () async {
      await AppActor.instance.setAttribute('tier', 'gold');
      await AppActor.instance.unsetAttribute('legacy_tier');

      expect(wireMethods(), ['set_attribute', 'unset_attribute']);
      expect(executePayloadFor('set_attribute'), {
        'key': 'tier',
        'value': 'gold',
      });
      expect(executePayloadFor('unset_attribute'), {'key': 'legacy_tier'});
    },
  );

  test('custom attributes reject nullable values before native call', () async {
    expect(
      AppActor.instance.setAttribute('nickname', null),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttributes({'nickname': null}),
      throwsA(isA<ArgumentError>()),
    );
    expect(recordedCalls, isEmpty);
  });

  test('profile helpers use native bridge methods', () async {
    await AppActor.instance.setEmail('user@example.com');
    await AppActor.instance.setDisplayName('Ada Lovelace');
    await AppActor.instance.setPhoneNumber('+15551234567');

    expect(wireMethods(), [
      'set_email',
      'set_display_name',
      'set_phone_number',
    ]);
    expect(executePayloadFor('set_email'), {'email': 'user@example.com'});
    expect(executePayloadFor('set_display_name'), {
      'display_name': 'Ada Lovelace',
    });
    expect(executePayloadFor('set_phone_number'), {
      'phone_number': '+15551234567',
    });

    expect(
      AppActor.instance.setEmail('bad-email'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setPhoneNumber('abc'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('custom attribute keys reject reserved prefixes and aliases', () async {
    expect(
      AppActor.instance.setAttribute('', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute(r'$email', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('appactor.source', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('integration.external_id', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('attConsentStatus', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('appVersion', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('platform', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('userCountry', 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttributes({'AppActor.source': 'x'}),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('x' * 65, 'x'),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('bad key', 'x'),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('attribute values reject backend-incompatible shapes', () async {
    expect(
      AppActor.instance.setAttribute('score', double.nan),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttributes({
        'nested': {'value': true},
      }),
      throwsA(isA<ArgumentError>()),
    );
    expect(
      AppActor.instance.setAttribute('mixed_array', ['a', 1]),
      throwsA(isA<ArgumentError>()),
    );
  });

  test('integration enums round-trip wire values and reject unknown keys', () {
    const expectedIdentifiers = {
      AppActorIntegrationIdentifier.appsFlyerId: 'appsflyer_id',
      AppActorIntegrationIdentifier.adjustAdid: 'adjust_adid',
      AppActorIntegrationIdentifier.appMetricaDeviceId: 'appmetrica_device_id',
      AppActorIntegrationIdentifier.singularDeviceId: 'singular_device_id',
      AppActorIntegrationIdentifier.ga4AppInstanceId: 'ga4_app_instance_id',
      AppActorIntegrationIdentifier.amplitudeDeviceId: 'amplitude_device_id',
      AppActorIntegrationIdentifier.appMetricaProfileId:
          'appmetrica_profile_id',
      AppActorIntegrationIdentifier.branchDeveloperIdentity:
          'branch_developer_identity',
      AppActorIntegrationIdentifier.metaFbc: 'meta_fbc',
      AppActorIntegrationIdentifier.metaFbp: 'meta_fbp',
      AppActorIntegrationIdentifier.ga4ClientId: 'ga4_client_id',
      AppActorIntegrationIdentifier.oneSignalExternalId:
          'onesignal_external_id',
      AppActorIntegrationIdentifier.brazeExternalId: 'braze_external_id',
      AppActorIntegrationIdentifier.postHogDistinctId: 'posthog_distinct_id',
      AppActorIntegrationIdentifier.mixpanelDistinctId: 'mixpanel_distinct_id',
      AppActorIntegrationIdentifier.amplitudeUserId: 'amplitude_user_id',
    };
    expect(AppActorIntegrationIdentifier.values.length, 16);
    for (final entry in expectedIdentifiers.entries) {
      expect(entry.key.wireValue, entry.value);
      expect(
          AppActorIntegrationIdentifier.fromString(entry.value), entry.key);
      expect(
          AppActorIntegrationIdentifier.fromString(entry.key.name), entry.key);
    }
    for (final rejected in [
      null,
      'unknown',
      'idfa',
      'idfv',
      'gps_adid',
      'meta_external_id',
    ]) {
      expect(AppActorIntegrationIdentifier.fromString(rejected), isNull,
          reason: '$rejected');
    }

    expect(AppActorIntegrationConsentPurpose.attribution.wireValue,
        'attribution');
    expect(AppActorIntegrationConsentPurpose.advertising.wireValue,
        'advertising');
    expect(AppActorIntegrationConsentPurpose.analyticsIdentity.wireValue,
        'analytics_identity');
    for (final e in AppActorIntegrationConsentPurpose.values) {
      expect(AppActorIntegrationConsentPurpose.fromString(e.wireValue), e);
      expect(AppActorIntegrationConsentPurpose.fromString(e.name), e);
    }
    expect(AppActorIntegrationConsentPurpose.fromString(null), isNull);
    expect(AppActorIntegrationConsentPurpose.fromString('unknown'), isNull);

    for (final e in AppActorIntegrationConsentDecision.values) {
      expect(e.wireValue, e.name);
      expect(AppActorIntegrationConsentDecision.fromString(e.wireValue), e);
    }
    expect(AppActorIntegrationConsentDecision.fromString(null), isNull);
    expect(AppActorIntegrationConsentDecision.fromString('unknown'), isNull);

    for (final e in AppActorIntegrationEnvironment.values) {
      expect(e.wireValue, e.name);
      expect(AppActorIntegrationEnvironment.fromString(e.wireValue), e);
    }
    expect(AppActorIntegrationEnvironment.fromString(null), isNull);
    expect(AppActorIntegrationEnvironment.fromString('unknown'), isNull);
  });

  test('AppActorOptions serializes and compares integrationEnvironment', () {
    const empty = AppActorOptions();
    const sandbox = AppActorOptions(
      logLevel: AppActorLogLevel.debug,
      integrationEnvironment: AppActorIntegrationEnvironment.sandbox,
    );
    const sameSandbox = AppActorOptions(
      logLevel: AppActorLogLevel.debug,
      integrationEnvironment: AppActorIntegrationEnvironment.sandbox,
    );
    const prod = AppActorOptions(
      logLevel: AppActorLogLevel.debug,
      integrationEnvironment: AppActorIntegrationEnvironment.production,
    );

    expect(empty.toJson().containsKey('integration_environment'), isFalse);
    expect(sandbox.toJson(), {
      'log_level': 'debug',
      'integration_environment': 'sandbox',
    });
    expect(prod.toJson()['integration_environment'], 'production');
    expect(sandbox, sameSandbox);
    expect(sandbox.hashCode, sameSandbox.hashCode);
    expect(sandbox == prod, isFalse);
    expect(sandbox.toString(), contains('integrationEnvironment'));
  });

  test('integration helpers forward empty map and idfa values unchanged',
      () async {
    await AppActor.instance.setIntegrationIdentifiers({});
    await AppActor.instance.collectDeviceIdentifiers();
    await AppActor.instance.collectDeviceIdentifiers(
      idfa: '123e4567-e89b-12d3-a456-426614174000',
    );
    await AppActor.instance.collectDeviceIdentifiers(idfa: '');

    expect(wireMethods(), [
      'set_integration_identifiers',
      'collect_device_identifiers',
      'collect_device_identifiers',
      'collect_device_identifiers',
    ]);
    expect(executePayloadFor('set_integration_identifiers'), {
      'identifiers': <String, dynamic>{},
    });
    expect(executePayloadsFor('collect_device_identifiers'), [
      <String, dynamic>{},
      {'idfa': '123e4567-e89b-12d3-a456-426614174000'},
      {'idfa': ''},
    ]);
  });
}
