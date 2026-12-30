import 'package:flutter/foundation.dart';

import '../appactor_platform.dart';
import '../internal/deep_equals.dart';
import '../internal/method_names.dart';
import 'enums.dart';
import 'verification_result.dart';

String? _normalizePackageLookupKey(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

@immutable
class AppActorOfferings {
  final AppActorOffering? current;

  /// All offerings keyed by their developer-defined [AppActorOffering.offeringKey]
  /// (falling back to server [AppActorOffering.id] when no lookup key is set).
  final Map<String, AppActorOffering> all;
  final Map<String, List<String>> productEntitlements;
  final AppActorVerificationResult verification;

  const AppActorOfferings({
    this.current,
    this.all = const {},
    this.productEntitlements = const {},
    this.verification = AppActorVerificationResult.notRequested,
  });

  /// Every offering as a list: the current one first, then by
  /// [AppActorOffering.offeringKey].
  List<AppActorOffering> get allOfferings {
    return all.values.toList()..sort((a, b) {
      if (a.isCurrent != b.isCurrent) return a.isCurrent ? -1 : 1;
      return a.offeringKey.compareTo(b.offeringKey);
    });
  }

  /// Returns the offering matching [keyOrId] by [AppActorOffering.offeringKey]
  /// or server [AppActorOffering.id], or `null` if none matches.
  ///
  /// Checks `all[keyOrId]` first, then falls back to scanning values by
  /// [AppActorOffering.id] and [AppActorOffering.offeringKey].
  AppActorOffering? offering(String keyOrId) {
    final direct = all[keyOrId];
    if (direct != null) return direct;
    for (final item in all.values) {
      if (item.id == keyOrId || item.offeringKey == keyOrId) return item;
    }
    return null;
  }

  /// Returns the offering with the given [AppActorOffering.offeringKey], or
  /// `null`.
  ///
  /// ```dart
  /// final onboarding = offerings.getOffering('onboarding');
  /// ```
  AppActorOffering? getOffering(String offeringKey) {
    final direct = all[offeringKey];
    if (direct != null && direct.offeringKey == offeringKey) return direct;
    for (final offering in all.values) {
      if (offering.offeringKey == offeringKey) return offering;
    }
    return null;
  }

  /// `offerings['onboarding']` — same as [getOffering].
  AppActorOffering? operator [](String offeringKey) => getOffering(offeringKey);

  factory AppActorOfferings.fromJson(Map<String, dynamic> json) {
    final allMap = <String, AppActorOffering>{};
    if (json['all'] is Map) {
      for (final entry in (json['all'] as Map).entries) {
        allMap[entry.key as String] = AppActorOffering.fromJson(
          entry.value as Map<String, dynamic>,
        );
      }
    }
    return AppActorOfferings(
      current: json['current'] != null
          ? AppActorOffering.fromJson(json['current'] as Map<String, dynamic>)
          : null,
      all: allMap,
      productEntitlements: json['product_entitlements'] != null
          ? (json['product_entitlements'] as Map).map(
              (k, v) => MapEntry(
                k as String,
                (v as List).map((e) => e as String).toList(),
              ),
            )
          : const {},
      verification: AppActorVerificationResult.fromString(
        json['verification'] as String? ?? 'notRequested',
      ),
    );
  }

  @override
  String toString() =>
      'AppActorOfferings(current: ${current?.id}, ${all.length} offerings, '
      'verification: $verification)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorOfferings &&
          runtimeType == other.runtimeType &&
          current == other.current &&
          mapEquals(all, other.all) &&
          mapOfListsEquals(productEntitlements, other.productEntitlements) &&
          verification == other.verification;

  @override
  int get hashCode => Object.hash(
    current,
    all.length,
    productEntitlements.length,
    verification,
  );
}

@immutable
class AppActorOffering {
  final String id;
  final String displayName;
  final bool isCurrent;
  final String? lookupKey;
  final Map<String, String>? metadata;
  final List<AppActorPackage> packages;

  const AppActorOffering({
    required this.id,
    required this.displayName,
    this.isCurrent = false,
    this.lookupKey,
    this.metadata,
    this.packages = const [],
  });

  /// The developer-defined key of this offering — the "lookup key" in the
  /// dashboard, e.g. `'onboarding'`. Falls back to [id] when the offering has
  /// no key.
  String get offeringKey => lookupKey ?? id;

  AppActorPackage? package(String id) {
    for (final p in packages) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Returns the package whose [AppActorPackage.lookupKey] matches [lookupKey]
  /// exactly, or `null` if [lookupKey] is empty, blank, whitespace-padded, or
  /// does not match any package in this offering.
  ///
  /// Never falls back to [AppActorPackage.id], [AppActorPackage.packageType],
  /// [AppActorPackage.productId], or another package.
  AppActorPackage? packageForLookupKey(String lookupKey) {
    if (lookupKey.isEmpty || lookupKey != lookupKey.trim()) return null;
    for (final p in packages) {
      if (p.lookupKey == lookupKey) return p;
    }
    return null;
  }

  AppActorPackage? packageFor(AppActorPackageType type) {
    for (final p in packages) {
      if (p.packageType == type) return p;
    }
    return null;
  }

  AppActorPackage? get weekly => packageFor(AppActorPackageType.weekly);
  AppActorPackage? get monthly => packageFor(AppActorPackageType.monthly);
  AppActorPackage? get twoMonth => packageFor(AppActorPackageType.twoMonth);
  AppActorPackage? get threeMonth => packageFor(AppActorPackageType.threeMonth);
  AppActorPackage? get sixMonth => packageFor(AppActorPackageType.sixMonth);
  AppActorPackage? get annual => packageFor(AppActorPackageType.annual);
  AppActorPackage? get lifetime => packageFor(AppActorPackageType.lifetime);

  factory AppActorOffering.fromJson(Map<String, dynamic> json) {
    return AppActorOffering(
      id: json['id'] as String? ?? '',
      displayName: json['display_name'] as String? ?? '',
      isCurrent: json['is_current'] as bool? ?? false,
      lookupKey: json['lookup_key'] as String?,
      metadata: json['metadata'] != null
          ? Map<String, String>.from(json['metadata'] as Map)
          : null,
      packages: json['packages'] is List
          ? (json['packages'] as List)
                .map((e) => AppActorPackage.fromJson(e as Map<String, dynamic>))
                .toList()
          : const [],
    );
  }

  @override
  String toString() =>
      'AppActorOffering(id: $id, displayName: $displayName, '
      '${packages.length} packages)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorOffering &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          displayName == other.displayName &&
          isCurrent == other.isCurrent &&
          lookupKey == other.lookupKey &&
          mapEquals(metadata, other.metadata) &&
          listEquals(packages, other.packages);

  @override
  int get hashCode =>
      Object.hash(id, displayName, isCurrent, lookupKey, packages.length);
}

enum AppActorSubscriptionPeriodUnit {
  day,
  week,
  month,
  year,
  unknown;

  String get wireValue => name;

  static AppActorSubscriptionPeriodUnit fromString(String value) {
    final normalized = value.toLowerCase();
    for (final e in values) {
      if (e.name == normalized) return e;
    }
    return unknown;
  }
}

@immutable
class AppActorSubscriptionPeriod {
  final int value;
  final AppActorSubscriptionPeriodUnit unit;

  const AppActorSubscriptionPeriod({required this.value, required this.unit});

  factory AppActorSubscriptionPeriod.fromJson(Map<String, dynamic> json) {
    return AppActorSubscriptionPeriod(
      value: (json['value'] as num?)?.toInt() ?? 0,
      unit: AppActorSubscriptionPeriodUnit.fromString(
        json['unit'] as String? ?? 'unknown',
      ),
    );
  }

  @override
  String toString() =>
      'AppActorSubscriptionPeriod(value: $value, unit: $unit)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorSubscriptionPeriod &&
          runtimeType == other.runtimeType &&
          value == other.value &&
          unit == other.unit;

  @override
  int get hashCode => Object.hash(value, unit);
}

enum AppActorSubscriptionOfferType {
  introductory,
  promotional,
  winBack,
  unknown;

  String get wireValue => switch (this) {
    winBack => 'win_back',
    _ => name,
  };

  static AppActorSubscriptionOfferType fromString(String value) {
    return switch (value) {
      'introductory' => introductory,
      'promotional' => promotional,
      'winBack' || 'win_back' => winBack,
      _ => unknown,
    };
  }
}

enum AppActorOfferPaymentMode {
  freeTrial,
  payAsYouGo,
  payUpFront,
  unknown;

  String get wireValue => switch (this) {
    freeTrial => 'free_trial',
    payAsYouGo => 'pay_as_you_go',
    payUpFront => 'pay_up_front',
    unknown => 'unknown',
  };

  static AppActorOfferPaymentMode fromString(String value) {
    return switch (value) {
      'freeTrial' || 'free_trial' => freeTrial,
      'payAsYouGo' || 'pay_as_you_go' || 'discounted_recurring' => payAsYouGo,
      'payUpFront' || 'pay_up_front' || 'single_payment' => payUpFront,
      _ => unknown,
    };
  }
}

@immutable
class AppActorSubscriptionOffer {
  final String? id;
  final AppActorSubscriptionOfferType type;
  final AppActorOfferPaymentMode paymentMode;
  final double price;
  final String localizedPriceString;
  final AppActorSubscriptionPeriod period;
  final int periodCount;

  const AppActorSubscriptionOffer({
    this.id,
    required this.type,
    required this.paymentMode,
    required this.price,
    required this.localizedPriceString,
    required this.period,
    required this.periodCount,
  });

  /// Whether this offer is a free trial ([AppActorOfferPaymentMode.freeTrial]).
  bool get isFreeTrial => paymentMode == AppActorOfferPaymentMode.freeTrial;

  factory AppActorSubscriptionOffer.fromJson(Map<String, dynamic> json) {
    return AppActorSubscriptionOffer(
      id: json['id'] as String?,
      type: AppActorSubscriptionOfferType.fromString(
        json['type'] as String? ?? 'unknown',
      ),
      paymentMode: AppActorOfferPaymentMode.fromString(
        json['payment_mode'] as String? ?? 'unknown',
      ),
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      localizedPriceString: json['localized_price_string'] as String? ?? '',
      period: json['period'] is Map
          ? AppActorSubscriptionPeriod.fromJson(
              Map<String, dynamic>.from(json['period'] as Map),
            )
          : const AppActorSubscriptionPeriod(
              value: 0,
              unit: AppActorSubscriptionPeriodUnit.unknown,
            ),
      periodCount: (json['period_count'] as num?)?.toInt() ?? 1,
    );
  }

  @override
  String toString() =>
      'AppActorSubscriptionOffer(id: $id, type: $type, '
      'paymentMode: $paymentMode, localizedPriceString: $localizedPriceString, '
      'period: $period, periodCount: $periodCount)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorSubscriptionOffer &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type &&
          paymentMode == other.paymentMode &&
          price == other.price &&
          localizedPriceString == other.localizedPriceString &&
          period == other.period &&
          periodCount == other.periodCount;

  @override
  int get hashCode => Object.hash(
    id,
    type,
    paymentMode,
    price,
    localizedPriceString,
    period,
    periodCount,
  );
}

enum AppActorRecurrenceMode {
  infiniteRecurring,
  finiteRecurring,
  nonRecurring,
  unknown;

  String get wireValue => switch (this) {
    infiniteRecurring => 'infinite_recurring',
    finiteRecurring => 'finite_recurring',
    nonRecurring => 'non_recurring',
    unknown => 'unknown',
  };

  static AppActorRecurrenceMode fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

@immutable
class AppActorPricingPhase {
  final String? billingPeriod;
  final String? formattedPrice;
  final int? priceAmountMicros;
  final String? currencyCode;
  final int? billingCycleCount;
  final AppActorRecurrenceMode? recurrenceMode;
  final AppActorSubscriptionPeriod? period;
  final bool isFreeTrial;
  final AppActorOfferPaymentMode? paymentMode;

  const AppActorPricingPhase({
    this.billingPeriod,
    this.formattedPrice,
    this.priceAmountMicros,
    this.currencyCode,
    this.billingCycleCount,
    this.recurrenceMode,
    this.period,
    this.isFreeTrial = false,
    this.paymentMode,
  });

  factory AppActorPricingPhase.fromJson(Map<String, dynamic> json) {
    final priceAmountMicros = (json['price_amount_micros'] as num?)?.toInt();
    return AppActorPricingPhase(
      billingPeriod: json['billing_period'] as String?,
      formattedPrice: json['formatted_price'] as String?,
      priceAmountMicros: priceAmountMicros,
      currencyCode: json['currency_code'] as String?,
      billingCycleCount: (json['billing_cycle_count'] as num?)?.toInt(),
      recurrenceMode: json['recurrence_mode'] is String
          ? AppActorRecurrenceMode.fromString(json['recurrence_mode'] as String)
          : null,
      period: json['period'] is Map
          ? AppActorSubscriptionPeriod.fromJson(
              Map<String, dynamic>.from(json['period'] as Map),
            )
          : null,
      isFreeTrial: json['is_free_trial'] as bool? ?? (priceAmountMicros == 0),
      paymentMode: json['payment_mode'] is String
          ? AppActorOfferPaymentMode.fromString(json['payment_mode'] as String)
          : null,
    );
  }

  @override
  String toString() =>
      'AppActorPricingPhase(billingPeriod: $billingPeriod, '
      'formattedPrice: $formattedPrice, isFreeTrial: $isFreeTrial, '
      'recurrenceMode: $recurrenceMode)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorPricingPhase &&
          runtimeType == other.runtimeType &&
          billingPeriod == other.billingPeriod &&
          formattedPrice == other.formattedPrice &&
          priceAmountMicros == other.priceAmountMicros &&
          currencyCode == other.currencyCode &&
          billingCycleCount == other.billingCycleCount &&
          recurrenceMode == other.recurrenceMode &&
          period == other.period &&
          isFreeTrial == other.isFreeTrial &&
          paymentMode == other.paymentMode;

  @override
  int get hashCode => Object.hash(
    billingPeriod,
    formattedPrice,
    priceAmountMicros,
    currencyCode,
    billingCycleCount,
    recurrenceMode,
    period,
    isFreeTrial,
    paymentMode,
  );
}

@immutable
class AppActorPackage {
  final String id;

  /// Developer-defined stable key for this package (e.g. `'pro_monthly'`),
  /// or `null` when none is assigned. Never falls back to [id], [packageType],
  /// or [productId].
  final String? lookupKey;
  final AppActorPackageType packageType;
  final String productId;
  final String? storeProductId;
  final AppActorProductType productType;
  final AppActorStore store;
  final String? basePlanId;
  final String? offerId;
  final String? localizedPriceString;
  final int? priceAmountMicros;
  final double? price;
  final String? currencyCode;
  final String? displayName;
  final String? productName;
  final String? productDescription;
  final Map<String, String>? metadata;
  final int? tokenAmount;
  final int? position;
  final String? serverId;
  final String? offeringId;
  final String? subscriptionGroupId;
  final AppActorSubscriptionPeriod? subscriptionPeriod;
  final AppActorSubscriptionOffer? introductoryOffer;
  final List<AppActorSubscriptionOffer> promotionalOffers;
  final List<AppActorPricingPhase> pricingPhases;

  const AppActorPackage({
    required this.id,
    this.lookupKey,
    this.packageType = AppActorPackageType.custom,
    required this.productId,
    this.storeProductId,
    this.productType = AppActorProductType.unknown,
    this.store = AppActorStore.unknown,
    this.basePlanId,
    this.offerId,
    this.localizedPriceString,
    this.priceAmountMicros,
    this.price,
    this.currencyCode,
    this.displayName,
    this.productName,
    this.productDescription,
    this.metadata,
    this.tokenAmount,
    this.position,
    this.serverId,
    this.offeringId,
    this.subscriptionGroupId,
    this.subscriptionPeriod,
    this.introductoryOffer,
    this.promotionalOffers = const [],
    this.pricingPhases = const [],
  });

  /// Checks whether the current user is eligible for this package's introductory offer.
  ///
  /// On Google Play (`AppActorStore.playStore`), eligibility is already applied when
  /// offers are loaded, so this returns synchronously without a bridge call. On the App Store
  /// (and other stores), this awaits the native SDK's shared background check when
  /// [introductoryOffer] is present without starting a duplicate StoreKit query.
  Future<bool> checkIntroOfferEligibility() async {
    if (store == AppActorStore.playStore) {
      return introductoryOffer != null ||
          pricingPhases.any((phase) => phase.isFreeTrial);
    }
    if (introductoryOffer == null) return false;
    final result = await AppActorPlatform.execute(
      MethodNames.checkIntroOfferEligibility,
      {
        'package_id': id,
        if (offeringId != null) 'offering_id': offeringId,
      },
    );
    return result['value'] == true;
  }

  factory AppActorPackage.fromJson(Map<String, dynamic> json) {
    return AppActorPackage(
      id: json['id'] as String? ?? '',
      lookupKey: _normalizePackageLookupKey(json['lookup_key']),
      packageType: AppActorPackageType.fromString(
        json['package_type'] as String? ?? 'custom',
      ),
      productId: json['product_id'] as String? ?? '',
      storeProductId: json['store_product_id'] as String?,
      productType: AppActorProductType.fromString(
        json['product_type'] as String? ?? 'unknown',
      ),
      store: AppActorStore.fromString(json['store'] as String? ?? 'unknown'),
      basePlanId: json['base_plan_id'] as String?,
      offerId: json['offer_id'] as String?,
      localizedPriceString: json['localized_price_string'] as String?,
      priceAmountMicros: (json['price_amount_micros'] as num?)?.toInt(),
      price: (json['price'] as num?)?.toDouble(),
      currencyCode: json['currency_code'] as String?,
      displayName: json['display_name'] as String?,
      productName: json['product_name'] as String?,
      productDescription: json['product_description'] as String?,
      metadata: json['metadata'] != null
          ? Map<String, String>.from(json['metadata'] as Map)
          : null,
      tokenAmount: (json['token_amount'] as num?)?.toInt(),
      position: (json['position'] as num?)?.toInt(),
      serverId: json['server_id'] as String?,
      offeringId: json['offering_id'] as String?,
      subscriptionGroupId: json['subscription_group_id'] as String?,
      subscriptionPeriod: json['subscription_period'] is Map
          ? AppActorSubscriptionPeriod.fromJson(
              Map<String, dynamic>.from(json['subscription_period'] as Map),
            )
          : null,
      introductoryOffer: json['introductory_offer'] is Map
          ? AppActorSubscriptionOffer.fromJson(
              Map<String, dynamic>.from(json['introductory_offer'] as Map),
            )
          : null,
      promotionalOffers: json['promotional_offers'] is List
          ? (json['promotional_offers'] as List)
                .whereType<Map>()
                .map(
                  (e) => AppActorSubscriptionOffer.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
      pricingPhases: json['pricing_phases'] is List
          ? (json['pricing_phases'] as List)
                .whereType<Map>()
                .map(
                  (e) => AppActorPricingPhase.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .toList()
          : const [],
    );
  }

  @override
  String toString() =>
      'AppActorPackage(id: $id, lookupKey: $lookupKey, productId: $productId, '
      '${localizedPriceString ?? price}, store: $store)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorPackage &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          lookupKey == other.lookupKey &&
          packageType == other.packageType &&
          productId == other.productId &&
          storeProductId == other.storeProductId &&
          productType == other.productType &&
          store == other.store &&
          basePlanId == other.basePlanId &&
          offerId == other.offerId &&
          localizedPriceString == other.localizedPriceString &&
          priceAmountMicros == other.priceAmountMicros &&
          price == other.price &&
          currencyCode == other.currencyCode &&
          displayName == other.displayName &&
          productName == other.productName &&
          productDescription == other.productDescription &&
          mapEquals(metadata, other.metadata) &&
          tokenAmount == other.tokenAmount &&
          position == other.position &&
          serverId == other.serverId &&
          offeringId == other.offeringId &&
          subscriptionGroupId == other.subscriptionGroupId &&
          subscriptionPeriod == other.subscriptionPeriod &&
          introductoryOffer == other.introductoryOffer &&
          listEquals(promotionalOffers, other.promotionalOffers) &&
          listEquals(pricingPhases, other.pricingPhases);

  @override
  int get hashCode => Object.hashAll([
    id,
    lookupKey,
    packageType,
    productId,
    storeProductId,
    productType,
    store,
    basePlanId,
    offerId,
    localizedPriceString,
    priceAmountMicros,
    price,
    currencyCode,
    displayName,
    productName,
    productDescription,
    metadata?.length,
    tokenAmount,
    position,
    serverId,
    offeringId,
    subscriptionGroupId,
    subscriptionPeriod,
    introductoryOffer,
    Object.hashAll(promotionalOffers),
    Object.hashAll(pricingPhases),
  ]);
}
