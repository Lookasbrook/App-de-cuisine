import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../../../core/failure.dart';
import '../domain/subscription.dart';
import 'subscription_repository.dart';

/// StoreKit 2 and Google Play Billing, through RevenueCat. Only built when this platform has its key.
class RevenueCatSubscriptionRepository implements SubscriptionRepository {
  RevenueCatSubscriptionRepository(this._apiKey);

  final String _apiKey;
  final _changes = StreamController<SubscriptionState>.broadcast();
  final _packages = <String, Package>{};
  String? _uid;
  bool _configured = false;

  /// One change of account at a time.
  Future<void> _last = Future.value();

  @override
  bool get isPreview => false;

  @override
  Stream<SubscriptionState> get customerInfoStream => _changes.stream;

  Future<void> _queue(Future<void> Function() step) {
    final next = _last.then((_) => step());
    // A step that failed must not block the following ones; its caller still gets the error.
    _last = next.catchError((Object _) {});
    return next;
  }

  /// Checked before every payment too: a purchase must never go to the account that was open before.
  Future<void> _identify() => _queue(() async {
    final uid = _uid;
    if (uid == null) throw const Failure('Connecte-toi pour continuer.', en: 'Sign in to continue.', reason: 'compte');
    if (!_configured) {
      // The account from the start: no anonymous customer is ever created for a purchase.
      await Purchases.configure(PurchasesConfiguration(_apiKey)..appUserID = uid);
      _configured = true;
      Purchases.addCustomerInfoUpdateListener((info) {
        if (_uid != null) _changes.add(subscriptionOf(info));
      });
    } else if (await Purchases.appUserID != uid) {
      await Purchases.logIn(uid);
    }
  });

  @override
  Future<SubscriptionState> logIn(String uid) async {
    _uid = uid;
    await _identify();
    return subscriptionOf(await Purchases.getCustomerInfo());
  }

  @override
  Future<void> logOut() async {
    _uid = null;
    try {
      await _queue(() async {
        if (_configured && !await Purchases.isAnonymous) await Purchases.logOut();
      });
    } catch (error) {
      // The next account is identified before anything is bought.
      debugPrint('[abonnement] $error');
    }
  }

  @override
  Future<List<SubscriptionOffering>> getOfferings() => _guard(() async {
    await _identify();
    final offerings = await Purchases.getOfferings();
    final offering = offerings.current ?? offerings.getOffering('default');
    final packages = {SubscriptionPlan.annual: ?offering?.annual, SubscriptionPlan.monthly: ?offering?.monthly};
    if (packages.isEmpty) {
      throw const Failure(
        'Les abonnements ne sont pas disponibles pour le moment. Réessaie plus tard.',
        en: 'Subscriptions aren’t available right now. Try again later.',
        reason: 'offres_absentes',
      );
    }
    final withTrial = await _trialAllowed([for (final p in packages.values) p.storeProduct.identifier]);
    _packages
      ..clear()
      ..addAll({for (final p in packages.values) p.storeProduct.identifier: p});
    return [
      for (final MapEntry(key: plan, value: package) in packages.entries)
        _offering(plan, package.storeProduct, trialAllowed: withTrial(package.storeProduct.identifier)),
    ];
  });

  SubscriptionOffering _offering(SubscriptionPlan plan, StoreProduct product, {required bool trialAllowed}) {
    final intro = product.introductoryPrice;
    return SubscriptionOffering(
      plan: plan,
      productId: product.identifier,
      price: product.price,
      priceText: product.priceString,
      // A reduced first price is not a free trial.
      trialDays: trialAllowed && intro != null && intro.price == 0 ? daysInPeriod(intro.period) : 0,
    );
  }

  /// Apple lists the trial for everybody: ask whether this person can still have it. Google only lists it to those who can.
  Future<bool Function(String id)> _trialAllowed(List<String> ids) async {
    if (defaultTargetPlatform != TargetPlatform.iOS) return (_) => true;
    final found = await Purchases.checkTrialOrIntroductoryPriceEligibility(ids);
    // Unknown counts as no: never promise free days that Apple would charge.
    return (id) => found[id]?.status == IntroEligibilityStatus.introEligibilityStatusEligible;
  }

  @override
  Future<SubscriptionState> purchase(SubscriptionOffering offering) => _guard(() async {
    final package = _packages[offering.productId];
    if (package == null) throw StateError('Offre inconnue : ${offering.productId}');
    await _identify();
    await Purchases.purchase(PurchaseParams.package(package));
    return subscriptionOf(await Purchases.getCustomerInfo());
  });

  @override
  Future<SubscriptionState> restorePurchases() => _guard(() async {
    await _identify();
    return subscriptionOf(await Purchases.restorePurchases());
  });

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PlatformException catch (error) {
      debugPrint('[abonnement] ${error.code}: ${error.message}');
      throw purchaseError(PurchasesErrorHelper.getErrorCode(error));
    }
  }
}

@visibleForTesting
SubscriptionState subscriptionOf(CustomerInfo info) {
  final right = info.entitlements.active[riboPlusEntitlement];
  if (right == null) return SubscriptionState(managementUrl: info.managementURL);
  return SubscriptionState(
    status: right.periodType == PeriodType.trial ? SubscriptionStatus.trial : SubscriptionStatus.premium,
    productId: right.productIdentifier,
    expiresAt: DateTime.tryParse(right.expirationDate ?? ''),
    managementUrl: info.managementURL,
  );
}

/// Days in an ISO 8601 period as the stores write them: « P7D », « P1W », « P1M ». 0 when unreadable.
@visibleForTesting
int daysInPeriod(String period) {
  final match = RegExp(r'^P(?:(\d+)Y)?(?:(\d+)M)?(?:(\d+)W)?(?:(\d+)D)?$').firstMatch(period);
  if (match == null) return 0;
  int part(int group) => int.parse(match.group(group) ?? '0');
  return part(1) * 365 + part(2) * 30 + part(3) * 7 + part(4);
}

@visibleForTesting
Exception purchaseError(PurchasesErrorCode code) => switch (code) {
  PurchasesErrorCode.purchaseCancelledError => const PurchaseCancelled(),
  PurchasesErrorCode.paymentPendingError => const Failure(
    'Ton paiement attend une approbation. Ribo+ s’ouvrira tout seul dès qu’il est accepté.',
    en: 'Your payment is waiting for approval. Ribo+ will open by itself once it’s accepted.',
    reason: 'paiement_en_attente',
  ),
  PurchasesErrorCode.networkError || PurchasesErrorCode.offlineConnectionError => const Failure(
    'Pas de connexion. Vérifie ton réseau et réessaie.',
    en: 'No connection. Check your network and try again.',
    reason: 'reseau',
  ),
  PurchasesErrorCode.purchaseNotAllowedError => const Failure(
    'Les achats sont bloqués sur ce téléphone. Regarde ses réglages.',
    en: 'Purchases are blocked on this phone. Check its settings.',
    reason: 'achat_bloque',
  ),
  PurchasesErrorCode.productAlreadyPurchasedError => const Failure(
    'Tu as déjà cet abonnement. Touche «\u00A0Restaurer mes achats\u00A0».',
    en: 'You already have this subscription. Tap “Restore purchases”.',
    reason: 'deja_achete',
  ),
  PurchasesErrorCode.receiptAlreadyInUseError => const Failure(
    'Cet abonnement est lié à un autre compte de l’app. Connecte-toi avec ce compte.',
    en: 'This subscription belongs to another account in the app. Sign in with that account.',
    reason: 'autre_compte',
  ),
  _ => const Failure(
    'Le magasin d’applications ne répond pas. Réessaie dans un moment.',
    en: 'The app store isn’t responding. Try again in a moment.',
    reason: 'magasin',
  ),
};
