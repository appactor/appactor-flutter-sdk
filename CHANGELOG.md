# Changelog

## 0.0.3

- Added `AppActorWebPurchaseRedemptionStatus.expired` (decoded from wire `"expired"`) and `AppActorWebPurchaseRedemptionResult.isExpired`.
- **Breaking (compile-time):** Callers using exhaustive `switch` expressions/statements over `AppActorWebPurchaseRedemptionStatus` must handle the new `expired` case.
- Updated iOS native layer to `AppActorPlugin` `0.0.3` and Android native layer to `com.appactor.sdk:appactor-plugin:0.0.3`.

## 0.0.2

- Added typed integration APIs (`setIntegrationConsent`, `setIntegrationIdentifier`, `setIntegrationIdentifiers`, `clearIntegrationIdentifier`, `collectDeviceIdentifiers`) and `AppActorOptions.integrationEnvironment`.
- Added `AppActorIntegrationIdentifier`, `AppActorIntegrationConsentPurpose`, `AppActorIntegrationConsentDecision`, and `AppActorIntegrationEnvironment` enums.
- Updated iOS native layer to `AppActorPlugin` `0.0.2` (RevenueCat-aligned privacy manifest, zero `AdSupport`/`ATT` linkage) and Android native layer to `com.appactor.sdk:appactor-plugin:0.0.2` (zero `AD_ID` permission).

## 0.0.1

Initial release of `appactor` for Flutter. Manage in-app purchases, subscriptions,
and entitlements on iOS and Android.

- iOS 16+ uses Swift Package Manager with AppActorPlugin 0.0.1.
- Android API 26+ uses `com.appactor.sdk:appactor-plugin:0.0.1` from Maven Central.
- To migrate from `appactor_flutter`, follow the installation steps in the README.
