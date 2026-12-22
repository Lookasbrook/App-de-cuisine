import '../../ingredients/domain/ingredient.dart';
import '../../profile/domain/food_profile.dart';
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

  /// What the user really has to buy: same rule as the dish card (optional items and items with an owned substitute
  /// don't count), so the recipe sheet never contradicts the suggestion that led to it.
  int get toBuy =>
      [...supermarket, ...specialty].where((n) => !n.item.optionnel && !n.substitutes.any((s) => s.owned)).length;
}

/// [profile]: a substitute this person must not eat is never offered (what they already own is theirs to judge).
IngredientGroups groupIngredients(
  Recipe recipe,
  Map<String, Ingredient> list,
  Set<String> available, [
  FoodProfile profile = const FoodProfile(),
]) {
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
        if (list[s.ingredientId] case final found? when !found.unsafeFor(profile))
          (ingredient: found, level: s.level, owned: available.contains(s.ingredientId)),
    ]..sort((a, b) => a.owned == b.owned ? a.level.index - b.level.index : (a.owned ? -1 : 1));
    (ingredient?.rayon == Aisle.specialty ? specialty : supermarket).add(
      NeededIngredient(item: item, ingredient: ingredient, substitutes: substitutes),
    );
  }
  return IngredientGroups(owned: owned, supermarket: supermarket, specialty: specialty);
}
