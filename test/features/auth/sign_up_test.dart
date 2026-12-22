import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/auth/domain/auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/auth/ui/sign_in_screen.dart';
import 'package:app_cuisine/features/auth/ui/sign_up_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// « Créer un compte » opens its own steps, then the questions: never a dead end.
void main() {
  late FakeAuth auth;
  late FakeAnalytics analytics;

  Future<void> start(WidgetTester tester, {bool byEmail = true}) async {
    auth = FakeAuth(profile: const Profile(needsWelcome: true));
    analytics = FakeAnalytics();
    await tester.pumpWidget(testApp(auth: auth, analytics: analytics));
    await tester.pumpAndSettle();
    await tapText(tester, 'Créer un compte');
    expect(find.byType(SignUpScreen), findsOneWidget);
    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(find.text('Continuer avec Apple'), findsOneWidget);
    if (byEmail) await tapText(tester, 'Continuer avec un courriel');
  }

  Future<void> type(WidgetTester tester, String text, String button) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pumpAndSettle();
    await tapText(tester, button);
  }

  testWidgets('prénom, courriel, mot de passe, puis les questions avec le prénom gardé', (tester) async {
    await start(tester);
    await type(tester, 'Awa', 'Continuer');
    await type(tester, ' awa@exemple.ca ', 'Continuer');
    expect(auth.calls, isEmpty);
    await type(tester, 'motdepasse', 'Créer mon compte');
    expect(auth.calls, ['signUp awa@exemple.ca']);
    expect(find.text('Ton compte est prêt, Awa'), findsOneWidget);
    await tapText(tester, 'Personnaliser mes plats');
    expect(find.text('On fait connaissance'), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'le prénom n’est pas redemandé');
    await tapText(tester, 'Plus tard');
    expect(auth.currentProfile.nom, 'Awa');
    expect(
      analytics.events,
      containsAll(['inscription_commence', 'inscription_etape', 'inscription_reussie', 'bienvenue_commence']),
    );
  });

  testWidgets('une réponse incomplète est expliquée sur place, puis l’erreur s’efface', (tester) async {
    await start(tester);
    await tapText(tester, 'Continuer sans prénom');
    await type(tester, 'awa@', 'Continuer');
    expect(find.textContaining('Vérifie ton courriel'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'awa@exemple.ca');
    await tester.pumpAndSettle();
    expect(find.textContaining('Vérifie ton courriel'), findsNothing);
    await tapText(tester, 'Continuer');
    await type(tester, 'court', 'Créer mon compte');
    expect(find.text('Il faut 8 caractères ou plus.'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('courriel déjà pris : retour à cette étape, et la connexion à portée', (tester) async {
    await start(tester);
    await tapText(tester, 'Continuer sans prénom');
    await type(tester, 'awa@exemple.ca', 'Continuer');
    auth.nextError = const Failure('Un compte existe déjà avec ce courriel. Connecte-toi.', reason: 'existe');
    await type(tester, 'motdepasse', 'Créer mon compte');
    expect(find.textContaining('Un compte existe déjà'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'awa@exemple.ca'), findsOneWidget);
    await tapText(tester, 'Me connecter');
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('Google ou Apple en un geste : annuler ne dit rien ; réussir mène aux questions', (tester) async {
    for (final button in ['Continuer avec Google', 'Continuer avec Apple']) {
      await start(tester, byEmail: false);
      auth.nextError = const SignInCancelled();
      await tapText(tester, button);
      expect(find.text('Crée ton compte'), findsOneWidget);
      auth.nextError = const Failure('La connexion a échoué. Réessaie.');
      await tapText(tester, button);
      expect(find.text('La connexion a échoué. Réessaie.'), findsOneWidget);
      await tapText(tester, button);
      expect(find.text('Ton compte est prêt'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('le retour du téléphone revient d’une étape, puis à la connexion', (tester) async {
    await start(tester);
    await type(tester, 'Awa', 'Continuer');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Awa'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Crée ton compte'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
  });
}
