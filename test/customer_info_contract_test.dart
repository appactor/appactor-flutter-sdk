import 'package:appactor_flutter/appactor_flutter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final status in ['grace', 'grace_period']) {
    test('customer info preserves $status and its expiry', () {
      const expiry = '2026-12-23T00:00:00Z';
      final customer = AppActorCustomerInfo.fromJson({
        'entitlements': {
          'premium': {
            'identifier': 'premium',
            'status': status,
            'subscription_status': status,
            'grace_period_expires_at': expiry,
            'will_renew': true,
          },
        },
        'subscriptions': {
          'monthly': {
            'subscription_key': 'monthly',
            'status': status,
            'grace_period_expires_at': expiry,
          },
        },
      });

      final entitlement = customer.entitlements['premium']!;
      expect(entitlement.status, status);
      expect(
        entitlement.subscriptionStatus,
        AppActorSubscriptionStatus.gracePeriod,
      );
      expect(entitlement.gracePeriodExpiresAt, expiry);
      expect(entitlement.willRenew, isTrue);
      final subscription = customer.subscriptions['monthly']!;
      expect(subscription.status, status);
      expect(subscription.gracePeriodExpiresAt, expiry);
    });
  }

  test('lifetime, promotional and prepaid access do not renew', () {
    final customer = AppActorCustomerInfo.fromJson({
      'entitlements': {
        'lifetime': {'period_type': 'lifetime', 'will_renew': false},
        'promo': {'ownership_type': 'promotional', 'will_renew': false},
        'prepaid': {
          'product_type': 'non_renewing_subscription',
          'will_renew': false,
        },
      },
      'non_subscriptions': {
        'pass': [
          {'product_identifier': 'pass', 'base_plan_id': 'prepaid-30d'},
        ],
      },
    });

    for (final key in ['lifetime', 'promo', 'prepaid']) {
      expect(customer.entitlements[key]!.willRenew, isFalse, reason: key);
    }
    expect(customer.nonSubscriptions['pass']!.single.basePlanId, 'prepaid-30d');
    final promo = customer.entitlements['promo']!;
    expect(promo.ownershipType.wireValue, 'promotional');
    expect(
      customer.entitlements['prepaid']!.productType,
      AppActorProductType.nonRenewingSubscription,
    );
  });
}
