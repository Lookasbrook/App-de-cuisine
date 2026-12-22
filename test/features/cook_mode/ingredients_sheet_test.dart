import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// While cooking, the quantities are one tap away, at the portions chosen on the recipe sheet.
void main() {
  testWidgets('mode cuisine : les ingrédients pour 8 portions, sans quitter la cuisson', (tester) async {
    final analytics = FakeAnalytics();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        analytics: analytics,
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/crepes/cuisiner?portions=8');
    await tester.tap(find.byTooltip('Ingrédients'));
    await tester.pumpAndSettle();
    expect(find.text('Pour 8 portions'), findsOneWidget);
    // 500 ml of milk for 4, doubled: written in litres.
    expect(find.text('1 L'), findsOneWidget);
    expect(find.text('500 g'), findsOneWidget);
    expect(analytics.events, contains('cuisson_ingredients_vus'));
    // Closing the sheet leaves the cook exactly where they were.
    await tester.tapAt(const Offset(200, 40));
    await tester.pumpAndSettle();
    expect(find.text('Étape 1 sur 5'), findsOneWidget);
  });

  testWidgets('sans portions dans le lien : celles de la recette', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/crepes/cuisiner');
    await tester.tap(find.byTooltip('Ingrédients'));
    await tester.pumpAndSettle();
    expect(find.text('Pour 4 portions'), findsOneWidget);
    expect(find.text('500 ml'), findsOneWidget);
  });
}
