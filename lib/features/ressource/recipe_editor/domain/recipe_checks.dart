import '../../../../core/lang.dart';
import '../../../recipe/domain/recipe.dart';

/// What prevents saving at all.
List<String> draftProblems(Recipe recipe, [Lang lang = Lang.fr]) => [
  if (recipe.titre.trim().isEmpty) lang.t('Donne un titre à la recette.', 'Give the recipe a title.'),
  if (recipe.titre.length > 120)
    lang.t('Le titre est trop long (120 caractères au plus).', 'The title is too long (120 characters at most).'),
  if (recipe.portionsDeBase < 1 || recipe.portionsDeBase > 50)
    lang.t('Portions : de 1 à 50.', 'Servings: from 1 to 50.'),
  if (recipe.temps < 1 || recipe.temps > 1440) lang.t('Temps : de 1 à 1440 minutes.', 'Time: from 1 to 1440 minutes.'),
  if (recipe.ingredients.length > 60) lang.t('Pas plus de 60 ingrédients.', 'No more than 60 ingredients.'),
  if (recipe.etapes.length > 40) lang.t('Pas plus de 40 étapes.', 'No more than 40 steps.'),
];

/// What prevents publishing. Security rules cannot look inside lists, so this is where they are checked.
List<String> publishProblems(
  Recipe recipe, {
  required String nom,
  required Set<String> knownIngredients,
  Lang lang = Lang.fr,
}) => [
  ...draftProblems(recipe, lang),
  if (nom.trim().isEmpty)
    lang.t('Écris ton nom : il est affiché sur la fiche validée.', 'Write your name: it shows on the checked recipe.'),
  if (!recipe.ingredients.any((i) => !i.optionnel))
    lang.t('Ajoute au moins un ingrédient non optionnel.', 'Add at least one ingredient that isn’t optional.'),
  if (recipe.ingredients.any((i) => i.quantite <= 0))
    lang.t('Indique la quantité de chaque ingrédient.', 'Give a quantity for each ingredient.'),
  if (recipe.ingredients.any((i) => !knownIngredients.contains(i.ingredientId)))
    lang.t(
      'Un ingrédient n’est plus dans la liste. Retire-le ou remplace-le.',
      'An ingredient is no longer on the list. Remove or replace it.',
    ),
  if (recipe.etapes.isEmpty) lang.t('Ajoute au moins une étape.', 'Add at least one step.'),
  if (recipe.etapes.any((e) => e.texte.trim().isEmpty)) lang.t('Une étape est vide.', 'A step is empty.'),
];

/// Meat and fish that make people ill when undercooked.
const _toCook = {
  'poulet_cuisses', 'poulet_poitrine', 'poulet_entier', 'dinde_hachee', 'boeuf_hache', //
  'porc_hache', 'porc_filet', 'saucisse', 'poisson_blanc', 'poisson_entier', 'saumon',
};

/// A temperature inside the food (63 to 99 °C): « four à 190 °C » says nothing about the meat.
bool _inside(String text) =>
    RegExp(r'(\d{2,3})\s?°\s?([CF])?')
        .allMatches(text)
        .any((m) => m[2] == 'F' ? _between(m[1]!, 145, 211) : _between(m[1]!, 63, 99));

bool _between(String text, int low, int high) => int.parse(text) >= low && int.parse(text) <= high;

/// What deserves a second look before publishing. Never blocks: the cook decides.
List<String> publishAdvice(Recipe recipe, [Lang lang = Lang.fr]) {
  // A step done « pendant ce temps » adds nothing to the total.
  final timers = [
    for (final e in recipe.etapes)
      if (!e.texte.toLowerCase().contains('pendant ce temps')) e.minuteur ?? 0,
  ].fold(0, (a, b) => a + b);
  return [
    if (timers > recipe.temps * 60)
      lang.t(
        'Les minuteurs font ${(timers / 60).ceil()} min, plus que le temps annoncé (${recipe.temps} min).',
        'The timers add up to ${(timers / 60).ceil()} min, more than the stated time (${recipe.temps} min).',
      ),
    if (recipe.ingredients.any((i) => _toCook.contains(i.ingredientId)) && !recipe.etapes.any((e) => _inside(e.texte)))
      lang.t(
        'Dis comment savoir que la viande ou le poisson est cuit, avec la température au centre.',
        'Say how to tell the meat or fish is done, with the temperature in the centre.',
      ),
  ];
}

/// Accepts "1,5" and "1.5". Null when it is not a number.
double? parseDecimal(String text) {
  final value = double.tryParse(text.trim().replaceAll(',', '.'));
  return value != null && value.isFinite ? value : null;
}

String formatDecimal(double value) =>
    (value == value.roundToDouble() ? value.toInt().toString() : value.toString()).replaceAll('.', ',');
