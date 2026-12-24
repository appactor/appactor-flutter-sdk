import 'package:flutter/foundation.dart';

import 'appactor_error.dart';
import 'customer_info.dart';

/// A parsed web-purchase redemption token (for example from a Stripe checkout
/// bounce URL containing `#token=<token>`).
///
/// The token is a bearer credential — never log [token].
@immutable
class AppActorWebPurchaseRedemption {
  static final RegExp _tokenRegex = RegExp(r'^[A-Za-z0-9_-]{1,256}$');
  static const List<String> _parameterKeys = ['token', 'redemption_token'];

  final String token;

  const AppActorWebPurchaseRedemption._(this.token);

  /// Creates a redemption handle from a raw token string.
  /// Returns `null` if blank or outside the URL-safe base64 alphabet.
  static AppActorWebPurchaseRedemption? fromToken(String token) {
    final trimmed = token.trim();
    if (!_tokenRegex.hasMatch(trimmed)) return null;
    return AppActorWebPurchaseRedemption._(trimmed);
  }

  /// Parses a redemption link [Uri].
  ///
  /// Checks the URL fragment first (the backend emits `#token=<token>` so the
  /// bearer credential is never sent in HTTP requests or referrer headers), then
  /// falls back to `token` or `redemption_token` query parameters.
  static AppActorWebPurchaseRedemption? parse(Uri uri) {
    if (uri.hasFragment && uri.fragment.isNotEmpty) {
      final fragmentToken = _extractParameter(uri.fragment);
      if (fragmentToken != null) return fromToken(fragmentToken);
    }
    if (uri.hasQuery && uri.query.isNotEmpty) {
      final queryToken = _extractParameter(uri.query);
      if (queryToken != null) return fromToken(queryToken);
    }
    return null;
  }

  /// Parses a redemption link URL string.
  static AppActorWebPurchaseRedemption? parseUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return null;
    return parse(uri);
  }

  static String? _extractParameter(String rawPairs) {
    final found = <String, String>{};
    for (final pair in rawPairs.split('&')) {
      if (pair.isEmpty) continue;
      final eq = pair.indexOf('=');
      if (eq <= 0) continue;
      final key = _decodeComponent(pair.substring(0, eq));
      if (!_parameterKeys.contains(key) || found.containsKey(key)) continue;
      final value = _decodeComponent(pair.substring(eq + 1));
      if (value.isNotEmpty) {
        found[key] = value;
      }
    }
    for (final key in _parameterKeys) {
      final value = found[key];
      if (value != null) return value;
    }
    return null;
  }

  static String _decodeComponent(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppActorWebPurchaseRedemption &&
          runtimeType == other.runtimeType &&
          token == other.token;

  @override
  int get hashCode => token.hashCode;
}

/// Outcome category for [AppActorWebPurchaseRedemptionResult].
enum AppActorWebPurchaseRedemptionStatus {
  success,
  invalidToken,
  alreadyOwned,
  expired,
  error;

  static AppActorWebPurchaseRedemptionStatus fromWire(String? value) {
    switch (value) {
      case 'success':
        return AppActorWebPurchaseRedemptionStatus.success;
      case 'already_owned':
        return AppActorWebPurchaseRedemptionStatus.alreadyOwned;
      case 'invalid_token':
        return AppActorWebPurchaseRedemptionStatus.invalidToken;
      case 'expired':
        return AppActorWebPurchaseRedemptionStatus.expired;
      default:
        return AppActorWebPurchaseRedemptionStatus.error;
    }
  }
}

/// Result of redeeming a web purchase token against `POST /v1/payment/redemptions/stripe`.
@immutable
class AppActorWebPurchaseRedemptionResult {
  final AppActorWebPurchaseRedemptionStatus status;
  final AppActorCustomerInfo? customerInfo;
  final AppActorError? error;

  const AppActorWebPurchaseRedemptionResult({
    required this.status,
    this.customerInfo,
    this.error,
  });

  bool get isSuccess => status == AppActorWebPurchaseRedemptionStatus.success;
  bool get isInvalidToken =>
      status == AppActorWebPurchaseRedemptionStatus.invalidToken;
  bool get isAlreadyOwned =>
      status == AppActorWebPurchaseRedemptionStatus.alreadyOwned;
  bool get isExpired => status == AppActorWebPurchaseRedemptionStatus.expired;
  bool get isError => status == AppActorWebPurchaseRedemptionStatus.error;

  factory AppActorWebPurchaseRedemptionResult.fromJson(
      Map<String, dynamic> json) {
    final status =
        AppActorWebPurchaseRedemptionStatus.fromWire(json['result'] as String?);
    final rawInfo = json['customer_info'];
    final rawError = json['error'];
    return AppActorWebPurchaseRedemptionResult(
      status: status,
      customerInfo: rawInfo is Map<String, dynamic>
          ? AppActorCustomerInfo.fromJson(rawInfo)
          : null,
      error: rawError is Map<String, dynamic>
          ? AppActorError.fromJson(rawError)
          : null,
    );
  }
}
