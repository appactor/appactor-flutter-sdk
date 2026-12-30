enum AppActorStore {
  playStore,
  appStore,
  stripe,
  promotional,
  unknown;

  String get wireValue => switch (this) {
        playStore => 'play_store',
        appStore => 'app_store',
        _ => name,
      };

  static AppActorStore fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorPackageType {
  weekly,
  monthly,
  twoMonth,
  threeMonth,
  sixMonth,
  annual,
  lifetime,
  consumable,
  custom;

  String get wireValue => switch (this) {
        twoMonth => 'two_month',
        threeMonth => 'three_month',
        sixMonth => 'six_month',
        _ => name,
      };

  static AppActorPackageType fromString(String value) {
    return switch (value) {
      'two_month' || 'two_months' || 'twoMonth' => twoMonth,
      'three_month' || 'three_months' || 'threeMonth' => threeMonth,
      'six_month' || 'six_months' || 'sixMonth' => sixMonth,
      _ => () {
          for (final e in values) {
            if (e.wireValue == value || e.name == value) return e;
          }
          return custom;
        }(),
    };
  }
}

enum AppActorProductType {
  subscription,
  nonRenewingSubscription,
  nonConsumable,
  consumable,
  unknown;

  String get wireValue => switch (this) {
        nonRenewingSubscription => 'non_renewing_subscription',
        nonConsumable => 'non_consumable',
        _ => name,
      };

  static AppActorProductType fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorOwnershipType {
  purchased,
  familyShared,
  promotional,
  unknown;

  String get wireValue => switch (this) {
        familyShared => 'family_shared',
        _ => name,
      };

  static AppActorOwnershipType fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorPeriodType {
  weekly,
  monthly,
  twoMonth,
  threeMonth,
  sixMonth,
  annual,
  lifetime,
  normal,
  trial,
  intro,
  unknown;

  String get wireValue => switch (this) {
        twoMonth => 'two_month',
        threeMonth => 'three_month',
        sixMonth => 'six_month',
        _ => name,
      };

  static AppActorPeriodType fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorSubscriptionStatus {
  active,
  gracePeriod,
  billingRetry,
  paused,
  onHold,
  expired,
  revoked,
  upgraded,
  unknown;

  String get wireValue => switch (this) {
        gracePeriod => 'grace_period',
        billingRetry => 'billing_retry',
        onHold => 'on_hold',
        _ => name,
      };

  static AppActorSubscriptionStatus fromString(String value) {
    if (value == 'grace') return gracePeriod;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorCancellationReason {
  customerCancelled,
  developerCancelled,
  unknown;

  String get wireValue => switch (this) {
        customerCancelled => 'customer_cancelled',
        developerCancelled => 'developer_cancelled',
        _ => name,
      };

  static AppActorCancellationReason fromString(String value) {
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorConfigValueType {
  boolean,
  number,
  string,
  json,
  unknown;

  String get wireValue => name;

  static AppActorConfigValueType fromString(String value) {
    for (final e in values) {
      if (e.name == value) return e;
    }
    return unknown;
  }
}

enum AppActorStoreCapability {
  purchases,
  subscriptions,
  inAppProducts,
  purchaseHistory,
  storefront;

  String get wireValue => switch (this) {
        inAppProducts => 'in_app_products',
        purchaseHistory => 'purchase_history',
        _ => name,
      };

  static AppActorStoreCapability? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}

enum AppActorSubscriptionReplacementMode {
  withTimeProration,
  chargeProrated,
  withoutProration,
  chargeFullPrice,
  deferred;

  String get wireValue => switch (this) {
        withTimeProration => 'with_time_proration',
        chargeProrated => 'charge_prorated',
        withoutProration => 'without_proration',
        chargeFullPrice => 'charge_full_price',
        _ => name,
      };

  static AppActorSubscriptionReplacementMode? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}

enum AppActorIntegrationIdentifier {
  appsFlyerId,
  adjustAdid,
  appMetricaDeviceId,
  singularDeviceId,
  ga4AppInstanceId,
  amplitudeDeviceId,
  appMetricaProfileId,
  branchDeveloperIdentity,
  metaFbc,
  metaFbp,
  ga4ClientId,
  oneSignalExternalId,
  brazeExternalId,
  postHogDistinctId,
  mixpanelDistinctId,
  amplitudeUserId;

  String get wireValue => switch (this) {
        appsFlyerId => 'appsflyer_id',
        adjustAdid => 'adjust_adid',
        appMetricaDeviceId => 'appmetrica_device_id',
        singularDeviceId => 'singular_device_id',
        ga4AppInstanceId => 'ga4_app_instance_id',
        amplitudeDeviceId => 'amplitude_device_id',
        appMetricaProfileId => 'appmetrica_profile_id',
        branchDeveloperIdentity => 'branch_developer_identity',
        metaFbc => 'meta_fbc',
        metaFbp => 'meta_fbp',
        ga4ClientId => 'ga4_client_id',
        oneSignalExternalId => 'onesignal_external_id',
        brazeExternalId => 'braze_external_id',
        postHogDistinctId => 'posthog_distinct_id',
        mixpanelDistinctId => 'mixpanel_distinct_id',
        amplitudeUserId => 'amplitude_user_id',
      };

  static AppActorIntegrationIdentifier? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}

enum AppActorIntegrationConsentPurpose {
  attribution,
  advertising,
  analyticsIdentity;

  String get wireValue => switch (this) {
        analyticsIdentity => 'analytics_identity',
        _ => name,
      };

  static AppActorIntegrationConsentPurpose? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}

enum AppActorIntegrationConsentDecision {
  granted,
  denied;

  String get wireValue => name;

  static AppActorIntegrationConsentDecision? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}

enum AppActorIntegrationEnvironment {
  production,
  sandbox;

  String get wireValue => name;

  static AppActorIntegrationEnvironment? fromString(String? value) {
    if (value == null) return null;
    for (final e in values) {
      if (e.wireValue == value || e.name == value) return e;
    }
    return null;
  }
}
