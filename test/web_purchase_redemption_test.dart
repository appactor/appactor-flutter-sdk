import 'package:appactor/appactor.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('appactor_flutter');

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('customer info parses camelCase managementUrl and duplicateSubscriptionStores', () {
    final camel = AppActorCustomerInfo.fromJson({
      'managementUrl': 'https://billing.stripe.com/camel',
      'duplicateSubscriptionStores': ['app_store', 'stripe'],
      'entitlements': {
        'pro': {'identifier': 'pro', 'is_active': true, 'store': 'stripe'},
      },
    });
    expect(camel.managementUrl, 'https://billing.stripe.com/camel');
    expect(camel.duplicateSubscriptionStores, ['app_store', 'stripe']);
    expect(camel.entitlements['pro']?.store, AppActorStore.stripe);

    final snake = AppActorCustomerInfo.fromJson({
      'management_url': 'https://billing.stripe.com/snake',
      'duplicate_subscription_stores': ['play_store', 'stripe'],
    });
    expect(snake.managementUrl, 'https://billing.stripe.com/snake');
    expect(snake.duplicateSubscriptionStores, ['play_store', 'stripe']);
    expect(camel == snake, isFalse);
  });

  test('parseAsWebPurchaseRedemption prefers fragment and rejects invalid tokens', () {
    final frag = 'A' * 43;
    final query = 'B' * 43;
    final parsed = AppActor.instance.parseAsWebPurchaseRedemption(
      Uri.parse('https://shop.example/open?token=$query#a=1&token=$frag'),
    );
    expect(parsed?.token, frag);
    expect(
      AppActor.instance.parseAsWebPurchaseRedemption(
        Uri.parse('myapp://redeem#token=$frag'),
      )?.token,
      frag,
    );
    expect(
      AppActor.instance.parseAsWebPurchaseRedemption(
        Uri.parse('https://shop.example/open?redemption_token=$query'),
      )?.token,
      query,
    );
    expect(
      AppActor.instance.parseAsWebPurchaseRedemption(
        Uri.parse('https://shop.example/open#token='),
      ),
      isNull,
    );
    expect(AppActorWebPurchaseRedemption.fromToken('bad token!'), isNull);
  });

  test('redeemWebPurchase bridges redeem_web_purchase and decodes typed outcomes', () async {
    final token = 'c' * 43;
    final redemption = AppActorWebPurchaseRedemption.fromToken(token)!;
    String? sentMethod;
    String? sentPayload;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      final args = Map<String, dynamic>.from(call.arguments as Map);
      sentMethod = args['method'] as String?;
      sentPayload = args['json'] as String?;
      return '{"success":{"result":"success","customer_info":{"management_url":"https://billing.stripe.com/p","duplicate_subscription_stores":["app_store","stripe"],"entitlements":{},"subscriptions":{},"non_subscriptions":{}}}}';
    });

    final ok = await AppActor.instance.redeemWebPurchase(redemption);
    expect(sentMethod, 'redeem_web_purchase');
    expect(sentPayload, contains(token));
    expect(ok.isSuccess, isTrue);
    expect(ok.customerInfo?.managementUrl, 'https://billing.stripe.com/p');
    expect(ok.customerInfo?.duplicateSubscriptionStores, ['app_store', 'stripe']);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
      return '{"success":{"result":"already_owned"}}';
    });
    expect((await AppActor.instance.redeemWebPurchase(redemption)).isAlreadyOwned, isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
      return '{"success":{"result":"invalid_token"}}';
    });
    expect((await AppActor.instance.redeemWebPurchase(redemption)).isInvalidToken, isTrue);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (_) async {
      return '{"success":{"result":"expired"}}';
    });
    final expired = await AppActor.instance.redeemWebPurchase(redemption);
    expect(expired.status, AppActorWebPurchaseRedemptionStatus.expired);
    expect(expired.isExpired, isTrue);
    expect(expired.isInvalidToken, isFalse);
    expect(expired.isAlreadyOwned, isFalse);
  });
}
