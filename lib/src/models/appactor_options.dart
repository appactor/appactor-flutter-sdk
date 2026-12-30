import 'package:flutter/foundation.dart';

import 'enums.dart';

typedef AppActorIdentityTokenProvider = Future<String?> Function(
  bool forceRefresh,
);

enum AppActorLogLevel {
  debug,
  verbose,
  info,
  warn,
  error;

  String get wireValue => name;

  static AppActorLogLevel fromString(String value) {
    return AppActorLogLevel.values.firstWhere(
      (e) => e.name == value,
      orElse: () => AppActorLogLevel.info,
    );
  }
}

@immutable
class AppActorOptions {
  final AppActorLogLevel? logLevel;
  final AppActorIntegrationEnvironment? integrationEnvironment;
  final AppActorIdentityTokenProvider? identityTokenProvider;

  const AppActorOptions({
    this.logLevel,
    this.integrationEnvironment,
    this.identityTokenProvider,
  });

  Map<String, dynamic> toJson() {
    return {
      if (logLevel != null) 'log_level': logLevel!.wireValue,
      if (integrationEnvironment != null)
        'integration_environment': integrationEnvironment!.wireValue,
    };
  }

  @override
  String toString() =>
      'AppActorOptions('
      'logLevel: $logLevel, '
      'integrationEnvironment: $integrationEnvironment, '
      'hasIdentityTokenProvider: ${identityTokenProvider != null})';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorOptions &&
          runtimeType == other.runtimeType &&
          logLevel == other.logLevel &&
          integrationEnvironment == other.integrationEnvironment &&
          identityTokenProvider == other.identityTokenProvider;

  @override
  int get hashCode =>
      Object.hash(logLevel, integrationEnvironment, identityTokenProvider);
}

/// Platform-specific public API keys for Flutter wrappers.
///
/// Pass this to `AppActor.instance.configure(...)` when your iOS and Android
/// apps use different AppActor public keys.
@immutable
class AppActorPlatformKeys {
  final String ios;
  final String android;

  const AppActorPlatformKeys({required this.ios, required this.android});

  @override
  String toString() => 'AppActorPlatformKeys(ios: $ios, android: $android)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorPlatformKeys &&
          runtimeType == other.runtimeType &&
          ios == other.ios &&
          android == other.android;

  @override
  int get hashCode => Object.hash(ios, android);
}

/// Configuration for Apple Search Ads attribution tracking.
@immutable
class AppActorAsaOptions {
  /// Automatically track purchases for ASA attribution linking.
  final bool autoTrackPurchases;

  /// Track purchase events in sandbox environments.
  final bool trackInSandbox;

  /// Enable verbose ASA-specific debug logging.
  final bool debugMode;

  const AppActorAsaOptions({
    this.autoTrackPurchases = true,
    this.trackInSandbox = false,
    this.debugMode = false,
  });

  Map<String, dynamic> toJson() {
    return {
      'auto_track_purchases': autoTrackPurchases,
      'track_in_sandbox': trackInSandbox,
      'debug_mode': debugMode,
    };
  }

  @override
  String toString() =>
      'AppActorAsaOptions('
      'autoTrackPurchases: $autoTrackPurchases, '
      'trackInSandbox: $trackInSandbox, '
      'debugMode: $debugMode)';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorAsaOptions &&
          runtimeType == other.runtimeType &&
          autoTrackPurchases == other.autoTrackPurchases &&
          trackInSandbox == other.trackInSandbox &&
          debugMode == other.debugMode;

  @override
  int get hashCode =>
      Object.hash(autoTrackPurchases, trackInSandbox, debugMode);
}
