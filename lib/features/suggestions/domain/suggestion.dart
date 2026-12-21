import '../../../core/json.dart';
import '../../recipe/domain/recipe.dart';

class DishSuggestion {
  const DishSuggestion({
    required this.recetteId,
    required this.cuisineId,
    required this.titre,
    required this.temps,
    required this.niveau,
    this.manquants = const [],
    this.remplaces = const {},
    this.aUtiliserVite = const [],
    this.fonctionsManquantes = const [],
  });

  final String recetteId;
  final String cuisineId;
  final String titre;
  final int temps;
  final Difficulty niveau;
  final List<String> manquants;

  /// Requested ingredient -> what the user has instead.
  final Map<String, String> remplaces;
  final List<String> aUtiliserVite;
  final List<String> fonctionsManquantes;

  factory DishSuggestion.fromMap(Map<String, dynamic> map) => DishSuggestion(
    recetteId: readString(map['recetteId']),
    cuisineId: readString(map['cuisineId']),
    titre: readString(map['titre']),
    temps: readInt(map['temps']),
    niveau: Difficulty.parse(map['niveau']),
    manquants: readStrings(map['manquants']),
    remplaces: {for (final r in readMaps(map['remplaces'])) readString(r['ingredientId']): readString(r['par'])},
    aUtiliserVite: readStrings(map['aUtiliserVite']),
    fonctionsManquantes: readStrings(map['fonctionsManquantes']),
  );
}

class Suggestions {
  const Suggestions({required this.plats, this.aucuneRecettePourCuisine = false});

  /// Best first, three at most.
  final List<DishSuggestion> plats;

  /// The chosen cuisine has no validated recipe: [plats] holds the closest one from elsewhere.
  final bool aucuneRecettePourCuisine;
}
