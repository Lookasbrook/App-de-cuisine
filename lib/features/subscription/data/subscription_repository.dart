import '../../../core/failure.dart';
import '../domain/subscription.dart';

/// Thrown when the person closes the store's payment window: not an error.
class PurchaseCancelled implements Exception {
  const PurchaseCancelled();
}

/// The store side of Ribo+. The server keeps its own copy, written by RevenueCat's webhook.
abstract interface class SubscriptionRepository {
  /// True when the offers are examples: nothing can be bought.
  bool get isPreview;

  /// Ties purchases to this account, and says what it already has.
  Future<SubscriptionState> logIn(String uid);
  Future<void> logOut();

  /// Every change after [logIn]: a purchase, a renewal, the end.
  Stream<SubscriptionState> get customerInfoStream;
  Future<List<SubscriptionOffering>> getOfferings();
  Future<SubscriptionState> purchase(SubscriptionOffering offering);
  Future<SubscriptionState> restorePurchases();
}

/// Stands in while the RevenueCat keys are missing, on the web and in tests: example offers, and a clear message
/// instead of a payment.
class DemoSubscriptionRepository implements SubscriptionRepository {
  const DemoSubscriptionRepository();

  static const unavailable = Failure(
    'Les achats ne sont pas encore ouverts dans cette version de l’app. Rien ne t’a été facturé.',
    en: 'Purchases aren’t open yet in this version of the app. You haven’t been charged.',
    reason: 'achat_non_configure',
  );

  @override
  bool get isPreview => true;

  @override
  Future<SubscriptionState> logIn(String uid) async => SubscriptionState.free;

  @override
  Future<void> logOut() async {}

  @override
  Stream<SubscriptionState> get customerInfoStream => const Stream.empty();

  @override
  Future<List<SubscriptionOffering>> getOfferings() async => const [
    SubscriptionOffering(
      plan: SubscriptionPlan.annual,
      productId: 'ribo_plus_annual',
      price: 39.99,
      priceText: '39,99\u00A0\$',
      priceTextEn: '\$39.99',
      trialDays: 7,
    ),
    SubscriptionOffering(
      plan: SubscriptionPlan.monthly,
      productId: 'ribo_plus_monthly',
      price: 4.99,
      priceText: '4,99\u00A0\$',
      priceTextEn: '\$4.99',
      trialDays: 7,
    ),
  ];

  @override
  Future<SubscriptionState> purchase(SubscriptionOffering offering) async => throw unavailable;

  @override
  Future<SubscriptionState> restorePurchases() async => throw unavailable;
}
