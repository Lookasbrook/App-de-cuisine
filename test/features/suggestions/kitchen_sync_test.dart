import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets('les idées affichent le badge « À finir vite » et se rafraîchissent quand la cuisine change', (
    tester,
  ) async {
    final kitchen = FakeKitchen(
      articles: {'tomate': const PantryItem(zone: Zone.fridge, peremption: '2026-12-23')},
    );
    final suggestions = FakeSuggestions(
      const Suggestions(
        plats: [
          DishSuggestion(
            recetteId: 'yassa',
            titre: 'Poulet yassa',
            cuisineId: 'senegal',
            temps: 45,
            niveau: Difficulty.easy,
            aUtiliserVite: ['tomate'],
          ),
        ],
      ),
    );
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: kitchen,
        suggestions: suggestions,
      ),
    );
    await open(tester, '/');
    expect(find.text('À finir vite'), findsOneWidget);
    expect(find.text('Voir plus'), findsOneWidget);
    final callsBefore = suggestions.asked.length;

    // Expiry-only change on an existing ingredient triggers a fresh suggestion request.
    await kitchen.updateArticles(
      'u1',
      set: {'tomate': const PantryItem(zone: Zone.fridge, peremption: '2026-12-22')},
    );
    await tester.pumpAndSettle();
    final callsAfterExpiry = suggestions.asked.length;
    expect(callsAfterExpiry, greaterThan(callsBefore));

    // Equipment-only change triggers another fresh suggestion request.
    await kitchen.saveConfig('u1', const KitchenConfig(equipement: ['four', 'air_fryer']));
    await tester.pumpAndSettle();
    expect(suggestions.asked.length, greaterThan(callsAfterExpiry));
  });

  DishSuggestion dish(String id) =>
      DishSuggestion(recetteId: id, titre: id, cuisineId: 'senegal', temps: 45, niveau: Difficulty.easy);
  Suggestions three(String prefix) => Suggestions(
    plats: [
      for (final n in [1, 2, 3]) dish('$prefix$n'),
    ],
  );
  final more = find.text('D’autres idées');

  testWidgets('cuisine vide : pas de classement, et « D’autres idées » en propose de nouvelles', (tester) async {
    final (suggestions, analytics) = (FakeSuggestions(three('A')), FakeAnalytics());
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        suggestions: suggestions,
        analytics: analytics,
      ),
    );
    await open(tester, '/plats');
    expect(find.text('A1'), findsOneWidget);
    expect(find.text('Le plus faisable'), findsNothing);

    suggestions.result = three('B');
    await tester.scrollUntilVisible(more, 300, scrollable: find.byType(Scrollable).last);
    await tapText(tester, 'D’autres idées');
    expect(analytics.events, contains('autres_idees'));
    expect(find.text('B3'), findsOneWidget);
    expect(find.text('A3'), findsNothing);

    // A failure keeps the ideas already there.
    suggestions.nextError = Exception('réseau');
    await tapText(tester, 'D’autres idées');
    expect(find.text('B3'), findsOneWidget);
  });

  testWidgets('avec des ingrédients : le plus faisable en tête, rien de tiré au hasard', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        kitchen: FakeKitchen(articles: {'tomate': const PantryItem(zone: Zone.fridge)}),
        suggestions: FakeSuggestions(three('A')),
      ),
    );
    await open(tester, '/plats');
    expect(find.text('Le plus faisable'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('A3'), 300, scrollable: find.byType(Scrollable).last);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(more, findsNothing);
  });
}
