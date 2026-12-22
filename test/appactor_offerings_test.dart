import 'dart:convert';

import 'package:appactor_flutter/appactor_flutter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppActorPackage.lookupKey', () {
    test('fromJson parses valid snake_case lookup_key', () {
      final pkg = AppActorPackage.fromJson({
        'id': 'pkg_1',
        'lookup_key': 'pro_monthly',
        'package_type': 'monthly',
        'product_id': 'com.app.monthly',
      });

      expect(pkg.lookupKey, 'pro_monthly');
    });

    test('fromJson trims leading and trailing whitespace on lookup_key', () {
      final pkg = AppActorPackage.fromJson({
        'id': 'pkg_1',
        'lookup_key': '  \t pro_monthly \n ',
        'package_type': 'monthly',
        'product_id': 'com.app.monthly',
      });

      expect(pkg.lookupKey, 'pro_monthly');
    });

    test('fromJson handles null, absent, empty, and blank lookup_key without fallback', () {
      final cases = <String, Map<String, dynamic>>{
        'absent (iOS nil wire format)': {
          'id': 'pkg_monthly',
          'package_type': 'monthly',
          'product_id': 'com.app.monthly',
          'store_product_id': 'com.app.monthly.store',
          'display_name': 'Monthly',
          'server_id': 'srv_1',
        },
        'explicit null (Android null wire format)': {
          'id': 'pkg_monthly',
          'lookup_key': null,
          'package_type': 'monthly',
          'product_id': 'com.app.monthly',
        },
        'empty string': {
          'id': 'pkg_monthly',
          'lookup_key': '',
          'package_type': 'monthly',
          'product_id': 'com.app.monthly',
        },
        'blank whitespace string': {
          'id': 'pkg_monthly',
          'lookup_key': '   \t\r\n  ',
          'package_type': 'monthly',
          'product_id': 'com.app.monthly',
        },
      };

      for (final entry in cases.entries) {
        final pkg = AppActorPackage.fromJson(entry.value);
        expect(pkg.lookupKey, isNull, reason: entry.key);
        expect(pkg.id, 'pkg_monthly', reason: entry.key);
        expect(pkg.packageType, AppActorPackageType.monthly, reason: entry.key);
        expect(pkg.productId, 'com.app.monthly', reason: entry.key);
      }
    });

    test('fromJson safely ignores non-string lookup_key values', () {
      for (final raw in <Object?>[123, 45.6, true, <String, dynamic>{}, <dynamic>[]]) {
        final pkg = AppActorPackage.fromJson({
          'id': 'pkg_1',
          'lookup_key': raw,
          'product_id': 'com.app.monthly',
        });
        expect(pkg.lookupKey, isNull, reason: 'raw=${raw.runtimeType}');
      }
    });

    test('const constructor remains backward-compatible with optional lookupKey', () {
      const legacy = AppActorPackage(id: 'pkg_1', productId: 'com.app.monthly');
      expect(legacy.lookupKey, isNull);

      const keyed = AppActorPackage(
        id: 'pkg_1',
        lookupKey: 'pro_monthly',
        productId: 'com.app.monthly',
      );
      expect(keyed.lookupKey, 'pro_monthly');
    });

    test('equality, hashCode, and toString account for lookupKey', () {
      const a = AppActorPackage(
        id: 'pkg_1',
        lookupKey: 'pro_monthly',
        productId: 'com.app.monthly',
      );
      final fromPaddedJson = AppActorPackage.fromJson({
        'id': 'pkg_1',
        'lookup_key': '  pro_monthly  ',
        'product_id': 'com.app.monthly',
      });
      const differentKey = AppActorPackage(
        id: 'pkg_1',
        lookupKey: 'pro_annual',
        productId: 'com.app.monthly',
      );
      const noKey = AppActorPackage(
        id: 'pkg_1',
        productId: 'com.app.monthly',
      );
      final fromBlankJson = AppActorPackage.fromJson({
        'id': 'pkg_1',
        'lookup_key': '   ',
        'product_id': 'com.app.monthly',
      });

      expect(a, equals(fromPaddedJson));
      expect(a.hashCode, fromPaddedJson.hashCode);
      expect(a, isNot(equals(differentKey)));
      expect(a, isNot(equals(noKey)));
      expect(noKey, equals(fromBlankJson));
      expect(noKey.hashCode, fromBlankJson.hashCode);

      expect(a.toString(), contains('lookupKey: pro_monthly'));
      expect(noKey.toString(), contains('lookupKey: null'));
    });
  });

  group('AppActorOffering.packageForLookupKey', () {
    final offering = AppActorOffering.fromJson({
      'id': 'default',
      'display_name': 'Default',
      'is_current': true,
      'lookup_key': 'main',
      'packages': [
        {
          'id': 'pkg_monthly_id',
          'lookup_key': '  pro_monthly  ',
          'package_type': 'monthly',
          'product_id': 'com.app.monthly',
          'store_product_id': 'com.app.monthly.store',
          'server_id': 'srv_monthly',
        },
        {
          'id': 'pkg_annual_id',
          'lookup_key': 'pro_annual',
          'package_type': 'annual',
          'product_id': 'com.app.annual',
        },
        {
          'id': 'pkg_keyless_id',
          'lookup_key': null,
          'package_type': 'lifetime',
          'product_id': 'com.app.lifetime',
        },
      ],
    });

    test('returns exact match on normalized lookupKey', () {
      final monthly = offering.packageForLookupKey('pro_monthly');
      expect(monthly, isNotNull);
      expect(monthly!.id, 'pkg_monthly_id');
      expect(monthly.lookupKey, 'pro_monthly');

      final annual = offering.packageForLookupKey('pro_annual');
      expect(annual, isNotNull);
      expect(annual!.id, 'pkg_annual_id');
      expect(annual.lookupKey, 'pro_annual');
    });

    test('is case-sensitive and rejects unmatched keys without fallback', () {
      expect(offering.packageForLookupKey('PRO_MONTHLY'), isNull);
      expect(offering.packageForLookupKey('Pro_Monthly'), isNull);
      expect(offering.packageForLookupKey('nonexistent'), isNull);
    });

    test('rejects empty, blank, and whitespace-padded queries', () {
      expect(offering.packageForLookupKey(''), isNull);
      expect(offering.packageForLookupKey('   '), isNull);
      expect(offering.packageForLookupKey('\t\n'), isNull);
      expect(offering.packageForLookupKey(' pro_monthly'), isNull);
      expect(offering.packageForLookupKey('pro_monthly '), isNull);
      expect(offering.packageForLookupKey('  pro_monthly  '), isNull);
      expect(offering.packageForLookupKey('\tpro_annual\n'), isNull);
    });

    test('rejects empty/blank/padded queries even against manually constructed packages', () {
      const manualOffering = AppActorOffering(
        id: 'manual',
        displayName: 'Manual',
        packages: [
          AppActorPackage(
            id: 'p_empty',
            lookupKey: '',
            productId: 'com.app.empty',
          ),
          AppActorPackage(
            id: 'p_blank',
            lookupKey: '   ',
            productId: 'com.app.blank',
          ),
          AppActorPackage(
            id: 'p_padded',
            lookupKey: ' padded ',
            productId: 'com.app.padded',
          ),
        ],
      );

      expect(manualOffering.packageForLookupKey(''), isNull);
      expect(manualOffering.packageForLookupKey('   '), isNull);
      expect(manualOffering.packageForLookupKey(' padded '), isNull);
      expect(manualOffering.packageForLookupKey('padded'), isNull);
    });

    test('never falls back to id, packageType, productId, storeProductId, or serverId', () {
      // Fields belonging to keyed package
      expect(offering.packageForLookupKey('pkg_monthly_id'), isNull);
      expect(offering.packageForLookupKey('monthly'), isNull);
      expect(offering.packageForLookupKey('com.app.monthly'), isNull);
      expect(offering.packageForLookupKey('com.app.monthly.store'), isNull);
      expect(offering.packageForLookupKey('srv_monthly'), isNull);

      // Fields belonging to keyless package
      expect(offering.packageForLookupKey('pkg_keyless_id'), isNull);
      expect(offering.packageForLookupKey('lifetime'), isNull);
      expect(offering.packageForLookupKey('com.app.lifetime'), isNull);

      // Existing id/type helpers still work as before
      expect(offering.package('pkg_monthly_id')?.lookupKey, 'pro_monthly');
      expect(offering.packageFor(AppActorPackageType.lifetime)?.id, 'pkg_keyless_id');
    });

    test('returns null for legacy keyless cached offering payloads', () {
      final legacyOffering = AppActorOffering.fromJson({
        'id': 'legacy',
        'display_name': 'Legacy',
        'packages': [
          {
            'id': 'monthly',
            'package_type': 'monthly',
            'product_id': 'com.app.monthly',
          },
          {
            'id': 'annual',
            'package_type': 'annual',
            'product_id': 'com.app.annual',
          },
        ],
      });

      expect(legacyOffering.packages.every((p) => p.lookupKey == null), isTrue);
      expect(legacyOffering.packageForLookupKey('monthly'), isNull);
      expect(legacyOffering.packageForLookupKey('annual'), isNull);
      expect(legacyOffering.packageForLookupKey('com.app.monthly'), isNull);
      expect(legacyOffering.packageForLookupKey('anything'), isNull);
    });
  });

  group('Offerings bridge wire flow (getOfferings & getCachedOfferings)', () {
    const channel = MethodChannel('appactor_flutter');
    final recordedCalls = <MethodCall>[];
    late Map<String, dynamic> Function(String method) responseForMethod;

    setUp(() {
      recordedCalls.clear();
      responseForMethod = (_) => {'success': null};
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method != 'execute') return null;
            recordedCalls.add(call);
            final args = Map<String, dynamic>.from(call.arguments as Map);
            final method = args['method'] as String;
            return jsonEncode(responseForMethod(method));
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('getOfferings carries lookup_key for both iOS (omitted nil) and Android (explicit null)', () async {
      responseForMethod = (method) {
        if (method == 'get_offerings') {
          return {
            'success': {
              'current': {
                'id': 'off_1',
                'display_name': 'Main',
                'is_current': true,
                'lookup_key': 'main',
                'packages': [
                  {
                    'id': 'pkg_1',
                    'lookup_key': 'pro_monthly',
                    'package_type': 'monthly',
                    'product_id': 'com.app.monthly',
                    'offering_id': 'off_1',
                  },
                  {
                    'id': 'pkg_2',
                    'lookup_key': null,
                    'package_type': 'annual',
                    'product_id': 'com.app.annual',
                    'offering_id': 'off_1',
                  },
                  {
                    'id': 'pkg_3',
                    'package_type': 'lifetime',
                    'product_id': 'com.app.lifetime',
                    'offering_id': 'off_1',
                  },
                ],
              },
              'all': {
                'off_1': {
                  'id': 'off_1',
                  'display_name': 'Main',
                  'is_current': true,
                  'lookup_key': 'main',
                  'packages': [
                    {
                      'id': 'pkg_1',
                      'lookup_key': 'pro_monthly',
                      'package_type': 'monthly',
                      'product_id': 'com.app.monthly',
                      'offering_id': 'off_1',
                    },
                  ],
                },
              },
              'product_entitlements': {
                'com.app.monthly': ['pro'],
              },
              'verification': 'verified',
            },
          };
        }
        if (method == 'purchase_package') {
          return {
            'success': {'status': 'success'},
          };
        }
        return {'success': null};
      };

      final offerings = await AppActor.instance.getOfferings();
      final current = offerings.current!;
      expect(current.packages[0].lookupKey, 'pro_monthly');
      expect(current.packages[1].lookupKey, isNull);
      expect(current.packages[2].lookupKey, isNull);

      final resolved = current.packageForLookupKey('pro_monthly');
      expect(resolved, isNotNull);
      expect(resolved!.id, 'pkg_1');
      expect(current.packageForLookupKey('pkg_2'), isNull);
      expect(current.packageForLookupKey('pkg_3'), isNull);

      // Purchasing the resolved package still sends package_id + offering_id
      final purchaseResult = await AppActor.instance.purchasePackage(resolved);
      expect(purchaseResult.isPurchased, isTrue);
      final purchaseArgs = Map<String, dynamic>.from(
        recordedCalls.last.arguments as Map,
      );
      expect(purchaseArgs['method'], 'purchase_package');
      expect(jsonDecode(purchaseArgs['json'] as String), {
        'package_id': 'pkg_1',
        'offering_id': 'off_1',
      });
    });

    test('getCachedOfferings carries lookup_key including when iOS omits current', () async {
      responseForMethod = (_) => {
        'success': {
          'all': {
            'onboarding': {
              'id': 'off_onboarding',
              'display_name': 'Onboarding',
              'is_current': false,
              'lookup_key': 'onboarding',
              'packages': [
                {
                  'id': 'pkg_onb',
                  'lookup_key': '  intro_annual  ',
                  'package_type': 'annual',
                  'product_id': 'com.app.annual',
                },
                {
                  'id': 'pkg_blank',
                  'lookup_key': '   ',
                  'package_type': 'monthly',
                  'product_id': 'com.app.monthly',
                },
              ],
            },
          },
          'product_entitlements': <String, dynamic>{},
          'verification': 'notRequested',
        },
      };

      final cached = await AppActor.instance.getCachedOfferings();
      expect(cached, isNotNull);
      expect(cached!.current, isNull);
      final onboarding = cached.getOffering('onboarding')!;
      expect(onboarding.packageForLookupKey('intro_annual')?.id, 'pkg_onb');
      expect(onboarding.packageForLookupKey('pkg_blank'), isNull);
      expect(onboarding.packageForLookupKey('monthly'), isNull);
    });

    test('getCachedOfferings returns null when native cache is empty', () async {
      responseForMethod = (_) => {'success': null};

      final cached = await AppActor.instance.getCachedOfferings();
      expect(cached, isNull);
    });
  });

  group('AppActorOfferings lookup alignment', () {
    test('offering(keyOrId) resolves offeringKey-keyed all map by key or server id', () {
      final offerings = AppActorOfferings.fromJson({
        'current': {
          'id': 'off_uuid_main',
          'display_name': 'Main',
          'is_current': true,
          'lookup_key': 'main',
          'packages': [],
        },
        'all': {
          'main': {
            'id': 'off_uuid_main',
            'display_name': 'Main',
            'is_current': true,
            'lookup_key': 'main',
            'packages': [],
          },
          'onboarding': {
            'id': 'off_uuid_onboarding',
            'display_name': 'Onboarding',
            'is_current': false,
            'lookup_key': 'onboarding',
            'packages': [],
          },
        },
      });

      expect(offerings.offering('onboarding')?.id, 'off_uuid_onboarding');
      expect(offerings.offering('off_uuid_onboarding')?.offeringKey, 'onboarding');
      expect(offerings.getOffering('onboarding')?.id, 'off_uuid_onboarding');
      expect(offerings['onboarding']?.id, 'off_uuid_onboarding');
      expect(offerings.offering('missing'), isNull);
    });

    test('offering(keyOrId) falls back to offeringKey when all map is id-keyed', () {
      final offerings = AppActorOfferings.fromJson({
        'all': {
          'off_uuid_1': {
            'id': 'off_uuid_1',
            'display_name': 'Legacy Keyed',
            'lookup_key': 'paywall_v2',
            'packages': [],
          },
        },
      });

      expect(offerings.offering('off_uuid_1')?.offeringKey, 'paywall_v2');
      expect(offerings.offering('paywall_v2')?.id, 'off_uuid_1');
      expect(offerings.getOffering('paywall_v2')?.id, 'off_uuid_1');
    });
  });

  group('AppActorPackage subscription period, offers, and pricing phases', () {
    test('parses iOS wire payload with intro, promotional, and winBack offers', () {
      final pkg = AppActorPackage.fromJson({
        'id': 'pkg_ios_annual',
        'package_type': 'annual',
        'product_id': 'com.app.pro.annual',
        'store': 'app_store',
        'product_type': 'subscription',
        'price': 59.99,
        'currency_code': 'USD',
        'localized_price_string': '\$59.99',
        'subscription_group_id': '20912345',
        'subscription_period': {'value': 1, 'unit': 'year'},
        'introductory_offer': {
          'type': 'introductory',
          'payment_mode': 'freeTrial',
          'price': 0,
          'localized_price_string': '\$0.00',
          'period': {'value': 7, 'unit': 'day'},
          'period_count': 1,
        },
        'is_eligible_for_intro_offer': true,
        'promotional_offers': [
          {
            'id': 'promo_50_off',
            'type': 'promotional',
            'payment_mode': 'payAsYouGo',
            'price': 29.99,
            'localized_price_string': '\$29.99',
            'period': {'value': 1, 'unit': 'year'},
            'period_count': 1,
          },
          {
            'id': 'winback_q4',
            'type': 'winBack',
            'payment_mode': 'payUpFront',
            'price': 19.99,
            'localized_price_string': '\$19.99',
            'period': {'value': 6, 'unit': 'month'},
            'period_count': 1,
          },
        ],
      });

      expect(pkg.subscriptionGroupId, '20912345');
      expect(
        pkg.subscriptionPeriod,
        const AppActorSubscriptionPeriod(
          value: 1,
          unit: AppActorSubscriptionPeriodUnit.year,
        ),
      );
      expect(pkg.introductoryOffer, isNotNull);
      expect(pkg.introductoryOffer!.isFreeTrial, isTrue);
      expect(pkg.introductoryOffer!.id, isNull);
      expect(
        pkg.introductoryOffer!.type,
        AppActorSubscriptionOfferType.introductory,
      );
      expect(
        pkg.introductoryOffer!.paymentMode,
        AppActorOfferPaymentMode.freeTrial,
      );
      expect(pkg.introductoryOffer!.price, 0.0);
      expect(pkg.introductoryOffer!.localizedPriceString, '\$0.00');
      expect(
        pkg.introductoryOffer!.period,
        const AppActorSubscriptionPeriod(
          value: 7,
          unit: AppActorSubscriptionPeriodUnit.day,
        ),
      );
      expect(pkg.introductoryOffer!.periodCount, 1);

      expect(pkg.promotionalOffers, hasLength(2));
      expect(pkg.promotionalOffers[0].id, 'promo_50_off');
      expect(
        pkg.promotionalOffers[0].type,
        AppActorSubscriptionOfferType.promotional,
      );
      expect(
        pkg.promotionalOffers[0].paymentMode,
        AppActorOfferPaymentMode.payAsYouGo,
      );
      expect(pkg.promotionalOffers[0].price, 29.99);

      expect(pkg.promotionalOffers[1].id, 'winback_q4');
      expect(
        pkg.promotionalOffers[1].type,
        AppActorSubscriptionOfferType.winBack,
      );
      expect(
        pkg.promotionalOffers[1].paymentMode,
        AppActorOfferPaymentMode.payUpFront,
      );
      expect(pkg.pricingPhases, isEmpty);
    });

    test('parses Android wire payload with pricing_phases and snake_case modes', () {
      final pkg = AppActorPackage.fromJson({
        'id': 'pkg_android_monthly',
        'package_type': 'monthly',
        'product_id': 'com.app.pro.monthly',
        'store': 'play_store',
        'product_type': 'subscription',
        'base_plan_id': 'monthly001',
        'offer_id': 'trial7d',
        'price': 9.99,
        'price_amount_micros': 9990000,
        'currency_code': 'USD',
        'localized_price_string': '\$9.99',
        'subscription_period': {'value': 1, 'unit': 'month'},
        'introductory_offer': {
          'id': 'trial7d',
          'type': 'introductory',
          'payment_mode': 'freeTrial',
          'price': 0.0,
          'localized_price_string': '\$0.00',
          'period': {'value': 7, 'unit': 'day'},
          'period_count': 1,
        },
        'is_eligible_for_intro_offer': true,
        'promotional_offers': [],
        'pricing_phases': [
          {
            'billing_period': 'P7D',
            'formatted_price': '\$0.00',
            'price_amount_micros': 0,
            'currency_code': 'USD',
            'billing_cycle_count': 1,
            'recurrence_mode': 'finite_recurring',
            'period': {'value': 7, 'unit': 'day'},
            'is_free_trial': true,
            'payment_mode': 'free_trial',
          },
          {
            'billing_period': 'P1M',
            'formatted_price': '\$4.99',
            'price_amount_micros': 4990000,
            'currency_code': 'USD',
            'billing_cycle_count': 2,
            'recurrence_mode': 'finite_recurring',
            'period': {'value': 1, 'unit': 'month'},
            'is_free_trial': false,
            'payment_mode': 'discounted_recurring',
          },
          {
            'billing_period': 'P1M',
            'formatted_price': '\$9.99',
            'price_amount_micros': 9990000,
            'currency_code': 'USD',
            'billing_cycle_count': null,
            'recurrence_mode': 'infinite_recurring',
            'period': {'value': 1, 'unit': 'month'},
            'is_free_trial': false,
            'payment_mode': null,
          },
        ],
      });

      expect(pkg.subscriptionGroupId, isNull);
      expect(
        pkg.subscriptionPeriod,
        const AppActorSubscriptionPeriod(
          value: 1,
          unit: AppActorSubscriptionPeriodUnit.month,
        ),
      );
      expect(pkg.pricingPhases, hasLength(3));

      final trialPhase = pkg.pricingPhases[0];
      expect(trialPhase.billingPeriod, 'P7D');
      expect(trialPhase.formattedPrice, '\$0.00');
      expect(trialPhase.priceAmountMicros, 0);
      expect(trialPhase.currencyCode, 'USD');
      expect(trialPhase.billingCycleCount, 1);
      expect(trialPhase.recurrenceMode, AppActorRecurrenceMode.finiteRecurring);
      expect(
        trialPhase.period,
        const AppActorSubscriptionPeriod(
          value: 7,
          unit: AppActorSubscriptionPeriodUnit.day,
        ),
      );
      expect(trialPhase.isFreeTrial, isTrue);
      expect(trialPhase.paymentMode, AppActorOfferPaymentMode.freeTrial);

      final introPhase = pkg.pricingPhases[1];
      expect(introPhase.isFreeTrial, isFalse);
      expect(introPhase.paymentMode, AppActorOfferPaymentMode.payAsYouGo);

      final fullPhase = pkg.pricingPhases[2];
      expect(fullPhase.recurrenceMode, AppActorRecurrenceMode.infiniteRecurring);
      expect(fullPhase.paymentMode, isNull);
      expect(fullPhase.billingCycleCount, isNull);
    });

    test('parses snake_case and alias enum wire values cleanly', () {
      expect(
        AppActorSubscriptionOfferType.fromString('win_back'),
        AppActorSubscriptionOfferType.winBack,
      );
      expect(
        AppActorSubscriptionOfferType.fromString('winBack'),
        AppActorSubscriptionOfferType.winBack,
      );
      expect(
        AppActorSubscriptionOfferType.fromString('other'),
        AppActorSubscriptionOfferType.unknown,
      );

      expect(
        AppActorOfferPaymentMode.fromString('free_trial'),
        AppActorOfferPaymentMode.freeTrial,
      );
      expect(
        AppActorOfferPaymentMode.fromString('freeTrial'),
        AppActorOfferPaymentMode.freeTrial,
      );
      expect(
        AppActorOfferPaymentMode.fromString('pay_as_you_go'),
        AppActorOfferPaymentMode.payAsYouGo,
      );
      expect(
        AppActorOfferPaymentMode.fromString('discounted_recurring'),
        AppActorOfferPaymentMode.payAsYouGo,
      );
      expect(
        AppActorOfferPaymentMode.fromString('pay_up_front'),
        AppActorOfferPaymentMode.payUpFront,
      );
      expect(
        AppActorOfferPaymentMode.fromString('single_payment'),
        AppActorOfferPaymentMode.payUpFront,
      );
      expect(
        AppActorOfferPaymentMode.fromString('invalid'),
        AppActorOfferPaymentMode.unknown,
      );

      expect(
        AppActorRecurrenceMode.fromString('infinite_recurring'),
        AppActorRecurrenceMode.infiniteRecurring,
      );
      expect(
        AppActorRecurrenceMode.fromString('finite_recurring'),
        AppActorRecurrenceMode.finiteRecurring,
      );
      expect(
        AppActorRecurrenceMode.fromString('non_recurring'),
        AppActorRecurrenceMode.nonRecurring,
      );
      expect(
        AppActorRecurrenceMode.fromString('other'),
        AppActorRecurrenceMode.unknown,
      );

      for (final unit in AppActorSubscriptionPeriodUnit.values) {
        expect(AppActorSubscriptionPeriodUnit.fromString(unit.wireValue), unit);
      }
      for (final type in AppActorSubscriptionOfferType.values) {
        expect(AppActorSubscriptionOfferType.fromString(type.wireValue), type);
      }
      for (final mode in AppActorOfferPaymentMode.values) {
        expect(AppActorOfferPaymentMode.fromString(mode.wireValue), mode);
      }
      for (final mode in AppActorRecurrenceMode.values) {
        expect(AppActorRecurrenceMode.fromString(mode.wireValue), mode);
      }
    });

    test('AppActorSubscriptionOffer.isFreeTrial matches only freeTrial paymentMode', () {
      const period = AppActorSubscriptionPeriod(
        value: 7,
        unit: AppActorSubscriptionPeriodUnit.day,
      );
      for (final mode in AppActorOfferPaymentMode.values) {
        final offer = AppActorSubscriptionOffer(
          type: AppActorSubscriptionOfferType.introductory,
          paymentMode: mode,
          price: mode == AppActorOfferPaymentMode.freeTrial ? 0 : 1.99,
          localizedPriceString:
              mode == AppActorOfferPaymentMode.freeTrial ? '\$0.00' : '\$1.99',
          period: period,
          periodCount: 1,
        );
        expect(
          offer.isFreeTrial,
          mode == AppActorOfferPaymentMode.freeTrial,
          reason: 'mode=$mode',
        );
      }
    });

    test('checkIntroOfferEligibility queries native bridge on iOS and resolves synchronously on Play', () async {
      const channel = MethodChannel('appactor_flutter');
      final recordedCalls = <Map<String, dynamic>>[];
      var nextResult = true;

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method != 'execute') return null;
            final args = Map<String, dynamic>.from(call.arguments as Map);
            recordedCalls.add({
              'method': args['method'],
              'params': jsonDecode(args['json'] as String),
            });
            return jsonEncode({'success': nextResult});
          });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      const trialOffer = AppActorSubscriptionOffer(
        type: AppActorSubscriptionOfferType.introductory,
        paymentMode: AppActorOfferPaymentMode.freeTrial,
        price: 0,
        localizedPriceString: '\$0.00',
        period: AppActorSubscriptionPeriod(
          value: 7,
          unit: AppActorSubscriptionPeriodUnit.day,
        ),
        periodCount: 1,
      );

      // iOS with introductoryOffer and offeringId -> invokes bridge, returns true
      const iosWithOffering = AppActorPackage(
        id: 'pkg_ios_1',
        productId: 'com.app.monthly',
        store: AppActorStore.appStore,
        offeringId: 'off_main',
        introductoryOffer: trialOffer,
      );
      nextResult = true;
      expect(await iosWithOffering.checkIntroOfferEligibility(), isTrue);
      expect(recordedCalls, [
        {
          'method': 'check_intro_offer_eligibility',
          'params': {
            'package_id': 'pkg_ios_1',
            'offering_id': 'off_main',
          },
        },
      ]);

      // iOS with introductoryOffer and no offeringId -> omits offering_id, returns false
      recordedCalls.clear();
      const iosNoOffering = AppActorPackage(
        id: 'pkg_ios_2',
        productId: 'com.app.annual',
        store: AppActorStore.appStore,
        introductoryOffer: trialOffer,
      );
      nextResult = false;
      expect(await iosNoOffering.checkIntroOfferEligibility(), isFalse);
      expect(recordedCalls, [
        {
          'method': 'check_intro_offer_eligibility',
          'params': {'package_id': 'pkg_ios_2'},
        },
      ]);

      // iOS without introductoryOffer -> returns false without bridge call
      recordedCalls.clear();
      const iosNoIntro = AppActorPackage(
        id: 'pkg_ios_3',
        productId: 'com.app.monthly',
        store: AppActorStore.appStore,
      );
      expect(await iosNoIntro.checkIntroOfferEligibility(), isFalse);
      expect(recordedCalls, isEmpty);

      // Google Play with introductoryOffer -> returns true without bridge call
      const playWithIntro = AppActorPackage(
        id: 'pkg_play_1',
        productId: 'com.app.monthly',
        store: AppActorStore.playStore,
        introductoryOffer: trialOffer,
      );
      expect(await playWithIntro.checkIntroOfferEligibility(), isTrue);

      // Google Play with free-trial pricingPhase (no introductoryOffer) -> returns true
      const playWithTrialPhase = AppActorPackage(
        id: 'pkg_play_2',
        productId: 'com.app.monthly',
        store: AppActorStore.playStore,
        pricingPhases: [
          AppActorPricingPhase(
            billingPeriod: 'P3D',
            priceAmountMicros: 0,
            isFreeTrial: true,
            recurrenceMode: AppActorRecurrenceMode.finiteRecurring,
            paymentMode: AppActorOfferPaymentMode.freeTrial,
          ),
          AppActorPricingPhase(
            billingPeriod: 'P1M',
            priceAmountMicros: 9990000,
            isFreeTrial: false,
            recurrenceMode: AppActorRecurrenceMode.infiniteRecurring,
          ),
        ],
      );
      expect(await playWithTrialPhase.checkIntroOfferEligibility(), isTrue);

      // Google Play without introductoryOffer or free-trial phase -> returns false
      const playNoTrial = AppActorPackage(
        id: 'pkg_play_3',
        productId: 'com.app.monthly',
        store: AppActorStore.playStore,
        pricingPhases: [
          AppActorPricingPhase(
            billingPeriod: 'P1M',
            priceAmountMicros: 9990000,
            isFreeTrial: false,
            recurrenceMode: AppActorRecurrenceMode.infiniteRecurring,
          ),
        ],
      );
      expect(await playNoTrial.checkIntroOfferEligibility(), isFalse);
      expect(recordedCalls, isEmpty);

      // Legacy is_eligible_for_intro_offer wire key is silently ignored
      final fromLegacyJson = AppActorPackage.fromJson({
        'id': 'pkg_legacy',
        'product_id': 'com.app.legacy',
        'store': 'app_store',
        'is_eligible_for_intro_offer': true,
      });
      expect(fromLegacyJson.id, 'pkg_legacy');
      expect(await fromLegacyJson.checkIntroOfferEligibility(), isFalse);
      expect(recordedCalls, isEmpty);
    });

    test('equality and hashCode account for new package metadata fields', () {
      const base = AppActorPackage(
        id: 'p1',
        productId: 'prod',
        subscriptionGroupId: 'grp_1',
        subscriptionPeriod: AppActorSubscriptionPeriod(
          value: 1,
          unit: AppActorSubscriptionPeriodUnit.month,
        ),
        pricingPhases: [
          AppActorPricingPhase(
            billingPeriod: 'P7D',
            priceAmountMicros: 0,
            isFreeTrial: true,
          ),
        ],
      );
      const identicalCopy = AppActorPackage(
        id: 'p1',
        productId: 'prod',
        subscriptionGroupId: 'grp_1',
        subscriptionPeriod: AppActorSubscriptionPeriod(
          value: 1,
          unit: AppActorSubscriptionPeriodUnit.month,
        ),
        pricingPhases: [
          AppActorPricingPhase(
            billingPeriod: 'P7D',
            priceAmountMicros: 0,
            isFreeTrial: true,
          ),
        ],
      );
      const differentPeriod = AppActorPackage(
        id: 'p1',
        productId: 'prod',
        subscriptionGroupId: 'grp_1',
        subscriptionPeriod: AppActorSubscriptionPeriod(
          value: 1,
          unit: AppActorSubscriptionPeriodUnit.year,
        ),
        pricingPhases: [
          AppActorPricingPhase(
            billingPeriod: 'P7D',
            priceAmountMicros: 0,
            isFreeTrial: true,
          ),
        ],
      );

      expect(base, equals(identicalCopy));
      expect(base.hashCode, identicalCopy.hashCode);
      expect(base, isNot(equals(differentPeriod)));
    });
  });
}
