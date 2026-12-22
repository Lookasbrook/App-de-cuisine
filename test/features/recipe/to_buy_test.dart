import 'package:app_cuisine/features/ingredients/domain/ingredient.dart';
import 'package:app_cuisine/features/recipe/domain/recipe.dart';
import 'package:app_cuisine/features/recipe/domain/shopping.dart';
import 'package:flutter_test/flutter_test.dart';

/// The recipe sheet's "N à acheter" must agree with the dish card's "Il manque N ingrédients".
void main() {
  RecipeIngredient item(String id, {bool optional = false}) =>
      RecipeIngredient(ingredientId: id, quantite: 1, unite: Unit.gram, optionnel: optional);

  test('optional items and items with an owned substitute are not to buy', () {
    final list = {
      'riz_long': const Ingredient(
        id: 'riz_long',
        nom: 'Riz',
        substituts: [Substitute('riz_brise', SubstituteLevel.close)],
      ),
      'riz_brise': const Ingredient(id: 'riz_brise', nom: 'Riz brisé'),
      'huile': const Ingredient(id: 'huile', nom: 'Huile'),
      'olive': const Ingredient(id: 'olive', nom: 'Olives'),
      'oignon': const Ingredient(id: 'oignon', nom: 'Oignon'),
    };
    final recipe = Recipe(
      id: 'r',
      titre: 'R',
      cuisineId: 'c',
      ingredients: [item('riz_long'), item('huile'), item('olive', optional: true), item('oignon')],
    );
    final groups = groupIngredients(recipe, list, {'riz_brise', 'oignon'});
    expect(groups.supermarket, hasLength(3), reason: 'all three are still listed under Supermarché');
    expect(groups.toBuy, 1, reason: 'only the oil really has to be bought');
  });
}
