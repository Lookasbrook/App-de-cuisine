import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// Signing out costs a password: the app asks first, and « Annuler » keeps the session.
void main() {
  testWidgets('déconnexion : confirmation, annulation possible', (tester) async {
    final auth = FakeAuth(uid: 'u1');
    await tester.pumpWidget(testApp(auth: auth, recipes: FakeRecipes(seedRecipes())));
    await open(tester, '/profil');
    final row = find.widgetWithText(ListTile, 'Me déconnecter');
    await tester.scrollUntilVisible(row, 300, scrollable: find.byType(Scrollable).first);
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.text('Te déconnecter ?'), findsOneWidget);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(row, findsOneWidget);

    await tester.tap(row);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Me déconnecter'));
    await tester.pumpAndSettle();
    expect(row, findsNothing);
  });

  testWidgets('mot de passe : l’œil l’affiche puis le masque', (tester) async {
    await tester.pumpWidget(testApp(auth: FakeAuth(), recipes: FakeRecipes(seedRecipes())));
    await tester.pumpAndSettle();
    bool hidden() => tester
        .widget<EditableText>(
          find.descendant(of: find.widgetWithText(TextFormField, 'Mot de passe'), matching: find.byType(EditableText)),
        )
        .obscureText;
    expect(hidden(), isTrue);
    await tester.ensureVisible(find.byTooltip('Afficher le mot de passe'));
    await tester.pump();
    await tester.tap(find.byTooltip('Afficher le mot de passe'));
    await tester.pump();
    expect(hidden(), isFalse);
    await tester.tap(find.byTooltip('Masquer le mot de passe'));
    await tester.pump();
    expect(hidden(), isTrue);
  });
}
