import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/kitchen/domain/kitchen.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/suggestions/domain/suggestion.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

void main() {
  testWidgets('les idées affichent le badge « À finir vite » et se rafraîchissent quand la cuisine change', (tester) async {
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
    await kitchen.updateArticles('u1', set: {'tomate': const PantryItem(zone: Zone.fridge, peremption: '2026-12-22')});
    await tester.pumpAndSettle();
    final callsAfterExpiry = suggestions.asked.length;
    expect(callsAfterExpiry, greaterThan(callsBefore));

    // Equipment-only change triggers another fresh suggestion request.
    await kitchen.saveConfig('u1', const KitchenConfig(equipement: ['four', 'air_fryer']));
    await tester.pumpAndSettle();
    expect(suggestions.asked.length, greaterThan(callsAfterExpiry));
  });
}
