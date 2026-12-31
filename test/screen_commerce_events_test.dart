import 'dart:convert';
import 'dart:io';

import 'package:appactor/appactor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = File(
    'test/fixtures/screen_commerce_events.json',
  ).readAsStringSync();
  final fixtures = jsonDecode(raw) as Map<String, dynamic>;

  void purchase(
    String fixture,
    AppActorScreenPurchaseOutcome outcome, {
    String? transactionId,
    List<String>? keys,
    String? code,
    String? message,
  }) {
    test('screen_event golden JSON: $fixture', () {
      final json = fixtures[fixture] as Map<String, dynamic>;
      expect(json, contains('transaction_id'));
      expect(json, contains('active_entitlement_keys'));
      expect(
        AppActorScreenEvent.fromJson(json),
        AppActorScreenEvent(
          presentationId: 'p',
          type: AppActorScreenEventType.purchase,
          rawType: 'purchase',
          purchaseOutcome: outcome,
          packageKey: 'annual',
          productId: 'sku',
          transactionId: transactionId,
          activeEntitlementKeys: keys,
          code: code,
          message: message,
        ),
      );
    });
  }

  void restore(
    String fixture,
    AppActorScreenRestoreOutcome outcome, {
    List<String>? keys,
    String? code,
    String? message,
  }) {
    test('screen_event golden JSON: $fixture', () {
      final json = fixtures[fixture] as Map<String, dynamic>;
      expect(json, contains('active_entitlement_count'));
      expect(json, contains('active_entitlement_keys'));
      expect(
        AppActorScreenEvent.fromJson(json),
        AppActorScreenEvent(
          presentationId: 'p',
          type: AppActorScreenEventType.restore,
          rawType: 'restore',
          restoreOutcome: outcome,
          activeEntitlementCount: keys?.length,
          activeEntitlementKeys: keys,
          code: code,
          message: message,
        ),
      );
    });
  }

  purchase(
    'purchase_success',
    AppActorScreenPurchaseOutcome.success,
    transactionId: 't1',
    keys: ['ads', 'pro'],
  );
  purchase('purchase_empty', AppActorScreenPurchaseOutcome.success, keys: []);
  purchase(
    'purchase_queued',
    AppActorScreenPurchaseOutcome.queued,
    transactionId: 't2',
  );
  purchase(
    'purchase_queued_key',
    AppActorScreenPurchaseOutcome.queued,
    keys: ['pro'],
  );
  purchase('purchase_pending', AppActorScreenPurchaseOutcome.pending);
  purchase('purchase_cancelled', AppActorScreenPurchaseOutcome.cancelled);
  purchase(
    'purchase_failed',
    AppActorScreenPurchaseOutcome.failed,
    code: 'PURCHASE_FAILED',
    message: 'declined',
  );

  restore(
    'restore_success',
    AppActorScreenRestoreOutcome.success,
    keys: ['ads', 'pro'],
  );
  restore('restore_empty', AppActorScreenRestoreOutcome.success, keys: []);
  restore('restore_cancelled', AppActorScreenRestoreOutcome.cancelled);
  restore(
    'restore_failed',
    AppActorScreenRestoreOutcome.failed,
    code: 'RESTORE_FAILED',
    message: 'offline',
  );
}
