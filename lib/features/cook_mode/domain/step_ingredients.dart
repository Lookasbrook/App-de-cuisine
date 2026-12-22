import '../../../core/json.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../recipe/domain/recipe.dart';

/// First words that name a family, not an ingredient: « sauce » in a step is rarely the soy sauce.
const _vague = {'sauce', 'pate', 'pates', 'feuille', 'feuilles', 'graine', 'graines', 'jus', 'creme', 'noix', 'fruit'};

/// « Cuisses de poulet » is « le poulet » in a step, and often « la viande ».
const _meats = {'poulet', 'boeuf', 'porc', 'agneau', 'veau', 'dinde'};

/// Words that stand for several ingredients without naming them: a list would then miss some, so there is none.
const _groups = {'legume', 'epice', 'herbe', 'garniture'};

String _stem(String word) =>
    word.length > 3 && (word.endsWith('s') || word.endsWith('x')) ? word.substring(0, word.length - 1) : word;

List<String> _words(String text) => [
  for (final w in fold(text).split(RegExp('[^a-z0-9]+')))
    if (w.isNotEmpty) _stem(w),
];

/// For each step, the ingredients of the recipe its text names, found by their words: nothing is guessed, and a name
/// that could be two of them is left out.
List<List<RecipeIngredient>> stepIngredients(Recipe recipe, Map<String, Ingredient> names) {
  final phrases = <(List<String>, RecipeIngredient)>[];
  final heads = <String, List<RecipeIngredient>>{};
  for (final item in recipe.ingredients) {
    final ingredient = names[item.ingredientId];
    if (ingredient == null) continue;
    for (final name in {ingredient.nom, ...ingredient.synonymes}) {
      final words = _words(name);
      if (words.isNotEmpty) phrases.add((words, item));
    }
    final head = _words(ingredient.nom).first;
    for (final word in _words(ingredient.nom).toSet()) {
      if (_meats.contains(word) || word == 'poisson') {
        if (word != head) (heads[word] ??= []).add(item);
        if (_meats.contains(word)) (heads['viande'] ??= []).add(item);
      }
    }
    if (!_vague.contains(head)) (heads[head] ??= []).add(item);
  }
  for (final MapEntry(:key, :value) in heads.entries) {
    if (value.length == 1) phrases.add(([key], value.single));
  }
  // The longest first: « concentré de tomate » must not count as a tomato.
  phrases.sort((a, b) => b.$1.length - a.$1.length);
  return [
    for (final step in recipe.etapes)
      () {
        final text = <String?>[..._words(step.texte)];
        if (text.any(_groups.contains) || fold(step.texte).contains('les sauces')) return <RecipeIngredient>[];
        final found = <RecipeIngredient, int>{};
        for (final (words, item) in phrases) {
          for (var i = 0; i + words.length <= text.length; i++) {
            if (Iterable<int>.generate(words.length).every((k) => text[i + k] == words[k])) {
              found[item] = found[item] == null || i < found[item]! ? i : found[item]!;
              text.fillRange(i, i + words.length, null);
            }
          }
        }
        // In the order of the sentence.
        return found.keys.toList()..sort((a, b) => found[a]!.compareTo(found[b]!));
      }(),
  ];
}
