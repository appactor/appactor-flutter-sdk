const Set<String> legacyReservedAttributeAliases = {
  'appVersion',
  'appBuild',
  'sdkVersion',
  'platform',
  'platformFlavor',
  'platformVersion',
  'osVersion',
  'deviceModel',
  'bundleId',
  'locale',
  'timezone',
  'storefrontCountry',
  'ipCountry',
  'localeCountry',
  'attConsentStatus',
  'deviceLocale',
  'userCountry',
  'userCountrySource',
};

bool isLegacyReservedAttributeAlias(String key) =>
    legacyReservedAttributeAliases.contains(key);
