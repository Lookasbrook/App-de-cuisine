import 'dart:async';

import 'package:app_cuisine/app/router.dart';
import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/auth/data/firebase_auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/auth_repository.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/auth/ui/sign_in_screen.dart';
import 'package:app_cuisine/features/home/ui/home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  Future<void> fill(WidgetTester tester, String email, String password) async {
    await tester.enterText(find.widgetWithText(TextFormField, 'Courriel'), email);
    await tester.enterText(find.widgetWithText(TextFormField, 'Mot de passe'), password);
  }

  testWidgets('se connecter mène à l’accueil', (tester) async {
    final (auth, analytics) = (FakeAuth(), FakeAnalytics());
    await tester.pumpWidget(testApp(auth: auth, analytics: analytics));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    await fill(tester, ' a@b.ca ', 'secret');
    await tester.tap(find.text('Me connecter'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['signIn a@b.ca']);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect(analytics.events, contains('connexion_reussie'));
  });

  testWidgets('formulaire invalide et mot de passe trop court : rien n’est envoyé', (tester) async {
    final auth = FakeAuth();
    await tester.pumpWidget(testApp(auth: auth));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Me connecter'));
    await tester.pump();
    expect(find.text('Écris ton courriel.'), findsOneWidget);
    // The error goes away once the address is fixed, without tapping again.
    await tester.enterText(find.widgetWithText(TextFormField, 'Courriel'), 'a@b.ca');
    await tester.pump();
    expect(find.text('Écris ton courriel.'), findsNothing);
    await tester.tap(find.text('Créer un compte'));
    await tester.pump();
    await fill(tester, 'a@b.ca', 'court');
    await tester.tap(find.text('Créer mon compte'));
    await tester.pump();
    expect(find.text('8 caractères ou plus.'), findsOneWidget);
    expect(auth.calls, isEmpty);
  });

  testWidgets('une erreur est affichée ; une annulation ne l’est pas', (tester) async {
    final auth = FakeAuth()..nextError = const Failure('Courriel ou mot de passe incorrect.');
    await tester.pumpWidget(testApp(auth: auth));
    await tester.pumpAndSettle();
    await fill(tester, 'a@b.ca', 'secret');
    await tester.tap(find.text('Me connecter'));
    await tester.pumpAndSettle();
    expect(find.text('Courriel ou mot de passe incorrect.'), findsOneWidget);

    auth.nextError = const SignInCancelled();
    await tester.ensureVisible(find.text('Continuer avec Google'));
    await tester.tap(find.text('Continuer avec Google'));
    await tester.pumpAndSettle();
    expect(find.text('Courriel ou mot de passe incorrect.'), findsNothing);
    expect(find.textContaining('pas marché'), findsNothing);
  });

  testWidgets('/ressource : attente des rôles, puis retour à l’accueil sans rôle', (tester) async {
    final auth = FakeAuth(uid: 'u1')..profileGate = Completer();
    await tester.pumpWidget(testApp(auth: auth));
    await tester.pump();
    final router = ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider);
    router.go('/ressource');
    await tester.pump();
    await tester.pump();
    expect(find.text('Mes recettes'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    auth.profileGate!.complete();
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  testWidgets('retirer le rôle ferme /ressource tout de suite', (tester) async {
    final auth = FakeAuth(
      uid: 'u1',
      profile: const Profile(roles: Roles(ressource: ['senegal'])),
    );
    await tester.pumpWidget(testApp(auth: auth));
    await tester.pumpAndSettle();
    ProviderScope.containerOf(tester.element(find.byType(MaterialApp))).read(routerProvider).go('/ressource');
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsNothing);
    auth.setProfile(const Profile());
    await tester.pumpAndSettle();
    expect(find.byType(HomeScreen), findsOneWidget);
  });

  test('ne révèle pas si un compte existe', () {
    expect((authError('user-not-found') as Failure).message, (authError('wrong-password') as Failure).message);
    expect(authError('popup-closed-by-user'), isA<SignInCancelled>());
  });
}
