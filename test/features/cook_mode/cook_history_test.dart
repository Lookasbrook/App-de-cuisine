import 'package:app_cuisine/features/cook_mode/domain/cook_history.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

const _recipe = Recipe(
  id: 'yassa',
  cuisineId: 'senegal',
  titre: 'Poulet yassa',
  validee: true,
  portionsDeBase: 4,
  etapes: [
    RecipeStep('Faire mariner le poulet.'),
    RecipeStep('Faire dorer et mijoter.'),
  ],
);

void main() {
  testWidgets('terminer une recette enregistre automatiquement dans l’historique', (tester) async {
    final history = FakeCookHistory();
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes([_recipe]),
        cookHistory: history,
      ),
    );
    await open(tester, '/recette/yassa/cuisiner');
    await tapText(tester, 'Étape suivante');
    await tapText(tester, 'C’est prêt');

    expect(history.entries, hasLength(1));
    expect(history.entries.first.recetteId, 'yassa');
    expect(history.entries.first.titre, 'Poulet yassa');
    expect(history.entries.first.portions, 4);
  });

  testWidgets('l’écran historique affiche les plats préparés et permet de les supprimer', (tester) async {
    final history = FakeCookHistory([
      CookHistoryEntry(
        id: 'yassa_1',
        recetteId: 'yassa',
        titre: 'Poulet yassa',
        cuisineId: 'senegal',
        photo: '',
        portions: 4,
        cuisineeLe: DateTime(2026, 12, 20),
      ),
    ]);
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes([_recipe]),
        cookHistory: history,
      ),
    );
    await open(tester, '/historique');
    expect(find.text('Poulet yassa'), findsOneWidget);
    expect(find.textContaining('4 portions'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tapText(tester, 'Supprimer');
    expect(history.entries, isEmpty);
    expect(find.textContaining('Tu n’as pas encore terminé de plat'), findsOneWidget);
  });
}
