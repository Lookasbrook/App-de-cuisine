import 'package:app_cuisine/core/failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// Apple and Law 25: the account can be deleted from the app, after one clear confirmation.
void main() {
  Future<void> askToDelete(WidgetTester tester) async {
    final row = find.text('Supprimer mon compte');
    await tester.scrollUntilVisible(row, 300, scrollable: find.byType(Scrollable).first);
    // Lift it above the tab bar before tapping.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
  }

  testWidgets('annuler ne supprime rien ; confirmer supprime et déconnecte', (tester) async {
    final (auth, analytics) = (FakeAuth(uid: 'u1'), FakeAnalytics());
    await tester.pumpWidget(testApp(auth: auth, analytics: analytics, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/profil');

    await askToDelete(tester);
    expect(find.text('Supprimer ton compte ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(auth.calls, isEmpty);

    await askToDelete(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(auth.calls, ['deleteAccount']);
    expect(analytics.events, contains('compte_suppression_demandee'));
    expect(find.text('Supprimer mon compte'), findsNothing, reason: 'retour à la connexion');
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('un échec est expliqué et la personne reste connectée', (tester) async {
    final auth = FakeAuth(uid: 'u1')..nextError = const Failure('Pas de connexion.', en: 'No connection.');
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/profil');
    await askToDelete(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Supprimer'));
    await tester.pumpAndSettle();
    expect(find.textContaining('La suppression a échoué'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Supprimer mon compte'), findsOneWidget);
  });
}
