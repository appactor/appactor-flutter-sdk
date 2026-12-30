/// Wire method names for the AppActor platform channel.
/// Internal — not exported in the public API.
abstract class MethodNames {
  static const configure = 'configure';
  static const reset = 'reset';
  static const getSdkVersion = 'get_sdk_version';
  static const logIn = 'log_in';
  static const logInWithIdentityToken = 'log_in_with_identity_token';
  static const setIdentityTokenProviderEnabled =
      'set_identity_token_provider_enabled';
  static const completeIdentityTokenRequest = 'complete_identity_token_request';
  static const logOut = 'log_out';
  static const purchasePackage = 'purchase_package';
  static const restorePurchases = 'restore_purchases';
  static const redeemWebPurchase = 'redeem_web_purchase';
  static const syncPurchases = 'sync_purchases';
  static const quietSyncPurchases = 'quiet_sync_purchases';
  static const drainReceiptQueueAndRefreshCustomer =
      'drain_receipt_queue_and_refresh_customer';
  static const getCustomerInfo = 'get_customer_info';
  static const getOfferings = 'get_offerings';
  static const checkIntroOfferEligibility = 'check_intro_offer_eligibility';
  static const activeEntitlementsOffline = 'active_entitlement_keys_offline';
  static const getRemoteConfigs = 'get_remote_configs';
  static const setLogLevel = 'set_log_level';
  static const enableAppleSearchAdsTracking =
      'enable_apple_search_ads_tracking';
  static const presentOfferCode = 'present_offer_code_redeem_sheet';
  static const getAsaDiagnostics = 'get_asa_diagnostics';
  static const getPendingAsaPurchaseEventCount =
      'get_pending_asa_purchase_event_count';
  static const getAsaFirstInstallOnDevice = 'get_asa_first_install_on_device';
  static const getAsaFirstInstallOnAccount = 'get_asa_first_install_on_account';
  static const getAppUserId = 'get_app_user_id';
  static const getIsAnonymous = 'get_is_anonymous';
  static const getCachedOfferings = 'get_cached_offerings';
  static const getCachedRemoteConfigs = 'get_cached_remote_configs';
  static const getCachedCustomerInfo = 'get_cached_customer_info';
  static const getRemoteConfig = 'get_remote_config';
  static const purchaseFromIntent = 'purchase_from_intent';
  static const setFallbackOfferings = 'set_fallback_offerings';
  static const canMakePurchases = 'can_make_purchases';
  static const getStorefront = 'get_storefront';
  static const getStoreCapabilities = 'get_store_capabilities';
  static const setAttributes = 'set_attributes';
  static const setAttribute = 'set_attribute';
  static const unsetAttribute = 'unset_attribute';
  static const setEmail = 'set_email';
  static const setDisplayName = 'set_display_name';
  static const setPhoneNumber = 'set_phone_number';
  static const setIntegrationConsent = 'set_integration_consent';
  static const setIntegrationIdentifier = 'set_integration_identifier';
  static const setIntegrationIdentifiers = 'set_integration_identifiers';
  static const clearIntegrationIdentifier = 'clear_integration_identifier';
  static const collectDeviceIdentifiers = 'collect_device_identifiers';
  static const getUiBridgeInfo = 'get_ui_bridge_info';
  static const checkUiCapabilities = 'check_ui_capabilities';
  static const configureUi = 'configure_ui';
  static const preloadPlacement = 'preload_placement';
  static const presentPlacement = 'present_placement';
  static const presentPreview = 'present_preview';
  static const dismissScreen = 'dismiss_screen';
  static const registerScreenAction = 'register_screen_action';
  static const unregisterScreenAction = 'unregister_screen_action';
  static const completeScreenAction = 'complete_screen_action';
  static const setPermissionHandlerEnabled = 'set_permission_handler_enabled';
  static const completePermissionRequest = 'complete_permission_request';
  static const setUrlOpenerEnabled = 'set_url_opener_enabled';
  static const completeUrlOpen = 'complete_url_open';
  static const recoverPresentation = 'recover_presentation';
}
