import 'package:app_cuisine/features/cook_mode/domain/step_ingredients.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:app_cuisine/features/profile/domain/food_profile.dart';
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
    expect(to[1], ['gombo', 'piment_frais']);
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

  testWidgets('la cuisson montre l’ingrédient, et sa quantité, « en tout » s’il sert plusieurs fois', (tester) async {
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
    // Used again when serving: the total, said as a total.
    expect(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.textContaining(RegExp(r'^300.g en tout$')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('un ingrédient à éviter reste visible, avec son avertissement', (tester) async {
    await tester.pumpWidget(
      testApp(
        auth: FakeAuth(
          uid: 'u1',
          profile: const Profile(food: FoodProfile(excluded: {'poisson_seche', 'oignon'}, completed: true)),
        ),
        recipes: FakeRecipes(seedRecipes()),
      ),
    );
    await open(tester, '/recette/to-sauce-gombo/cuisiner');
    expect(find.text('Poisson séché'), findsOneWidget);
    expect(find.text('Tu l’évites : n’en mets pas'), findsOneWidget, reason: 'le poisson séché est optionnel');
    expect(find.text('Oignon'), findsOneWidget);
    expect(find.text('Contient ce que tu évites'), findsOneWidget);
  });
}
