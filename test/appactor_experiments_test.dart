import 'dart:convert';

import 'package:appactor_flutter/appactor_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('appactor_flutter');
  final recordedCalls = <MethodCall>[];
  late Map<String, dynamic> Function(String method, Map<String, dynamic> params)
  responseForMethod;

  setUp(() {
    recordedCalls.clear();
    responseForMethod = (method, params) => {'success': null};
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method != 'execute') return null;
          recordedCalls.add(call);
          final args = Map<String, dynamic>.from(call.arguments as Map);
          final method = args['method'] as String;
          final params =
              jsonDecode(args['json'] as String) as Map<String, dynamic>;
          return jsonEncode(responseForMethod(method, params));
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  List<String> wireMethods() => recordedCalls
      .map((c) => Map<String, dynamic>.from(c.arguments as Map))
      .map((a) => a['method'] as String)
      .toList();

  Map<String, dynamic> lastPayload() {
    final args = Map<String, dynamic>.from(recordedCalls.last.arguments as Map);
    return jsonDecode(args['json'] as String) as Map<String, dynamic>;
  }

  group('Experiments wire contract', () {
    test('AppActorExperimentAssignment parses an optional exposure token', () {
      final withToken = AppActorExperimentAssignment.fromJson({
        'exposure_token': 'token_1',
      });
      final withoutToken = AppActorExperimentAssignment.fromJson({});

      expect(withToken.exposureToken, 'token_1');
      expect(withoutToken.exposureToken, isNull);
      expect(withToken, isNot(equals(withoutToken)));
    });

    for (final reported in [true, false]) {
      test('trackExposure returns reported=$reported', () async {
        responseForMethod = (method, params) => {
          'success': {'reported': reported},
        };

        final result = await AppActor.instance.trackExposure('paywall_v2');

        expect(wireMethods(), ['track_experiment_exposure']);
        expect(lastPayload(), {'experiment_key': 'paywall_v2'});
        expect(result, reported);
      });
    }

    test('trackExposure defaults to false when reported is absent', () async {
      responseForMethod = (method, params) => {'success': {}};

      expect(await AppActor.instance.trackExposure('paywall_v2'), isFalse);
    });

    test(
      'getExperimentAssignment sends get_experiment_assignment and parses full assignment',
      () async {
        responseForMethod = (method, params) {
          if (method == 'get_experiment_assignment') {
            return {
              'success': {
                'experiment_id': 'exp_1',
                'experiment_key': params['experiment_key'],
                'variant_id': 'var_2',
                'variant_key': 'annual_first',
                'payload': {'headline': 'Save 40%'},
                'value_type': 'json',
                'assigned_at': '2026-12-08T12:00:00Z',
                'target': {
                  'type': 'offering',
                  'offering_id': 'off_annual',
                },
                'is_holdout': false,
                'exposure_mode': 'explicit',
                'should_report_exposure': true,
              },
            };
          }
          return {'success': null};
        };

        final assignment = await AppActor.instance.getExperimentAssignment(
          'paywall_layout',
        );

        expect(wireMethods(), ['get_experiment_assignment']);
        expect(lastPayload(), {'experiment_key': 'paywall_layout'});
        expect(assignment, isNotNull);
        expect(assignment!.experimentKey, 'paywall_layout');
        expect(assignment.variantKey, 'annual_first');
        expect(assignment.target?.type, 'offering');
        expect(assignment.target?.offeringId, 'off_annual');
        expect(assignment.isHoldout, isFalse);
        expect(assignment.exposureMode, 'explicit');
        expect(assignment.shouldReportExposure, isTrue);
      },
    );

    test(
      'getExperiment returns non-null wrapper when user is not enrolled',
      () async {
        responseForMethod = (method, params) => {'success': null};

        final experiment = await AppActor.instance.getExperiment(
          'missing_exp',
        );

        expect(wireMethods(), ['get_experiment_assignment']);
        expect(lastPayload(), {'experiment_key': 'missing_exp'});
        expect(experiment.experimentKey, 'missing_exp');
        expect(experiment.isEnrolled, isFalse);
        expect(experiment.variantKey, isNull);
        expect(experiment.target, isNull);
        expect(experiment.isHoldout, isFalse);
        expect(experiment.exposureMode, isNull);
        expect(experiment.shouldReportExposure, isFalse);
        expect(experiment.boolValue(defaultValue: true), isTrue);
      },
    );

    test('getExperiment wraps holdout assignment with screen target', () async {
      responseForMethod = (method, params) => {
        'success': {
          'experiment_id': 'exp_2',
          'experiment_key': 'onboarding_v3',
          'variant_id': 'var_holdout',
          'variant_key': 'holdout',
          'payload': false,
          'value_type': 'boolean',
          'assigned_at': '2026-12-08T12:00:00Z',
          'target': {
            'type': 'screen',
            'screen_revision_id': 'scr_rev_7',
          },
          'is_holdout': true,
          'exposure_mode': 'explicit',
          'should_report_exposure': false,
        },
      };

      final experiment = await AppActor.instance.getExperiment(
        'onboarding_v3',
      );

      expect(wireMethods(), ['get_experiment_assignment']);
      expect(lastPayload(), {'experiment_key': 'onboarding_v3'});
      expect(experiment.isEnrolled, isTrue);
      expect(experiment.isVariant('holdout'), isTrue);
      expect(experiment.isHoldout, isTrue);
      expect(experiment.target?.type, 'screen');
      expect(experiment.target?.screenRevisionId, 'scr_rev_7');
      expect(experiment.exposureMode, 'explicit');
      expect(experiment.shouldReportExposure, isFalse);
      expect(experiment.boolValue(defaultValue: true), isFalse);
    });
  });
}
