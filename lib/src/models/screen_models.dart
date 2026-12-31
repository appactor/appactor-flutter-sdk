import 'package:flutter/foundation.dart';

import '../internal/deep_equals.dart';

/// Deployment environment for live screen placements.
enum AppActorScreenEnvironment {
  production('production'),
  sandbox('sandbox');

  const AppActorScreenEnvironment(this.wireValue);

  final String wireValue;

  static AppActorScreenEnvironment fromString(String? raw) => switch (raw) {
        'sandbox' => sandbox,
        _ => production,
      };
}

/// Outcome status returned by a host custom screen action handler.
enum AppActorScreenCustomActionStatus {
  completed('completed'),
  cancelled('cancelled'),
  failed('failed'),
  ignored('ignored'),
  denied('denied'),
  restricted('restricted'),
  unavailable('unavailable');

  const AppActorScreenCustomActionStatus(this.wireValue);

  final String wireValue;
}

/// Result returned from a registered custom screen action handler.
@immutable
class AppActorScreenCustomActionResult {
  final AppActorScreenCustomActionStatus status;
  final String? value;
  final String? message;

  const AppActorScreenCustomActionResult._({
    required this.status,
    this.value,
    this.message,
  });

  /// Action completed successfully, optionally returning a string value.
  const AppActorScreenCustomActionResult.completed({String? value})
      : this._(
          status: AppActorScreenCustomActionStatus.completed,
          value: value,
        );

  /// Action was cancelled before completing.
  const AppActorScreenCustomActionResult.cancelled()
      : this._(status: AppActorScreenCustomActionStatus.cancelled);

  /// Action failed with an optional diagnostic message.
  const AppActorScreenCustomActionResult.failed({String? message})
      : this._(
          status: AppActorScreenCustomActionStatus.failed,
          message: message,
        );

  /// Action was intentionally ignored without error.
  const AppActorScreenCustomActionResult.ignored()
      : this._(status: AppActorScreenCustomActionStatus.ignored);

  /// Action was denied by policy or user choice.
  const AppActorScreenCustomActionResult.denied()
      : this._(status: AppActorScreenCustomActionStatus.denied);

  /// Action is restricted by device or account policy.
  const AppActorScreenCustomActionResult.restricted()
      : this._(status: AppActorScreenCustomActionStatus.restricted);

  /// Action is unavailable in the current environment.
  const AppActorScreenCustomActionResult.unavailable()
      : this._(status: AppActorScreenCustomActionStatus.unavailable);

  Map<String, dynamic> toJson() => {
        'status': status.wireValue,
        if (value != null) 'value': value,
        if (message != null) 'message': message,
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorScreenCustomActionResult &&
          runtimeType == other.runtimeType &&
          status == other.status &&
          value == other.value &&
          message == other.message;

  @override
  int get hashCode => Object.hash(status, value, message);

  @override
  String toString() =>
      'AppActorScreenCustomActionResult(status: ${status.wireValue}'
      '${value != null ? ', value: $value' : ''}'
      '${message != null ? ', message: $message' : ''})';
}

/// Metadata supplied to a registered custom screen action handler.
@immutable
class AppActorScreenActionContext {
  final String name;
  final String? screenId;
  final Map<String, dynamic> params;
  final Map<String, Object?> answers;
  final String? payload;

  const AppActorScreenActionContext({
    required this.name,
    this.screenId,
    this.params = const {},
    this.answers = const {},
    this.payload,
  });

  factory AppActorScreenActionContext.fromJson(Map<String, dynamic> json) {
    final rawParams = json['params'];
    final rawAnswers = json['answers'];
    final params = rawParams is Map
        ? Map<String, dynamic>.unmodifiable(Map<String, dynamic>.from(rawParams))
        : const <String, dynamic>{};
    return AppActorScreenActionContext(
      name: json['name'] as String? ?? '',
      screenId: json['screen_id'] as String?,
      params: params,
      answers: rawAnswers is Map
          ? Map<String, Object?>.unmodifiable(rawAnswers)
          : const {},
      payload: json['payload'] as String?,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorScreenActionContext &&
          runtimeType == other.runtimeType &&
          name == other.name &&
          screenId == other.screenId &&
          jsonValueEquals(params, other.params) &&
          jsonValueEquals(answers, other.answers) &&
          payload == other.payload;

  @override
  int get hashCode => Object.hash(
        name,
        screenId,
        jsonValueHash(params),
        jsonValueHash(answers),
        payload,
      );

  @override
  String toString() =>
      'AppActorScreenActionContext(name: $name, screenId: $screenId)';
}

/// External URL or deep-link request emitted by a presented screen.
@immutable
class AppActorScreenUrlRequest {
  final String url;
  final bool isDeepLink;
  final String? screenId;

  const AppActorScreenUrlRequest({
    required this.url,
    required this.isDeepLink,
    this.screenId,
  });

  factory AppActorScreenUrlRequest.fromJson(Map<String, dynamic> json) =>
      AppActorScreenUrlRequest(
        url: json['url'] as String? ?? '',
        isDeepLink: json['is_deep_link'] == true,
        screenId: json['screen_id'] as String?,
      );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorScreenUrlRequest &&
          runtimeType == other.runtimeType &&
          url == other.url &&
          isDeepLink == other.isDeepLink &&
          screenId == other.screenId;

  @override
  int get hashCode => Object.hash(url, isDeepLink, screenId);

  @override
  String toString() =>
      'AppActorScreenUrlRequest(url: $url, isDeepLink: $isDeepLink)';
}

/// Metadata describing the native screen bridge contract and capabilities.
@immutable
class AppActorUIBridgeInfo {
  final int contractVersion;
  final String sdkVersion;
  final String platform;
  final List<String> capabilities;

  const AppActorUIBridgeInfo({
    required this.contractVersion,
    required this.sdkVersion,
    required this.platform,
    required this.capabilities,
  });

  factory AppActorUIBridgeInfo.fromJson(Map<String, dynamic> json) {
    final rawCaps = json['capabilities'];
    return AppActorUIBridgeInfo(
      contractVersion: (json['contract_version'] as num?)?.toInt() ?? 0,
      sdkVersion: json['sdk_version'] as String? ?? '',
      platform: json['platform'] as String? ?? '',
      capabilities: rawCaps is List
          ? List<String>.unmodifiable(rawCaps.whereType<String>())
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorUIBridgeInfo &&
          runtimeType == other.runtimeType &&
          contractVersion == other.contractVersion &&
          sdkVersion == other.sdkVersion &&
          platform == other.platform &&
          listEquals(capabilities, other.capabilities);

  @override
  int get hashCode => Object.hash(
        contractVersion,
        sdkVersion,
        platform,
        Object.hashAll(capabilities),
      );

  @override
  String toString() =>
      'AppActorUIBridgeInfo(contractVersion: $contractVersion, '
      'platform: $platform, sdkVersion: $sdkVersion)';
}

/// Result of checking whether the native screen bridge supports required capabilities.
@immutable
class AppActorUICapabilityCheck {
  final bool supported;
  final List<String> missing;

  const AppActorUICapabilityCheck({
    required this.supported,
    required this.missing,
  });

  factory AppActorUICapabilityCheck.fromJson(Map<String, dynamic> json) {
    final rawMissing = json['missing'];
    return AppActorUICapabilityCheck(
      supported: json['supported'] == true,
      missing: rawMissing is List
          ? List<String>.unmodifiable(rawMissing.whereType<String>())
          : const [],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorUICapabilityCheck &&
          runtimeType == other.runtimeType &&
          supported == other.supported &&
          listEquals(missing, other.missing);

  @override
  int get hashCode => Object.hash(supported, Object.hashAll(missing));

  @override
  String toString() =>
      'AppActorUICapabilityCheck(supported: $supported, missing: $missing)';
}
