import 'dart:async';

import '../appactor.dart';
import '../appactor_platform.dart';
import '../internal/method_names.dart';
import '../models/appactor_options.dart';
import '../models/customer_info.dart';

AppActorIdentityTokenProvider? _identityTokenProvider;
StreamSubscription<Map<String, dynamic>>? _identityTokenSubscription;
int _identityTokenProviderGeneration = 0;

/// Clears the active local identity token provider without calling native.
/// Internal — hidden from the public package export.
void clearLocalIdentityTokenProvider() {
  _identityTokenProviderGeneration++;
  _identityTokenProvider = null;
  final subscription = _identityTokenSubscription;
  _identityTokenSubscription = null;
  if (subscription != null) {
    unawaited(subscription.cancel());
  }
}

/// Enables [provider] and returns its generation if it remains active.
/// Internal — hidden from the public package export.
Future<int?> enableIdentityTokenProvider(
  AppActorIdentityTokenProvider provider,
) async {
  final generation = ++_identityTokenProviderGeneration;
  final previousProvider = _identityTokenProvider;
  final previousSubscription = _identityTokenSubscription;
  await AppActorPlatform.ensureListening();
  if (generation != _identityTokenProviderGeneration) return null;
  _identityTokenProvider = provider;
  _identityTokenSubscription ??= AppActorPlatform.identityTokenRequestedEvents
      .listen(_handleIdentityTokenRequested);
  try {
    await AppActorPlatform.execute(
      MethodNames.setIdentityTokenProviderEnabled,
      {'enabled': true},
    );
  } catch (_) {
    if (generation == _identityTokenProviderGeneration) {
      _identityTokenProvider = previousProvider;
      if (previousProvider == null && previousSubscription == null) {
        final subscription = _identityTokenSubscription;
        _identityTokenSubscription = null;
        if (subscription != null) {
          unawaited(subscription.cancel());
        }
      }
    }
    rethrow;
  }
  return generation == _identityTokenProviderGeneration ? generation : null;
}

/// Rolls back the active provider if [generation] has not been superseded.
/// Internal — hidden from the public package export.
Future<void> rollbackIdentityTokenProviderIfCurrent(int generation) async {
  if (_identityTokenProviderGeneration != generation) return;
  clearLocalIdentityTokenProvider();
  try {
    await AppActorPlatform.execute(
      MethodNames.setIdentityTokenProviderEnabled,
      {'enabled': false},
    );
  } catch (_) {
    // Swallow rollback errors so the original error propagates.
  }
}

Future<void> _handleIdentityTokenRequested(Map<String, dynamic> data) async {
  final rawCallId = data['call_id'];
  if (rawCallId is! String || rawCallId.trim().isEmpty) return;
  final callId = rawCallId;
  final forceRefresh = data['force_refresh'] == true;

  final activeProvider = _identityTokenProvider;
  Map<String, dynamic> response;
  if (activeProvider == null) {
    response = {
      'call_id': callId,
      'error': 'Identity token provider cleared',
    };
  } else {
    try {
      final token = await activeProvider(forceRefresh);
      response = {
        'call_id': callId,
        'token': token,
      };
    } catch (_) {
      response = {
        'call_id': callId,
        'error': 'Identity token provider failed',
      };
    }
  }

  try {
    await AppActorPlatform.execute(
      MethodNames.completeIdentityTokenRequest,
      response,
    );
  } catch (_) {
    // Late completion transport errors are swallowed silently to avoid
    // crashing the isolate or logging sensitive token details.
  }
}

extension AppActorIdentity on AppActor {
  Future<void> setIdentityTokenProvider(
    AppActorIdentityTokenProvider? provider,
  ) async {
    if (provider != null) {
      await enableIdentityTokenProvider(provider);
      return;
    }

    clearLocalIdentityTokenProvider();
    await AppActorPlatform.execute(
      MethodNames.setIdentityTokenProviderEnabled,
      {'enabled': false},
    );
  }

  Future<AppActorCustomerInfo> logIn(String appUserId) async {
    final result = await AppActorPlatform.execute(MethodNames.logIn, {
      'new_app_user_id': appUserId,
    });
    return AppActorCustomerInfo.fromJson(result);
  }

  Future<AppActorCustomerInfo> logInWithIdentityToken() async {
    final result = await AppActorPlatform.execute(
      MethodNames.logInWithIdentityToken,
    );
    return AppActorCustomerInfo.fromJson(result);
  }

  Future<bool> logOut() async {
    final result = await AppActorPlatform.execute(MethodNames.logOut);
    return result['value'] == true;
  }

  Future<String?> getAppUserId() async {
    final result = await AppActorPlatform.execute(MethodNames.getAppUserId);
    return result['value'] as String?;
  }

  Future<bool> getIsAnonymous() async {
    final result = await AppActorPlatform.execute(MethodNames.getIsAnonymous);
    return result['value'] == true;
  }
}
