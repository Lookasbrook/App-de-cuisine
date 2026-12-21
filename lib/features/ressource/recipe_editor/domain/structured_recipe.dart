import '../../../../core/json.dart';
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
    'titre': 'le titre',
    'portionsDeBase': 'les portions',
    'temps': 'le temps',
    'niveau': 'le niveau',
    'ingredients': 'les quantités',
    'etapes': 'les étapes',
  };

  List<String> get notices => [
    if (toComplete.isNotEmpty) 'À compléter : ${toComplete.map((k) => _labels[k] ?? k).join(', ')}.',
    if (unknown.isNotEmpty) 'Absents de la liste, donc non ajoutés : ${unknown.join(', ')}.',
  ];
}
