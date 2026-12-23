import '../../../core/json.dart';
import '../../../core/lang.dart';
import '../../recipe/domain/recipe.dart';

class DishSuggestion {
  const DishSuggestion({
    required this.recetteId,
    required this.cuisineId,
    required this.titre,
    required this.temps,
    required this.niveau,
    this.titreEn,
    this.photo,
    this.manquants = const [],
    this.remplaces = const {},
    this.aUtiliserVite = const [],
    this.fonctionsManquantes = const [],
    this.aRetirer = const [],
    this.proteines = 0,
  });

  final String recetteId;
  final String cuisineId;
  final String titre;
  final String? titreEn;

  String titreIn(Lang lang) => lang.t(titre, titreEn ?? titre);
  final int temps;
  final Difficulty niveau;
  final String? photo;
  final List<String> manquants;

  /// Requested ingredient -> what the user has instead.
  final Map<String, String> remplaces;
  final List<String> aUtiliserVite;
  final List<String> fonctionsManquantes;

  /// Optional ingredients to leave out for this person's allergies or diet.
  final List<String> aRetirer;

  /// Rough estimate, in grams per serving; 0 when unknown.
  final int proteines;

  factory DishSuggestion.fromMap(Map<String, dynamic> map) => DishSuggestion(
    recetteId: readString(map['recetteId']),
    cuisineId: readString(map['cuisineId']),
    titre: readString(map['titre']),
    titreEn: switch (map['titre_en']) {
      final String title when title.trim().isNotEmpty => title,
      _ => null,
    },
    temps: readInt(map['temps']),
    niveau: Difficulty.parse(map['niveau']),
    photo: map['photo'] is String ? map['photo'] as String : null,
    manquants: readStrings(map['manquants']),
    remplaces: {for (final r in readMaps(map['remplaces'])) readString(r['ingredientId']): readString(r['par'])},
    aUtiliserVite: readStrings(map['aUtiliserVite']),
    fonctionsManquantes: readStrings(map['fonctionsManquantes']),
    aRetirer: readStrings(map['aRetirer']),
    proteines: readInt(map['proteines']),
  );
}

class Suggestions {
  const Suggestions({required this.plats, this.aucuneRecettePourCuisine = false, this.ecartes = 0});

  /// Dishes left out because of the person's allergies or diet.
  final int ecartes;

  /// Best first, three at most.
  final List<DishSuggestion> plats;

  /// The chosen cuisine has no validated recipe: [plats] holds the closest one from elsewhere.
  final bool aucuneRecettePourCuisine;
}
