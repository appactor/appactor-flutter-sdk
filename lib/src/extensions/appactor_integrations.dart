import '../appactor.dart';
import '../appactor_platform.dart';
import '../internal/method_names.dart';
import '../models/enums.dart';

extension AppActorIntegrations on AppActor {
  Future<void> setIntegrationConsent(
    AppActorIntegrationConsentPurpose purpose,
    AppActorIntegrationConsentDecision decision,
  ) async {
    await AppActorPlatform.execute(MethodNames.setIntegrationConsent, {
      'purpose': purpose.wireValue,
      'decision': decision.wireValue,
    });
  }

  Future<void> setIntegrationIdentifier(
    AppActorIntegrationIdentifier identifier,
    String value,
  ) async {
    await AppActorPlatform.execute(MethodNames.setIntegrationIdentifier, {
      'identifier': identifier.wireValue,
      'value': value,
    });
  }

  Future<void> setIntegrationIdentifiers(
    Map<AppActorIntegrationIdentifier, String> identifiers,
  ) async {
    await AppActorPlatform.execute(MethodNames.setIntegrationIdentifiers, {
      'identifiers': {
        for (final entry in identifiers.entries)
          entry.key.wireValue: entry.value,
      },
    });
  }

  Future<void> clearIntegrationIdentifier(
    AppActorIntegrationIdentifier identifier,
  ) async {
    await AppActorPlatform.execute(MethodNames.clearIntegrationIdentifier, {
      'identifier': identifier.wireValue,
    });
  }

  Future<void> collectDeviceIdentifiers({String? idfa}) async {
    await AppActorPlatform.execute(MethodNames.collectDeviceIdentifiers, {
      if (idfa != null) 'idfa': idfa,
    });
  }
}
