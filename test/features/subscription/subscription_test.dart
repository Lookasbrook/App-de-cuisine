import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/subscription/data/revenuecat_subscription_repository.dart';
import 'package:app_cuisine/features/subscription/data/subscription_repository.dart';
import 'package:app_cuisine/features/subscription/domain/subscription.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

void main() {
  test('l’économie annoncée est vraie, arrondie vers le bas, et absente s’il n’y en a pas', () async {
    final offers = await const DemoSubscriptionRepository().getOfferings();
    expect(annualSaving(offers), 33);
    expect(annualSaving([offers.first]), isNull);
    const same = [
      SubscriptionOffering(plan: SubscriptionPlan.monthly, productId: 'm', price: 5, priceText: '5'),
      SubscriptionOffering(plan: SubscriptionPlan.annual, productId: 'a', price: 60, priceText: '60'),
    ];
    expect(annualSaving(same), isNull);
  });

  test('`abonnement` du serveur : lu tel quel, et gratuit dès qu’il est illisible', () {
    final end = DateTime(2027);
    final trial = SubscriptionState.fromMap({
      'actif': true,
      'statut': 'essai',
      'produit': 'ribo_plus_annual',
      'expireLe': Timestamp.fromDate(end),
    });
    expect(trial.status, SubscriptionStatus.trial);
    expect(trial.isPremiumAt(DateTime(2026, 12, 31)), isTrue);
    expect(trial.isPremiumAt(DateTime(2027, 1, 2)), isFalse);
    for (final bad in [
      null,
      'oui',
      {'actif': 'true'},
      {'actif': false},
      {'actif': true, 'expireLe': 'jamais'},
    ]) {
      expect(SubscriptionState.fromMap(bad).status, SubscriptionStatus.free, reason: '$bad');
    }
  });

  test('durée d’essai écrite par les magasins', () {
    expect(daysInPeriod('P7D'), 7);
    expect(daysInPeriod('P1W'), 7);
    expect(daysInPeriod('P1M'), 30);
    expect(daysInPeriod('sept jours'), 0);
  });

  test('erreurs du magasin : fermer la fenêtre est à part, le reste a un message', () {
    expect(purchaseError(PurchasesErrorCode.purchaseCancelledError), isA<PurchaseCancelled>());
    expect(purchaseError(PurchasesErrorCode.networkError), isA<Failure>().having((f) => f.reason, 'reason', 'reseau'));
    expect(purchaseError(PurchasesErrorCode.unknownError), isA<Failure>().having((f) => f.en, 'en', isNotNull));
  });
}
