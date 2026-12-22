import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// The presentation plays once, before any account, and can always be skipped or watched again.
void main() {
  testWidgets('trois pages, puis la connexion', (tester) async {
    final analytics = FakeAnalytics();
    await tester.pumpWidget(testApp(auth: FakeAuth(), analytics: analytics, introSeen: false));
    await tester.pumpAndSettle();
    expect(find.text('Cuisine avec ce que tu as'), findsOneWidget);
    await tapText(tester, 'Suivant');
    expect(find.text('Mange comme là-bas'), findsOneWidget);
    await tapText(tester, 'Suivant');
    expect(find.text('Ribo reste à côté de toi'), findsOneWidget);
    await tapText(tester, 'Commencer');
    expect(find.text('Continuer avec Google'), findsOneWidget);
    expect(analytics.events, containsAll(['presentation_commence', 'presentation_etape', 'presentation_finie']));
  });

  testWidgets('« Passer » mène à la connexion', (tester) async {
    await tester.pumpWidget(testApp(auth: FakeAuth(), introSeen: false));
    await tester.pumpAndSettle();
    await tapText(tester, 'Passer');
    expect(find.text('Continuer avec Google'), findsOneWidget);
  });

  testWidgets('à revoir depuis le profil, puis retour au profil', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/profil');
    await tester.scrollUntilVisible(
      find.text('Revoir la présentation'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tapText(tester, 'Revoir la présentation');
    await tapText(tester, 'Passer');
    expect(find.text('Profil'), findsWidgets);
  });

  testWidgets('sur un téléphone : langue, présentation et connexion se touchent sans défiler', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(auth: FakeAuth(), lang: null, introSeen: false));
    await tester.pumpAndSettle();
    expect(find.text('English').hitTestable(), findsOneWidget);
    await tapText(tester, 'Français');
    await tapText(tester, 'Passer');
    expect(find.text('Me connecter').hitTestable(), findsOneWidget);
    expect(find.text('Créer un compte').hitTestable(), findsOneWidget);
  });

  testWidgets('petit écran, texte très grand, sans animations : rien ne déborde', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher
      ..textScaleFactorTestValue = 2
      ..accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(testApp(auth: FakeAuth(), introSeen: false));
    await tester.pumpAndSettle();
    await tapText(tester, 'Suivant');
    await tapText(tester, 'Suivant');
    await tapText(tester, 'Commencer');
    expect(find.byType(TextFormField), findsNWidgets(2));
  });

  testWidgets('petit écran, texte très grand : les questions tiennent aussi', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 568)
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1', profile: const Profile(needsWelcome: true)),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/');
    for (final action in [
      'Continuer sans prénom',
      'Surprends-moi',
      'Aucune allergie',
      'Je mange de tout ça',
      'Continuer',
      'Continuer',
      'Je verrai plus tard',
    ]) {
      expect(find.text(action), findsWidgets, reason: action);
      await tapText(tester, action);
    }
    await tester.scrollUntilVisible(find.text('Non merci'), 150, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Non merci');
    expect(find.text('À table !'), findsOneWidget);
  });
}
