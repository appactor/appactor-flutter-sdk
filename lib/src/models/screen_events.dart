import 'package:flutter/foundation.dart';

import '../internal/deep_equals.dart';

/// Lifecycle, commerce, and action event types emitted by presented screens.
enum AppActorScreenEventType {
  presented('presented'),
  dismissed('dismissed'),
  purchase('purchase'),
  restore('restore'),
  customAction('custom_action'),
  customActionCompleted('custom_action_completed'),
  customActionFailed('custom_action_failed'),
  flowRequested('flow_requested'),
  offerCodeRedemptionRequested('offer_code_redemption_requested'),
  manageSubscriptionsRequested('manage_subscriptions_requested'),
  answersCollected('answers_collected'),
  unknown('unknown');

  const AppActorScreenEventType(this.wireValue);

  final String wireValue;

  static AppActorScreenEventType fromString(String? raw) => switch (raw) {
        'presented' => presented,
        'dismissed' => dismissed,
        'purchase' => purchase,
        'restore' => restore,
        'custom_action' => customAction,
        'custom_action_completed' => customActionCompleted,
        'custom_action_failed' => customActionFailed,
        'flow_requested' => flowRequested,
        'offer_code_redemption_requested' => offerCodeRedemptionRequested,
        'manage_subscriptions_requested' => manageSubscriptionsRequested,
        'answers_collected' => answersCollected,
        _ => unknown,
      };
}

/// Terminal outcomes for a screen-initiated purchase.
enum AppActorScreenPurchaseOutcome {
  success('success'),
  queued('queued'),
  pending('pending'),
  cancelled('cancelled'),
  failed('failed'),
  unknown('unknown');

  const AppActorScreenPurchaseOutcome(this.wireValue);

  final String wireValue;

  bool get isConfirmedSuccess => this == success;

  static AppActorScreenPurchaseOutcome fromString(String? raw) => switch (raw) {
        'success' => success,
        'queued' => queued,
        'pending' => pending,
        'cancelled' => cancelled,
        'failed' => failed,
        _ => unknown,
      };
}

/// Terminal outcomes for a screen-initiated restore flow.
enum AppActorScreenRestoreOutcome {
  success('success'),
  cancelled('cancelled'),
  failed('failed'),
  unknown('unknown');

  const AppActorScreenRestoreOutcome(this.wireValue);

  final String wireValue;

  static AppActorScreenRestoreOutcome fromString(String? raw) => switch (raw) {
        'success' => success,
        'cancelled' => cancelled,
        'failed' => failed,
        _ => unknown,
      };
}

/// Event emitted for an active or recently resolved screen presentation.
///
/// Purchase and restore payloads normalize both iOS and Android wire shapes,
/// where platform-specific fields may be explicitly `null`.
@immutable
class AppActorScreenEvent {
  final String presentationId;
  final AppActorScreenEventType type;
  final String rawType;
  final AppActorScreenPurchaseOutcome? purchaseOutcome;
  final AppActorScreenRestoreOutcome? restoreOutcome;
  final String? packageKey;
  final String? productId;
  final String? transactionId;
  final int? activeEntitlementCount;
  final List<String>? activeEntitlementKeys;
  final String? code;
  final String? name;
  final String? payload;
  final String? value;
  final String? message;
  final String? flowId;
  final Map<String, Object?>? answers;

  const AppActorScreenEvent({
    required this.presentationId,
    required this.type,
    required this.rawType,
    this.purchaseOutcome,
    this.restoreOutcome,
    this.packageKey,
    this.productId,
    this.transactionId,
    this.activeEntitlementCount,
    this.activeEntitlementKeys,
    this.code,
    this.name,
    this.payload,
    this.value,
    this.message,
    this.flowId,
    this.answers,
  });

  factory AppActorScreenEvent.fromJson(Map<String, dynamic> json) {
    final rawType = json['type'] as String? ?? '';
    final type = AppActorScreenEventType.fromString(rawType);
    final rawOutcome = json['outcome'] as String?;
    final rawKeys = json['active_entitlement_keys'];
    final rawAnswers = json['answers'];

    return AppActorScreenEvent(
      presentationId: json['presentation_id'] as String? ?? '',
      type: type,
      rawType: rawType,
      purchaseOutcome: type == AppActorScreenEventType.purchase &&
              rawOutcome != null
          ? AppActorScreenPurchaseOutcome.fromString(rawOutcome)
          : null,
      restoreOutcome: type == AppActorScreenEventType.restore &&
              rawOutcome != null
          ? AppActorScreenRestoreOutcome.fromString(rawOutcome)
          : null,
      packageKey: json['package_key'] as String?,
      productId: json['product_id'] as String?,
      transactionId: json['transaction_id'] as String?,
      activeEntitlementCount: (json['active_entitlement_count'] as num?)?.toInt(),
      activeEntitlementKeys: rawKeys is List
          ? List<String>.unmodifiable(rawKeys.whereType<String>())
          : null,
      code: json['code'] as String?,
      name: json['name'] as String?,
      payload: json['payload'] as String?,
      value: json['value'] as String?,
      message: json['message'] as String?,
      flowId: json['flow_id'] as String?,
      answers: rawAnswers is Map
          ? Map<String, Object?>.unmodifiable(rawAnswers)
          : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorScreenEvent &&
          runtimeType == other.runtimeType &&
          presentationId == other.presentationId &&
          type == other.type &&
          rawType == other.rawType &&
          purchaseOutcome == other.purchaseOutcome &&
          restoreOutcome == other.restoreOutcome &&
          packageKey == other.packageKey &&
          productId == other.productId &&
          transactionId == other.transactionId &&
          activeEntitlementCount == other.activeEntitlementCount &&
          listEquals(activeEntitlementKeys, other.activeEntitlementKeys) &&
          code == other.code &&
          name == other.name &&
          payload == other.payload &&
          value == other.value &&
          message == other.message &&
          flowId == other.flowId &&
          jsonValueEquals(answers, other.answers);

  @override
  int get hashCode => Object.hash(
        presentationId,
        type,
        rawType,
        purchaseOutcome,
        restoreOutcome,
        packageKey,
        productId,
        transactionId,
        activeEntitlementCount,
        activeEntitlementKeys == null
            ? null
            : Object.hashAll(activeEntitlementKeys!),
        code,
        name,
        payload,
        value,
        message,
        flowId,
        jsonValueHash(answers),
      );

  @override
  String toString() {
    final outcome = purchaseOutcome?.wireValue ?? restoreOutcome?.wireValue;
    final suffix = outcome != null ? ', outcome: $outcome' : '';
    return 'AppActorScreenEvent(presentationId: $presentationId, type: $rawType$suffix)';
  }
}
