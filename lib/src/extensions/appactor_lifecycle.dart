import 'package:flutter/foundation.dart'
    show TargetPlatform, debugPrint, defaultTargetPlatform;

import '../appactor.dart';
import '../appactor_platform.dart';
import '../appactor_ui.dart';
import '../internal/method_names.dart';
import '../models/appactor_options.dart';
import '../sdk_version.dart';
import 'appactor_identity.dart';

AppActorAsaOptions? _searchAdsOptions;

extension AppActorLifecycle on AppActor {
  /// Enables Apple Search Ads attribution tracking.
  /// Must be called before [configure]. iOS only — the native enable call runs
  /// immediately after configure completes.
  void enableSearchAdsTracking({AppActorAsaOptions? options}) {
    _searchAdsOptions = options ?? const AppActorAsaOptions();
  }

  /// Configures the SDK with the given API key.
  ///
  /// Accepts either a single `String` API key or `AppActorPlatformKeys`
  /// for apps that use separate iOS and Android public keys.
  ///
  /// Non-blocking on network I/O: initializes local state, disk caches, and
  /// store observers immediately, while network bootstrap and receipt sync run
  /// in the background. Pass [appUserId] to start with an explicit identity.
  /// When omitted, the native SDK reuses a cached ID or creates a new
  /// anonymous user.
  Future<void> configure(
    Object apiKey, {
    String? appUserId,
    AppActorOptions? options,
  }) async {
    // Hot restart safety: native SDK stays alive across Dart VM restarts.
    // Re-register the method call handler so events flow again.
    AppActorPlatform.ensureInitialized();
    final resolvedApiKey = _resolveApiKey(apiKey);
    final identityTokenProvider = options?.identityTokenProvider;
    int? providerGeneration;
    if (identityTokenProvider != null) {
      providerGeneration =
          await enableIdentityTokenProvider(identityTokenProvider);
    }
    final params = <String, dynamic>{
      'api_key': resolvedApiKey,
      if (appUserId != null) 'app_user_id': appUserId,
      'options': {
        ...?options?.toJson(),
        'platform_info': {'flavor': 'flutter', 'version': appActorSdkVersion},
      },
    };
    try {
      await AppActorPlatform.execute(MethodNames.configure, params);
    } catch (_) {
      if (providerGeneration != null) {
        await rollbackIdentityTokenProviderIfCurrent(providerGeneration);
      }
      rethrow;
    }

    if (_searchAdsOptions != null &&
        defaultTargetPlatform == TargetPlatform.iOS) {
      // Apple Search Ads tracking is an optional attribution side-effect.
      // The core native configure above already succeeded, so a failure here
      // must not reject configure() and make callers treat the SDK as
      // un-configured. Swallow and log instead.
      try {
        await AppActorPlatform.execute(
          MethodNames.enableAppleSearchAdsTracking,
          _searchAdsOptions!.toJson(),
        );
      } catch (e, st) {
        debugPrint(
          'AppActor: failed to enable Apple Search Ads tracking: $e\n$st',
        );
      }
    }
  }

  Future<void> reset() async {
    clearLocalIdentityTokenProvider();
    await AppActorPlatform.execute(MethodNames.reset);
    AppActorPlatform.resetState();
    clearAppActorUIPresentations();
    _searchAdsOptions = null;
  }

  Future<String> sdkVersion() async {
    final result = await AppActorPlatform.execute(MethodNames.getSdkVersion);
    return result['value'] as String? ?? '';
  }

  Future<void> setLogLevel(AppActorLogLevel level) async {
    await AppActorPlatform.execute(MethodNames.setLogLevel, {
      'log_level': level.wireValue,
    });
  }
}

String _resolveApiKey(Object apiKey) {
  if (apiKey is String) return apiKey;
  if (apiKey is AppActorPlatformKeys) {
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
        return apiKey.ios;
      case TargetPlatform.android:
        return apiKey.android;
      case TargetPlatform.fuchsia:
      case TargetPlatform.linux:
      case TargetPlatform.macOS:
      case TargetPlatform.windows:
        throw UnsupportedError(
          'AppActorPlatformKeys is only supported on iOS and Android.',
        );
    }
  }

  throw ArgumentError.value(
    apiKey,
    'apiKey',
    'Expected a String or AppActorPlatformKeys.',
  );
}
