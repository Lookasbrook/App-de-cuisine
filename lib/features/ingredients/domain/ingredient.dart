import '../../../core/json.dart';
import '../../../core/lang.dart';
import '../../profile/domain/food_profile.dart';

enum Aisle {
  supermarket('supermarche', 'Supermarché', 'Supermarket'),
  specialty('epicerie_specialisee', 'Épicerie spécialisée', 'Specialty grocery');

  const Aisle(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);
}

enum SubstituteLevel {
  equivalent('equivalent', 'même résultat', 'same result'),
  close('proche', 'un peu différent', 'a little different'),
  fallback('depannage', 'pour dépanner', 'in a pinch');

  const SubstituteLevel(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);
}

/// The four fixed zones of the MVP.
enum Zone {
  fridge('frigo', 'Frigo', 'Fridge'),
  freezer('congelateur', 'Congélateur', 'Freezer'),
  pantry('garde_manger', 'Garde-manger', 'Pantry'),
  spices('epices', 'Épices', 'Spices');

  const Zone(this.id, this.label, this.labelEn);
  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static Zone parse(Object? value) => readEnum(values, (z) => z.id, value, Zone.pantry);

  /// Where an item goes when its usual zone does not exist in this kitchen.
  Zone within(Set<Zone> available) =>
      available.contains(this) ? this : (this == Zone.freezer ? Zone.fridge : Zone.pantry);
}

class Substitute {
  const Substitute(this.ingredientId, this.level);

  final String ingredientId;
  final SubstituteLevel level;
}

class Ingredient {
  const Ingredient({
    required this.id,
    required this.nom,
    this.nomEn,
    this.synonymes = const [],
    this.rayon = Aisle.supermarket,
    this.zone = Zone.pantry,
    this.substituts = const [],
    this.allergenes = const {},
    this.animal,
    this.tagged = true,
    this.ouTrouver,
    this.ouTrouverEn,
  });

  final String id;
  final String nom;

  /// English name; the French one is shown when it is missing.
  final String? nomEn;
  final List<String> synonymes;

  String nomIn(Lang lang) => typeset(lang == Lang.en ? (nomEn ?? nom) : nom);

  /// Which kind of shop sells it, in a short sentence: on every spice and on what is hard to find.
  final String? ouTrouver;
  final String? ouTrouverEn;

  String? ouTrouverIn(Lang lang) => lang == Lang.en ? ouTrouverEn ?? ouTrouver : ouTrouver;
  final Aisle rayon;
  final Zone zone;
  final List<Substitute> substituts;

  /// Priority allergens it contains (Health Canada list).
  final Set<Allergen> allergenes;

  /// Meat, pork, fish or seafood, for diets; null otherwise.
  final AnimalKind? animal;

  /// False when its allergen or animal tags are missing or unknown to this version of the app.
  final bool tagged;

  /// True when this person must not eat it. Fails closed, like the server: an ingredient whose tags
  /// could not be read is never offered to someone with an allergy or a diet.
  bool unsafeFor(FoodProfile profile) {
    if (profile.excluded.contains(id)) return true;
    // Allergies that could not be read are not « no allergies ».
    if (!profile.known) return true;
    if (!profile.restricted) return false;
    if (!tagged) return true;
    return allergenes.any(profile.allergies.contains) || profile.diet.excludes(animal);
  }

  factory Ingredient.fromMap(String id, Map<String, dynamic> map) => Ingredient(
    id: id,
    nom: readString(map['nom'], id),
    nomEn: switch (map['nom_en']) {
      final String name when name.isNotEmpty => name,
      _ => null,
    },
    synonymes: readStrings(map['synonymes']),
    rayon: readEnum(Aisle.values, (a) => a.id, map['rayon'], Aisle.supermarket),
    zone: Zone.parse(map['zoneParDefaut']),
    substituts: [
      for (final s in readMaps(map['substituts']))
        Substitute(
          readString(s['ingredientId']),
          readEnum(SubstituteLevel.values, (l) => l.id, s['niveau'], SubstituteLevel.fallback),
        ),
    ],
    allergenes: {...readStrings(map['allergenes']).map(Allergen.fromId).nonNulls},
    animal: AnimalKind.fromId(map['animal']),
    tagged: _tagsReadable(map),
    ouTrouver: _text(map['ouTrouver']),
    ouTrouverEn: _text(map['ouTrouver_en']),
  );

  static String? _text(Object? value) => value is String && value.trim().isNotEmpty ? value : null;

  static bool _tagsReadable(Map<String, dynamic> map) {
    final allergens = map['allergenes'];
    final animal = map['animal'];
    return allergens is List &&
        allergens.every((a) => Allergen.fromId(a) != null) &&
        map.containsKey('animal') &&
        (animal == null || AnimalKind.fromId(animal) != null);
  }

  bool matches(String query) {
    final wanted = fold(query.trim());
    return wanted.isEmpty || [nom, ?nomEn, ...synonymes].any((name) => fold(name).contains(wanted));
  }
}
