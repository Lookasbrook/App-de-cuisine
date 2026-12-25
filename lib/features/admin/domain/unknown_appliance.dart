/// An appliance people added to their kitchen that the catalogue lacks, from `listerAppareilsInconnus`.
/// Names and counts only: nothing says who added it.
class UnknownAppliance {
  const UnknownAppliance({required this.nom, required this.personnes, this.type = 'cuisson', this.fonctions = const []});

  final String nom;
  final int personnes;

  /// `cuisson` or `preparation`.
  final String type;
  final List<String> fonctions;

  factory UnknownAppliance.fromMap(Map<Object?, Object?> map) => UnknownAppliance(
    nom: map['nom'] is String ? map['nom']! as String : '',
    personnes: map['personnes'] is num ? (map['personnes']! as num).toInt() : 0,
    type: map['type'] == 'preparation' ? 'preparation' : 'cuisson',
    fonctions: [
      for (final f in map['fonctions'] is List ? map['fonctions']! as List : const []) ?(f is String ? f : null),
    ],
  );
}

/// What the page shows: the most frequent unknown appliances, out of how many kitchens.
class UnknownAppliances {
  const UnknownAppliances({this.appareils = const [], this.cuisines = 0});

  final List<UnknownAppliance> appareils;
  final int cuisines;

  factory UnknownAppliances.fromMap(Map<Object?, Object?> map) => UnknownAppliances(
    appareils: [
      for (final a in map['appareils'] is List ? map['appareils']! as List : const [])
        if (a is Map) UnknownAppliance.fromMap(a),
    ],
    cuisines: map['cuisines'] is num ? (map['cuisines']! as num).toInt() : 0,
  );
}

/// What the admin puts in the catalogue.
class NewAppliance {
  const NewAppliance({required this.nom, this.nomEn = '', required this.type, required this.fonctions});

  final String nom;
  final String nomEn;
  final String type;
  final List<String> fonctions;
}
