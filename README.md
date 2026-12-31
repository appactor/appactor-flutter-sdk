<h1 align="center" style="border-bottom: none">
<b>
    <a href="https://appactor.com">
        AppActor
    </a>
</b>
<br>In-App Purchase Infrastructure
<br>for Flutter
</h1>

<p align="center">
<a href="https://github.com/appactor/appactor-flutter-sdk/blob/main/LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg"></a>
<img src="https://img.shields.io/badge/iOS-16%2B-blue.svg">
<img src="https://img.shields.io/badge/Android-26%2B-green.svg">
<a href="https://pub.dev/packages/appactor"><img src="https://img.shields.io/pub/v/appactor.svg"></a>
</p>

AppActor handles in-app purchases, subscriptions, and entitlements so you can focus on building your app. One SDK for both iOS and Android.

## Installation

Run `flutter pub add appactor` or add the dependency to `pubspec.yaml`.

```yaml
dependencies:
  appactor: ^0.1.12
```

If you use `appactor_flutter`, remove it before adding `appactor`.
Replace `import 'package:appactor_flutter/appactor_flutter.dart';` with
`import 'package:appactor/appactor.dart';` and run `flutter pub get`.
Check the platform requirements below before upgrading.

### Android

The plugin uses `com.appactor.sdk:appactor-plugin:0.1.16` from Maven Central. No separate core dependency is required.

### iOS with Swift Package Manager

iOS builds require iOS 16+, Flutter 3.41+ and Swift Package Manager (SPM).
Flutter 3.44+ enables SPM by default. If needed, run `flutter config --enable-swift-package-manager`
and follow the [Flutter migration guide](https://docs.flutter.dev/packages-and-plugins/swift-package-manager/for-app-developers).

The plugin's [Package.swift](ios/appactor/Package.swift) resolves `AppActorPlugin` 0.1.17
and its `AppActor` dependency directly from GitHub.

## Quick Start

```dart
import 'package:appactor/appactor.dart';

// Configure once. Non-blocking on network I/O: initializes local state,
// disk caches, and store observers immediately while bootstrap sync runs
// in the background.
await AppActor.instance.configure(
  'pk_YOUR_API_KEY',
  // Optional: pass appUserId to start with an explicit identity.
  // Omit it to reuse a cached ID or create a new anonymous user.
  appUserId: 'user_123',
);

// Fetch offerings
final offerings = await AppActor.instance.getOfferings();

// Make a purchase
final result = await AppActor.instance.purchasePackage(
  offerings.current!.monthly!,
);
if (result.isPurchased) {
  // Server verified purchase; result.customerInfo is up to date.
} else if (result.isQueued) {
  // Store transaction succeeded locally and is queued for server verification
  // (e.g. transient network outage). Listen to onCustomerInfoUpdated for final state.
}
// Optional quantity must be at least 1. Android supports only quantity 1;
// higher quantities are rejected by the native bridge.

// Check entitlements
final info = await AppActor.instance.getCustomerInfo();
final isPremium = info.hasActiveEntitlement('premium');
```

## Screens and custom actions

After configuring `AppActor`, register actions before presenting the screen.
Use the action names from your screen and pass in your app's permission and
in-app review functions.

```dart
Future<void> showOnboarding({
  required Future<bool> Function() requestNotifications,
  required Future<void> Function() requestReview,
}) async {
  final ui = AppActorUI.instance;
  await ui.configure();
  await ui.registerScreenAction('request_notifications', (_) async {
    final granted = await requestNotifications();
    return granted
        ? const AppActorScreenCustomActionResult.completed()
        : const AppActorScreenCustomActionResult.denied();
  });
  await ui.registerScreenAction('request_review', (_) async {
    await requestReview();
    return const AppActorScreenCustomActionResult.completed();
  });
  await ui.presentPlacement('onboarding');
}
```

For reviews, `completed` means the app requested the prompt. The store decides
whether to show it.

## Offerings

```dart
// All offerings, or one by its offering key (the dashboard "lookup key").
// offerings.all is keyed by each offering's offeringKey (falling back to id).
final offerings = await AppActor.instance.getOfferings();
offerings.current;                          // the current offering
offerings.all;                              // Map<String, AppActorOffering> keyed by offeringKey
offerings.allOfferings;                     // List<AppActorOffering>, current first
offerings['onboarding'];                    // by offeringKey
offerings.offering('onboarding');           // by offeringKey or server id
final onboarding = await AppActor.instance.getOffering('onboarding'); // fetch + lookup in one call
final monthly = onboarding?.packageForLookupKey('pro_monthly');       // strict package lookup by lookupKey

// Subscription period, introductory/promotional offers, and Play pricing phases
if (monthly != null) {
  monthly.subscriptionPeriod;               // e.g. 1 month
  monthly.introductoryOffer;                // iOS & Android intro offer metadata
  monthly.introductoryOffer?.isFreeTrial;   // whether the intro offer is a free trial
  final isEligible = await monthly.checkIntroOfferEligibility(); // async on App Store, sync on Google Play
  monthly.promotionalOffers;                // iOS promotional offers
  monthly.pricingPhases;                    // Android Google Play pricing phases
}
```

## Customer Attributes

```dart
await AppActor.instance.setAttributes({
  'favorite_category': 'watch_faces',
  'signup_source': const AppActorAttributeValue.string('spring_campaign'),
  'last_seen': AppActorAttributeValue.dateTime(DateTime.now()),
  'feature_flags': const AppActorAttributeValue.boolList([true, false]),
});

await AppActor.instance.setEmail('user@example.com');
await AppActor.instance.setDisplayName('Ada Lovelace');
await AppActor.instance.setPhoneNumber('+15551234567');
```

`setAttribute()` and `setAttributes()` are for developer-defined custom
attributes only. Custom keys cannot use `$`, `appactor.`, or `integration.`
reserved prefixes. `DateTime` values are sent as a typed date envelope, boolean
arrays are supported, and `null` values are rejected; call
`unsetAttribute(key)` to remove a custom attribute.

Profile helpers such as `setEmail()`, `setDisplayName()`, and
`setPhoneNumber()` use native reserved profile routes. Native iOS/Android
automatically send privacy-safe SDK/device context during `configure()`, such
as platform, app version, SDK version, device model, bundle/package ID, locale,
and timezone.

## Purchase Sync

```dart
// Quiet store sync without draining the local receipt queue.
final refreshed = await AppActor.instance.syncPurchases();

// Deprecated alias for syncPurchases().
final quiet = await AppActor.instance.quietSyncPurchases();

// Explicit queue-drain API exposed by the native plugins.
final drained = await AppActor.instance.drainReceiptQueueAndRefreshCustomer();
```

## Platform Notes

- `configure()` is non-blocking on network I/O: it initializes local caches and store observers immediately and runs network bootstrap/sync in the background.
- `purchasePackage()` can return `AppActorPurchaseStatus.queued` (`result.isQueued`) when a store transaction succeeded locally and is queued for backend verification.
- Pass `appUserId:` to `configure()` if you want to start with a known user ID.
- Call `enableSearchAdsTracking()` before `configure()` if you use Apple Search Ads attribution on iOS.
- iOS-only APIs such as `presentOfferCodeRedeemSheet()`, `getAsaDiagnostics()`, and `purchaseFromIntent()` throw `UnsupportedError` on non-iOS platforms.

## Documentation

- [Customer attributes and profile context](doc/customer-attributes.md)

Visit [appactor.com/docs](https://appactor.com/docs) for full documentation.

## Contributing

- Open an issue for bug reports or feature requests
- Email us at [sdk@appactor.com](mailto:sdk@appactor.com)

## License

MIT License. See [LICENSE](LICENSE) for details.
