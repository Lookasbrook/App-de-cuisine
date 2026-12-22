import 'package:app_cuisine/features/cook_mode/domain/step_ingredients.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fakes.dart';

/// What to have at hand at each step, read from the words of the recipe.
void main() {
  Future<List<List<String>>> of(String id) async {
    final names = {for (final i in await FakeIngredients().watchAll().first) i.id: i};
    final recipe = seedRecipes().firstWhere((r) => r.id == id);
    return [
      for (final step in stepIngredients(recipe, names)) [for (final i in step) i.ingredientId],
    ];
  }

  test('retrouve les ingrédients nommés, dans l’ordre de la phrase', () async {
    final to = await of('to-sauce-gombo');
    expect(to[0], ['oignon', 'huile_vegetale', 'tomate', 'netetou', 'poisson_seche']);
    expect(to[1], ['gombo']);
    final mafe = await of('mafe-boeuf');
    expect(mafe[1].first, 'boeuf_ragout', reason: '« la viande » est la seule viande du plat');
    expect(mafe[2], ['concentre_tomate'], reason: 'le concentré n’est pas une tomate');
    expect((await of('yassa-poulet'))[1], ['poulet_cuisses']);
  });

  test('« les légumes », « les épices » : aucune liste plutôt qu’une liste incomplète', () async {
    expect((await of('thieboudienne'))[3], isEmpty);
    expect((await of('chana-masala'))[1], isEmpty);
    expect((await of('com-chien'))[3], isEmpty);
  });

  testWidgets('la cuisson montre l’ingrédient, et sa quantité seulement s’il ne sert qu’une fois', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(uid: 'u1'),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/to-sauce-gombo/cuisiner');
    expect(find.text('Oignon'), findsOneWidget);
    await tester.tap(find.text('Étape suivante'));
    await tester.pumpAndSettle();
    expect(find.text('Gombo'), findsOneWidget);
    // Named again when serving: no quantity here.
    expect(find.descendant(of: find.byType(SingleChildScrollView), matching: find.text('300\u00A0g')), findsNothing);
  });
}
