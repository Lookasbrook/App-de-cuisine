import '../../../recipe/domain/recipe.dart';

/// What prevents saving at all.
List<String> draftProblems(Recipe recipe) => [
  if (recipe.titre.trim().isEmpty) 'Donne un titre à la recette.',
  if (recipe.titre.length > 120) 'Le titre est trop long (120 caractères au plus).',
  if (recipe.portionsDeBase < 1 || recipe.portionsDeBase > 50) 'Portions : de 1 à 50.',
  if (recipe.temps < 1 || recipe.temps > 1440) 'Temps : de 1 à 1440 minutes.',
  if (recipe.ingredients.length > 60) 'Pas plus de 60 ingrédients.',
  if (recipe.etapes.length > 40) 'Pas plus de 40 étapes.',
];

/// What prevents publishing. Security rules cannot look inside lists, so this is where they are checked.
List<String> publishProblems(Recipe recipe, {required String nom, required Set<String> knownIngredients}) => [
  ...draftProblems(recipe),
  if (nom.trim().isEmpty) 'Écris ton nom : il est affiché sur la fiche validée.',
  if (!recipe.ingredients.any((i) => !i.optionnel)) 'Ajoute au moins un ingrédient non optionnel.',
  if (recipe.ingredients.any((i) => i.quantite <= 0)) 'Indique la quantité de chaque ingrédient.',
  if (recipe.ingredients.any((i) => !knownIngredients.contains(i.ingredientId)))
    "Un ingrédient n'est plus dans la liste. Retire-le ou remplace-le.",
  if (recipe.etapes.isEmpty) 'Ajoute au moins une étape.',
  if (recipe.etapes.any((e) => e.texte.trim().isEmpty)) 'Une étape est vide.',
];

/// Accepts "1,5" and "1.5". Null when it is not a number.
double? parseDecimal(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value.isFinite ? value : null;
}

String formatDecimal(double value) =>
    (value == value.roundToDouble() ? value.toInt().toString() : value.toString()).replaceAll('.', ',');
