import '../../ingredients/domain/ingredient.dart';
import 'recipe.dart';

class NeededIngredient {
  const NeededIngredient({required this.item, required this.ingredient, this.substitutes = const []});

  final RecipeIngredient item;

  /// Null when the ingredient left the closed list.
  final Ingredient? ingredient;

  /// Best first; `owned` is true when the user has it.
  final List<({Ingredient ingredient, SubstituteLevel level, bool owned})> substitutes;
}

class IngredientGroups {
  const IngredientGroups({required this.owned, required this.supermarket, required this.specialty});

  final List<NeededIngredient> owned;
  final List<NeededIngredient> supermarket;
  final List<NeededIngredient> specialty;
}

IngredientGroups groupIngredients(Recipe recipe, Map<String, Ingredient> list, Set<String> available) {
  final owned = <NeededIngredient>[];
  final supermarket = <NeededIngredient>[];
  final specialty = <NeededIngredient>[];
  for (final item in recipe.ingredients) {
    final ingredient = list[item.ingredientId];
    if (available.contains(item.ingredientId)) {
      owned.add(NeededIngredient(item: item, ingredient: ingredient));
      continue;
    }
    final substitutes = [
      for (final s in ingredient?.substituts ?? const <Substitute>[])
        if (list[s.ingredientId] case final found?)
          (ingredient: found, level: s.level, owned: available.contains(s.ingredientId)),
    ]..sort((a, b) => a.owned == b.owned ? a.level.index - b.level.index : (a.owned ? -1 : 1));
    (ingredient?.rayon == Aisle.specialty ? specialty : supermarket).add(
      NeededIngredient(item: item, ingredient: ingredient, substitutes: substitutes),
    );
  }
  return IngredientGroups(owned: owned, supermarket: supermarket, specialty: specialty);
}
