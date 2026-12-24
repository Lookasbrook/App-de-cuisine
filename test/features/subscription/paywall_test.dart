import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/core/lang.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/capture/data/photo_repository.dart';
import 'package:app_cuisine/features/subscription/data/subscription_repository.dart';
import 'package:app_cuisine/features/subscription/domain/subscription.dart';
import 'package:app_cuisine/features/subscription/subscription_providers.dart';
import 'package:app_cuisine/features/subscription/ui/paywall_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const limit = Failure('Tu as atteint la limite d’aujourd’hui.', reason: 'quota_atteint');
const premium = SubscriptionState(status: SubscriptionStatus.premium);
const admin = Profile(nom: 'Guy', roles: Roles(admin: true));
const cook = Profile(
  nom: 'Awa',
  roles: Roles(ressource: ['senegal']),
);

bool isPremium(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(isPremiumProvider);

void main() {
  group('affichage', () {
    testWidgets('en français : formules, essai, restauration et mentions légales', (tester) async {
      final analytics = FakeAnalytics();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
          analytics: analytics,
        ),
      );
      await open(tester, '/abonnement');
      expect(find.text('IA Ribo illimitée'), findsOneWidget);
      expect(find.text('Scan photo illimité'), findsOneWidget);
      expect(find.textContaining('restent toujours gratuites'), findsOneWidget);
      expect(find.text('Annuel'), findsOneWidget);
      expect(find.text('Recommandé'), findsOneWidget);
      expect(find.text('-33\u00A0%'), findsOneWidget);
      expect(find.text('Mensuel'), findsOneWidget);
      expect(find.text('Essai gratuit de 7 jours, puis 39,99\u00A0\$ par an.'), findsOneWidget);
      expect(find.text('Commencer mes 7 jours gratuits'), findsOneWidget);
      expect(find.text('Restaurer mes achats'), findsOneWidget);
      expect(find.textContaining('se renouvelle automatiquement'), findsOneWidget);
      expect(find.text('Conditions d’utilisation'), findsOneWidget);
      expect(find.text('Politique de confidentialité'), findsOneWidget);
      expect(find.textContaining('ces prix sont des exemples'), findsNothing);
      expect(analytics.events, contains('abonnement_vu'));
    });

    testWidgets('en anglais', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
          lang: Lang.en,
        ),
      );
      await open(tester, '/abonnement');
      expect(find.text('Unlimited Ribo AI'), findsOneWidget);
      expect(find.text('Annual'), findsOneWidget);
      expect(find.text('-33%'), findsOneWidget);
      expect(find.text('Monthly'), findsOneWidget);
      expect(find.text('Free for 7 days, then \$39.99 per year.'), findsOneWidget);
      expect(find.text('Start my 7-day free trial'), findsOneWidget);
      expect(find.text('Restore purchases'), findsOneWidget);
      expect(find.textContaining('renews automatically'), findsOneWidget);
      expect(find.text('Terms of use'), findsOneWidget);
    });

    for (final (scale, lang) in [(1.3, Lang.fr), (2.0, Lang.fr), (2.0, Lang.en)]) {
      testWidgets('texte à ${(scale * 100).round()} % (${lang.code}) sur un petit téléphone : rien ne déborde', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        tester.view
          ..physicalSize = const Size(360, 740)
          ..devicePixelRatio = 1;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          testApp(
            auth: FakeAuth(uid: 'u1'),
            lang: lang,
          ),
        );
        await open(tester, '/abonnement');
        expect(tester.takeException(), isNull);
        final cta = find.text(lang.t('Commencer mes 7 jours gratuits', 'Start my 7-day free trial'));
        expect(cta.hitTestable(), findsOneWidget);
        await tester.drag(find.byType(SingleChildScrollView).first, const Offset(0, -4000));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('prix introuvables : message, « Réessayer », et rien à acheter en attendant', (tester) async {
      final store = FakeSubscription()..nextError = const Failure('Le magasin ne répond pas.', reason: 'magasin');
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/abonnement');
      expect(find.text('Le magasin ne répond pas.'), findsOneWidget);
      expect(find.text('Commencer mes 7 jours gratuits'), findsNothing);
      await tapText(tester, 'Réessayer');
      expect(find.text('Commencer mes 7 jours gratuits'), findsOneWidget);
    });
  });

  group('achat', () {
    testWidgets('choisir le mensuel change le prix annoncé et la formule achetée', (tester) async {
      final store = FakeSubscription();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/abonnement');
      await tapText(tester, 'Mensuel');
      expect(find.text('Essai gratuit de 7 jours, puis 4,99\u00A0\$ par mois.'), findsOneWidget);
      await tapText(tester, 'Commencer mes 7 jours gratuits');
      expect(store.bought, [SubscriptionPlan.monthly]);
    });

    testWidgets('réussi : l’annuel par défaut, et Ribo+ s’ouvre tout de suite', (tester) async {
      final store = FakeSubscription();
      final analytics = FakeAnalytics();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
          analytics: analytics,
        ),
      );
      await open(tester, '/abonnement');
      expect(isPremium(tester), isFalse);
      await tapText(tester, 'Commencer mes 7 jours gratuits');
      expect(store.bought, [SubscriptionPlan.annual]);
      expect(isPremium(tester), isTrue);
      expect(find.text('Ribo+ est actif'), findsOneWidget);
      expect(find.text('Gérer mon abonnement'), findsOneWidget);
      expect(find.text('Commencer mes 7 jours gratuits'), findsNothing);
      expect(analytics.events, containsAllInOrder(['achat_lance', 'achat_reussi']));
    });

    testWidgets('refusé : un message clair, et on peut recommencer', (tester) async {
      final store = FakeSubscription();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/abonnement');
      store.nextError = const Failure('Les achats sont bloqués sur ce téléphone.', reason: 'achat_bloque');
      await tapText(tester, 'Commencer mes 7 jours gratuits');
      expect(find.text('Les achats sont bloqués sur ce téléphone.'), findsOneWidget);
      expect(isPremium(tester), isFalse);
      expect(find.text('Commencer mes 7 jours gratuits'), findsOneWidget);
    });

    testWidgets('fermer la fenêtre de paiement n’est pas une erreur', (tester) async {
      final store = FakeSubscription();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/abonnement');
      store.nextError = const PurchaseCancelled();
      await tapText(tester, 'Commencer mes 7 jours gratuits');
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Commencer mes 7 jours gratuits'), findsOneWidget);
    });

    testWidgets('sans clé RevenueCat : prix d’exemple annoncés comme tels, et rien n’est facturé', (tester) async {
      await tester.pumpWidget(testApp(auth: FakeAuth(uid: 'u1')));
      await open(tester, '/abonnement');
      expect(find.textContaining('ces prix sont des exemples'), findsOneWidget);
      await tapText(tester, 'Commencer mes 7 jours gratuits');
      expect(find.text(DemoSubscriptionRepository.unavailable.message), findsOneWidget);
      expect(isPremium(tester), isFalse);
    });

    testWidgets('restaurer : l’abonnement retrouvé s’ouvre', (tester) async {
      final store = FakeSubscription()..restored = premium;
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/abonnement');
      await tapText(tester, 'Restaurer mes achats');
      expect(find.text('C’est fait\u00A0: Ribo+ est actif.'), findsOneWidget);
      expect(isPremium(tester), isTrue);
    });

    testWidgets('restaurer : rien à retrouver, l’app le dit', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
        ),
      );
      await open(tester, '/abonnement');
      await tapText(tester, 'Restaurer mes achats');
      expect(find.text('Aucun abonnement à restaurer sur ce compte.'), findsOneWidget);
      expect(isPremium(tester), isFalse);
    });
  });

  group('qui a Ribo+', () {
    testWidgets('l’admin et la cuisinière, toujours, même si le magasin ne sait rien', (tester) async {
      for (final profile in [admin, cook]) {
        await tester.pumpWidget(
          testApp(
            auth: FakeAuth(uid: 'u1', profile: profile),
            subscription: FakeSubscription(),
          ),
        );
        await tester.pumpAndSettle();
        expect(isPremium(tester), isTrue, reason: profile.nom);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('la copie du serveur suffit, tant qu’elle n’est pas expirée', (tester) async {
      for (final (days, expected) in [(3, true), (-3, false)]) {
        final subscription = SubscriptionState(
          status: SubscriptionStatus.premium,
          expiresAt: DateTime.now().add(Duration(days: days)),
        );
        await tester.pumpWidget(
          testApp(
            auth: FakeAuth(
              uid: 'u1',
              profile: Profile(subscription: subscription),
            ),
            subscription: FakeSubscription(),
          ),
        );
        await tester.pumpAndSettle();
        expect(isPremium(tester), expected, reason: '$days jours');
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('profil', () {
    testWidgets('gratuit : le statut, puis l’écran d’abonnement', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
        ),
      );
      await open(tester, '/profil');
      expect(find.text('Gratuit'), findsOneWidget);
      expect(find.text('Restaurer mes achats'), findsOneWidget);
      await tapText(tester, 'Passer à Ribo+');
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('abonné : « Gérer mon abonnement » ouvre la page du magasin', (tester) async {
      final links = <Uri>[];
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(state: premium),
          overrides: [
            openLinkProvider.overrideWithValue((link) async {
              links.add(link);
              return true;
            }),
          ],
        ),
      );
      await open(tester, '/profil');
      expect(find.text('Ribo+ actif'), findsOneWidget);
      expect(find.text('Passer à Ribo+'), findsNothing);
      await tapText(tester, 'Gérer mon abonnement');
      expect(links.single.toString(), 'https://play.google.com/store/account/subscriptions');
    });

    testWidgets('admin : compris avec le rôle, rien à acheter', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1', profile: admin),
          subscription: FakeSubscription(),
        ),
      );
      await open(tester, '/profil');
      expect(find.text('Ribo+ actif'), findsOneWidget);
      expect(find.text('Passer à Ribo+'), findsNothing);
      expect(find.text('Gérer mon abonnement'), findsNothing);
    });

    testWidgets('se déconnecter détache aussi le magasin de ce compte', (tester) async {
      final store = FakeSubscription();
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: store,
        ),
      );
      await open(tester, '/profil');
      await tester.scrollUntilVisible(find.text('Me déconnecter'), 300, scrollable: find.byType(Scrollable).first);
      await tapText(tester, 'Me déconnecter');
      await tester.tap(find.descendant(of: find.byType(AlertDialog), matching: find.text('Me déconnecter')));
      await tester.pumpAndSettle();
      expect(store.calls, contains('logOut'));
    });
  });

  group('limite gratuite du jour', () {
    testWidgets('recherche : « Passer à Ribo+ » remplace « Réessayer »', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
          ribo: FakeRibo()..nextError = limit,
        ),
      );
      await open(tester, '/ribo');
      await tapText(tester, 'Un plat rapide');
      expect(find.text(limit.message), findsOneWidget);
      expect(find.text('Réessayer'), findsNothing);
      await tapText(tester, 'Passer à Ribo+');
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('recherche : une autre panne garde « Réessayer », sans rien vendre', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
          ribo: FakeRibo()..nextError = const Failure('Pas de connexion.', reason: 'reseau'),
        ),
      );
      await open(tester, '/ribo');
      await tapText(tester, 'Un plat rapide');
      expect(find.text('Réessayer'), findsOneWidget);
      expect(find.text('Passer à Ribo+'), findsNothing);
    });

    testWidgets('photo : « Passer à Ribo+ », et la liste reste possible', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1'),
          subscription: FakeSubscription(),
          overrides: [photoRepositoryProvider.overrideWithValue(FakePhotos()..analyseError = limit)],
        ),
      );
      await open(tester, '/photo');
      expect(find.text(limit.message), findsOneWidget);
      expect(find.text('Utiliser la liste'), findsOneWidget);
      await tapText(tester, 'Passer à Ribo+');
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('photo : l’admin ne voit jamais l’offre', (tester) async {
      await tester.pumpWidget(
        testApp(
          auth: FakeAuth(uid: 'u1', profile: admin),
          subscription: FakeSubscription(),
          overrides: [photoRepositoryProvider.overrideWithValue(FakePhotos()..analyseError = limit)],
        ),
      );
      await open(tester, '/photo');
      expect(find.text(limit.message), findsOneWidget);
      expect(find.text('Passer à Ribo+'), findsNothing);
    });
  });
}
