# Changelog

## 0.1.16

- Update appactor-plugin for Android to 0.1.20 to avoid resending an unchanged launch profile when custom attributes are pending. The iOS dependency remains at 0.1.21.

## 0.1.15

- Update AppActorPlugin for iOS to 0.1.21 and appactor-plugin for Android to 0.1.19. New anonymous users can now send their device profile and fetch customer info in one signed request. Includes the iOS fix for a launch acknowledgement arriving during first receipt preparation.

## 0.1.14

- Update AppActorPlugin for iOS to 0.1.19 and appactor-plugin for Android to 0.1.18. Flow screens now cross-fade on replace and reset and slide on push and back. Both platforms respect reduced motion.

## 0.1.13

- Updated the native dependencies to iOS AppActorPlugin 0.1.18 and Android appactor-plugin 0.1.17. The native SDKs prioritize the first two pages, share image downloads across sizes, and prevent stale previews after reset.

## 0.1.12

- Exposed screen answers through `AppActorScreenEventType.answersCollected` and `AppActorScreenActionContext.answers`.
- Fixed automatic dismissal retries on the next eligible purchase or restore and enabled `dismiss()` after a Flutter hot restart.
- Updated native SDKs to iOS `0.1.17` and Android `0.1.16`.

## 0.1.9

- Updated native pins to iOS `AppActorPlugin` `0.1.14` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.13` (Maven Central), bringing native SDK stabilization and 2-phase priority-lane media preload with URL-level image in-flight coalescing.

## 0.1.8

- Updated native pins to iOS `AppActorPlugin` `0.1.13` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.12` (Maven Central), bringing native SDK hardening across checkout integrity, presentation locks, hit-testing, SafeArea/IME, media, and typography parity.

## 0.1.7

- **Breaking:** Aligned `AppActorUI` with native SDKs: `presentPlacement(...)` and `presentPreview(...)` now return `Future<void>` and accept `dismissOnPurchase` (default `true`).
- **Breaking:** Removed `AppActorScreenHandle`, `dismissScreen(...)`, `recoverPresentation(...)`, `AppActorPresentationRecoveryState`, `registerPermissionHandler(...)`, `AppActorScreenPermissionKind`, and `AppActorPermissionResultStatus`.
- Added `AppActorUI.instance.isPresenting`, `AppActorUI.instance.dismiss()`, and global `AppActorUI.instance.onEvent(placementKey, event)` callback (with `null` `placementKey` for previews).
- Screen events now deliver in strict order (`local onEvent` -> `global onEvent` -> `onScreenEvent` stream) before wrapper-managed `dismissOnPurchase` auto-dismiss, keeping presentation entries active until native emits `dismissed`.
- Updated native pins to iOS `AppActorPlugin` `0.1.12` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.11` (Maven Central).

## 0.1.6

- Added direct `AppActorScreenEventType.customAction` (`custom_action`) event with `name` and optional `payload` on `onEvent` / `onScreenEvent` when a screen custom action has no registered `registerScreenAction` handler.
- Updated native pins to iOS `AppActorPlugin` `0.1.9` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.9` (Maven Central).

## 0.1.5

- Updated native pins to iOS `AppActorPlugin` `0.1.8` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.8` (Maven Central), adding native `requestReview`, `<Screen onAppear>`, and optional post-action navigation support.

## 0.1.4

- Updated native pins to iOS `AppActorPlugin` `0.1.7` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.7` (Maven Central).

## 0.1.3

- Updated native pins to iOS `AppActorPlugin` `0.1.6` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.6` (Maven Central), including live iOS intro-offer eligibility updates and Android UI parity fixes.

## 0.1.2

- Added provider JWT authentication support (`AppActorIdentityTokenProvider`, `AppActorOptions.identityTokenProvider`, `AppActor.instance.setIdentityTokenProvider(...)`, and `AppActor.instance.logInWithIdentityToken()`) for Firebase, Supabase, Clerk, and Custom OIDC.
- Updated native pins to iOS `AppActorPlugin` `0.1.5` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.5` (Maven Central), including synchronous native initialization and improved SwiftUI/Compose DX.

## 0.1.1

- Updated native pins to iOS `AppActorPlugin` `0.1.3` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.3` (Maven Central).
- Added media preloading, 75 MiB MP4 disk caching, automatic telemetry flush recovery, persistent local targeting attributes, and expanded localization via the updated native SDKs.

## 0.1.0

- Added single-package `AppActorUI` screen and placement bridge in `appactor` (`presentPlacement`, `presentPreview`, `dismissScreen`, `configure`, custom action/permission/URL handlers, and event stream).
- **Breaking:** Removed standalone experiment APIs (`getExperimentAssignment`, `getExperiment`, `trackExposure`, `AppActorExperiment`, `AppActorExperimentAssignment`, `AppActorExperimentTarget`, and the `get_experiment_assignment` / `track_experiment_exposure` wire methods).
- **Breaking:** Removed the passive `placement` parameter from `purchasePackage(...)`.
- Updated native pins to iOS `AppActorPlugin` `0.1.2` (GitHub SPM) and Android `com.appactor.sdk:appactor-plugin:0.1.2` (Maven Central).

## 0.0.3

- Added `AppActorWebPurchaseRedemptionStatus.expired` (decoded from wire `"expired"`) and `AppActorWebPurchaseRedemptionResult.isExpired`.
- **Breaking (compile-time):** Callers using exhaustive `switch` expressions/statements over `AppActorWebPurchaseRedemptionStatus` must handle the new `expired` case.
- Updated iOS native layer to `AppActorPlugin` `0.0.3` and Android native layer to `com.appactor.sdk:appactor-plugin:0.0.3`.

## 0.0.2

- Added typed integration APIs (`setIntegrationConsent`, `setIntegrationIdentifier`, `setIntegrationIdentifiers`, `clearIntegrationIdentifier`, `collectDeviceIdentifiers`) and `AppActorOptions.integrationEnvironment`.
- Added `AppActorIntegrationIdentifier`, `AppActorIntegrationConsentPurpose`, `AppActorIntegrationConsentDecision`, and `AppActorIntegrationEnvironment` enums.
- Updated iOS native layer to `AppActorPlugin` `0.0.2` (standard privacy manifest, zero `AdSupport`/`ATT` linkage) and Android native layer to `com.appactor.sdk:appactor-plugin:0.0.2` (zero `AD_ID` permission).

## 0.0.1

Initial release of `appactor` for Flutter. Manage in-app purchases, subscriptions,
and entitlements on iOS and Android.

- iOS 16+ uses Swift Package Manager with AppActorPlugin 0.0.1.
- Android API 26+ uses `com.appactor.sdk:appactor-plugin:0.0.1` from Maven Central.
- To migrate from `appactor_flutter`, follow the installation steps in the README.
