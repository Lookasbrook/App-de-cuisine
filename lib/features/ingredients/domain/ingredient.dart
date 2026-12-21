import '../../../core/json.dart';

enum Aisle {
  supermarket('supermarche', 'Supermarché'),
  specialty('epicerie_specialisee', 'Épicerie spécialisée');

  const Aisle(this.id, this.label);
  final String id;
  final String label;
}

enum SubstituteLevel {
  equivalent('equivalent', 'même résultat'),
  close('proche', 'un peu différent'),
  fallback('depannage', 'pour dépanner');

  const SubstituteLevel(this.id, this.label);
  final String id;
  final String label;
}

/// The four fixed zones of the MVP.
enum Zone {
  fridge('frigo', 'Frigo'),
  freezer('congelateur', 'Congélateur'),
  pantry('garde_manger', 'Garde-manger'),
  spices('epices', 'Épices');

  const Zone(this.id, this.label);
  final String id;
  final String label;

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
    this.synonymes = const [],
    this.rayon = Aisle.supermarket,
    this.zone = Zone.pantry,
    this.substituts = const [],
  });

  final String id;
  final String nom;
  final List<String> synonymes;
  final Aisle rayon;
  final Zone zone;
  final List<Substitute> substituts;

  factory Ingredient.fromMap(String id, Map<String, dynamic> map) => Ingredient(
    id: id,
    nom: readString(map['nom'], id),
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
  );

  bool matches(String query) {
    final wanted = fold(query.trim());
    return wanted.isEmpty || [nom, ...synonymes].any((name) => fold(name).contains(wanted));
  }
}
