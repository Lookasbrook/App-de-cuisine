import '../../../core/json.dart';
import '../../../core/lang.dart';

enum Difficulty {
  easy('facile', 'Facile', 'Easy'),
  medium('moyen', 'Moyen', 'Medium'),
  hard('difficile', 'Difficile', 'Hard');

  const Difficulty(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static Difficulty parse(Object? value) => readEnum(values, (d) => d.id, value, Difficulty.medium);
}

enum Unit {
  gram('g', 'g', 'g', 'g', 'g'),
  milliliter('ml', 'ml', 'ml', 'ml', 'ml'),
  piece('unite', '', '', '', ''),
  tablespoon('c_a_soupe', 'c. à soupe', 'c. à soupe', 'tbsp', 'tbsp'),
  teaspoon('c_a_the', 'c. à thé', 'c. à thé', 'tsp', 'tsp'),
  pinch('pincee', 'pincée', 'pincées', 'pinch', 'pinches');

  const Unit(this.id, this.singular, this.plural, this.singularEn, this.pluralEn);
  final String id;
  final String singular;
  final String plural;
  final String singularEn;
  final String pluralEn;

  String get label => this == Unit.piece ? 'unité' : singular;
  String labelIn(Lang lang) => this == Unit.piece ? lang.t('unité', 'unit') : lang.t(singular, singularEn);
}

enum CookingFunction {
  oven('cuire_four', 'four', 'an oven'),
  stove('cuire_plaque', 'plaque de cuisson', 'a stovetop'),
  simmer('mijoter', 'de quoi mijoter', 'something to simmer in'),
  reheat('rechauffer', 'de quoi réchauffer', 'something to reheat with'),
  airFry('frire_air', 'air fryer', 'an air fryer'),
  pressure('cuire_pression', 'autocuiseur', 'a pressure cooker'),
  rice('cuire_riz', 'riz-cuiseur', 'a rice cooker'),
  blend('mixer', 'mixeur', 'a blender'),
  chop('hacher', 'hachoir', 'a chopper'),
  toast('griller', 'de quoi griller', 'something to toast with');

  const CookingFunction(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  static String labelOf(String id, [Lang lang = Lang.fr]) {
    for (final f in values) {
      if (f.id == id) return lang.t(f.label, f.labelEn);
    }
    return id;
  }
}

class RecipeIngredient {
  const RecipeIngredient({
    required this.ingredientId,
    required this.quantite,
    required this.unite,
    this.optionnel = false,
  });

  final String ingredientId;
  final double quantite;
  final Unit unite;
  final bool optionnel;

  Map<String, Object> toMap() => {
    'ingredientId': ingredientId,
    'quantite': quantite,
    'unite': unite.id,
    'optionnel': optionnel,
  };
}

class RecipeStep {
  const RecipeStep(this.texte, {this.minuteur});

  final String texte;

  /// Seconds.
  final int? minuteur;

  Map<String, Object?> toMap() => {'texte': texte, 'minuteur': minuteur};
}

class Recipe {
  const Recipe({
    required this.id,
    required this.titre,
    required this.cuisineId,
    this.portionsDeBase = 4,
    this.temps = 30,
    this.niveau = Difficulty.easy,
    this.fonctionsRequises = const [],
    this.ingredients = const [],
    this.etapes = const [],
    this.validee = false,
    this.valideeParNom,
    this.version = 0,
    this.photo,
  });

  final String id;
  final String titre;
  final String cuisineId;
  final int portionsDeBase;
  final int temps;
  final Difficulty niveau;
  final List<String> fonctionsRequises;
  final List<RecipeIngredient> ingredients;
  final List<RecipeStep> etapes;
  final bool validee;
  final String? valideeParNom;
  final int version;

  /// App asset (`assets/photos/…`) or https URL; null when the cook has not added one.
  final String? photo;

  factory Recipe.fromMap(String id, Map<String, dynamic> map) => Recipe(
    id: id,
    titre: readString(map['titre'], 'Sans titre'),
    cuisineId: readString(map['cuisineId']),
    portionsDeBase: readInt(map['portionsDeBase'], 4).clamp(1, 50),
    temps: readInt(map['temps']),
    niveau: Difficulty.parse(map['niveau']),
    fonctionsRequises: readStrings(map['fonctionsRequises']),
    ingredients: [
      for (final i in readMaps(map['ingredients']))
        RecipeIngredient(
          ingredientId: readString(i['ingredientId']),
          quantite: i['quantite'] is num ? (i['quantite'] as num).toDouble() : 0,
          unite: readEnum(Unit.values, (u) => u.id, i['unite'], Unit.piece),
          optionnel: i['optionnel'] == true,
        ),
    ],
    etapes: [
      for (final e in readMaps(map['etapes']))
        RecipeStep(readString(e['texte']), minuteur: e['minuteur'] is num ? readInt(e['minuteur']) : null),
    ],
    validee: map['statut'] == 'validee',
    valideeParNom: map['validee_par_nom'] as String?,
    version: readInt(map['version']),
    photo: map['photo'] is String ? map['photo'] as String : null,
  );

  Map<String, Object> contentToMap() => {
    'titre': titre,
    'cuisineId': cuisineId,
    'portionsDeBase': portionsDeBase,
    'temps': temps,
    'niveau': niveau.id,
    'fonctionsRequises': fonctionsRequises,
    'ingredients': [for (final i in ingredients) i.toMap()],
    'etapes': [for (final e in etapes) e.toMap()],
    // Kept on every save: the editor rewrites the whole document.
    'photo': ?photo,
  };
}

/// "1 ¼", "350 g", "2 c. à soupe": rounded to what a cook can measure. English: "1.25 kg", "2 tbsp".
String formatQuantity(double quantity, Unit unit, [Lang lang = Lang.fr]) {
  if (unit == Unit.gram || unit == Unit.milliliter) {
    final step = quantity >= 100 ? 10 : (quantity >= 20 ? 5 : 1);
    final rounded = (quantity / step).round() * step;
    // 1 000 g and more read as kilos, 1 000 ml as litres: « 1,25 kg », « 1 L ».
    if (rounded >= 1000) {
      final big = (rounded / 1000)
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'\.?0+$'), '')
          .replaceAll('.', lang == Lang.fr ? ',' : '.');
      return '$big ${unit == Unit.gram ? 'kg' : 'L'}';
    }
    return '${rounded == 0 ? 1 : rounded} ${unit.singular}';
  }
  final en = lang == Lang.en;
  final quarters = (quantity * 4).round().clamp(1, 1 << 30);
  final whole = quarters ~/ 4;
  final part = const ['', '¼', '½', '¾'][quarters % 4];
  final number = [if (whole > 0) '$whole', if (part.isNotEmpty) part].join(' ');
  final label = quarters >= 8 ? (en ? unit.pluralEn : unit.plural) : (en ? unit.singularEn : unit.singular);
  return label.isEmpty ? number : '$number $label';
}

String formatMinutes(int minutes) {
  if (minutes < 60) return '$minutes min';
  final rest = minutes % 60;
  return rest == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h ${rest.toString().padLeft(2, '0')}';
}
