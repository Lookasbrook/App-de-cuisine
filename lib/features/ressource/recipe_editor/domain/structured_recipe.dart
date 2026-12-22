import '../../../../core/json.dart';
import '../../../../core/lang.dart';
import '../../../recipe/domain/recipe.dart';

/// A cook's explanation put in shape by the AI, to be corrected before saving.
class StructuredRecipe {
  const StructuredRecipe({required this.recipe, required this.toComplete, required this.unknown});

  final Recipe recipe;
  final List<String> toComplete;
  final List<String> unknown;

  factory StructuredRecipe.fromMap(String cuisineId, Map<String, dynamic> map) {
    final fiche = Map<String, dynamic>.from(map['fiche'] as Map? ?? const {});
    return StructuredRecipe(
      recipe: Recipe.fromMap('', {...fiche, 'titre': fiche['titre'] ?? '', 'cuisineId': cuisineId}),
      toComplete: readStrings(map['aCompleter']),
      unknown: readStrings(map['nonReconnus']),
    );
  }

  static const _labels = {
    'titre': ('le titre', 'the title'),
    'portionsDeBase': ('les portions', 'the servings'),
    'temps': ('le temps', 'the time'),
    'niveau': ('le niveau', 'the level'),
    'ingredients': ('les quantités', 'the quantities'),
    'etapes': ('les étapes', 'the steps'),
  };

  List<String> notices([Lang lang = Lang.fr]) {
    final missing = toComplete.map((k) => _labels[k] == null ? k : lang.t(_labels[k]!.$1, _labels[k]!.$2)).join(', ');
    return [
      if (toComplete.isNotEmpty) lang.t('À compléter : $missing.', 'To fill in: $missing.'),
      if (unknown.isNotEmpty)
        lang.t(
          'Absents de la liste, donc non ajoutés : ${unknown.join(', ')}.',
          'Not on the list, so not added: ${unknown.join(', ')}.',
        ),
    ];
  }
}
