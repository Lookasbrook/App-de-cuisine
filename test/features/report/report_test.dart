import 'package:app_cuisine/core/failure.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  final message = find.widgetWithText(TextField, 'Dis ce qui ne va pas');

  testWidgets('signaler une étape, puis la ressource de la cuisine le reçoit et le règle', (tester) async {
    final (reports, analytics) = (FakeReports(), FakeAnalytics());
    final recipes = FakeRecipes(seedRecipes());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: recipes,
        reports: reports,
        analytics: analytics,
      ),
    );
    await open(tester, '/recette/yassa-poulet/cuisiner');
    await tapText(tester, 'Étape suivante');
    await tapText(tester, 'Signaler une erreur');
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Envoyer')).onPressed, isNull);
    await tester.enterText(message, ' Trop court ');
    await tapText(tester, 'Envoyer');
    final sent = reports.byCuisine['senegal']!.single;
    expect((sent.recetteId, sent.etape, sent.message), ('yassa-poulet', 1, 'Trop court'));
    expect(analytics.parameters['signalement_envoye'], {'recette': 'yassa-poulet'});

    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'r1',
          profile: const Profile(roles: Roles(ressource: ['senegal'])),
        ),
        recipes: recipes,
        reports: reports,
        analytics: analytics,
      ),
    );
    await open(tester, '/ressource/signalements');
    expect(find.text('Yassa au poulet, étape 2'), findsOneWidget);
    await tapText(tester, 'Marquer comme réglé');
    expect(find.text('Réglé'), findsOneWidget);
    expect(find.text('Rouvrir'), findsOneWidget);
  });

  testWidgets('un envoi raté garde le message', (tester) async {
    final reports = FakeReports()..nextError = const Failure('Pas de connexion.');
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
        reports: reports,
      ),
    );
    await open(tester, '/recette/crepes');
    await tester.scrollUntilVisible(find.text('Signaler une erreur'), 200, scrollable: find.byType(Scrollable).first);
    await tapText(tester, 'Signaler une erreur');
    await tester.enterText(message, 'Trop de lait');
    await tapText(tester, 'Envoyer');
    expect(find.text('Pas de connexion.'), findsOneWidget);
    expect(find.text('Trop de lait'), findsOneWidget);
    await tapText(tester, 'Envoyer');
    expect(reports.byCuisine['quebec'], hasLength(1));
  });
}
