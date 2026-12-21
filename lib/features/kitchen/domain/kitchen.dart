import '../../../core/json.dart';
import '../../ingredients/domain/ingredient.dart';

class Appliance {
  const Appliance({required this.id, required this.nom, this.type = 'cuisson', this.fonctions = const []});

  final String id;
  final String nom;
  final String type;
  final List<String> fonctions;

  factory Appliance.fromMap(String id, Map<String, dynamic> map) => Appliance(
    id: id,
    nom: readString(map['nom'], id),
    type: readString(map['type'], 'cuisson'),
    fonctions: readStrings(map['fonctions']),
  );

  Map<String, Object> toMap() => {'id': id, 'nom': nom, 'type': type, 'fonctions': fonctions};
}

class KitchenConfig {
  const KitchenConfig({
    this.typeCuisine = 'studio',
    this.zones = const {Zone.fridge, Zone.freezer, Zone.pantry, Zone.spices},
    this.equipement = const [],
    this.appareilsPerso = const [],
  });

  final String typeCuisine;
  final Set<Zone> zones;
  final List<String> equipement;
  final List<Appliance> appareilsPerso;

  factory KitchenConfig.fromMap(Map<String, dynamic> map) => KitchenConfig(
    typeCuisine: readString(map['typeCuisine'], 'studio'),
    // Fridge and pantry always exist: they are the fallback of the two others.
    zones: {Zone.fridge, Zone.pantry, for (final z in readMaps(map['zones'])) Zone.parse(z['type'])},
    equipement: readStrings(map['equipement']),
    appareilsPerso: [for (final a in readMaps(map['appareilsPerso'])) Appliance.fromMap(readString(a['id']), a)],
  );

  Map<String, Object> toMap() => {
    'typeCuisine': typeCuisine,
    'zones': [
      for (final (index, zone) in Zone.values.where(zones.contains).indexed)
        {'id': zone.id, 'nom': zone.label, 'type': zone.id, 'position': index, 'couleur': null},
    ],
    'equipement': equipement,
    'appareilsPerso': [for (final a in appareilsPerso) a.toMap()],
  };

  KitchenConfig withEquipment(List<String> ids) =>
      KitchenConfig(typeCuisine: typeCuisine, zones: zones, equipement: ids, appareilsPerso: appareilsPerso);
}

class PantryItem {
  const PantryItem({required this.zone, this.quantite, this.peremption});

  final Zone zone;
  final String? quantite;

  /// Calendar day, AAAA-MM-JJ, without time zone.
  final String? peremption;

  factory PantryItem.fromMap(Map<String, dynamic> map) => PantryItem(
    zone: Zone.parse(map['zone']),
    quantite: map['quantite'] as String?,
    peremption: map['peremption'] as String?,
  );

  Map<String, Object?> toMap() => {'zone': zone.id, 'quantite': quantite, 'peremption': peremption};

  PantryItem inZone(Zone zone) => PantryItem(zone: zone, quantite: quantite, peremption: peremption);

  bool isExpired(DateTime today) => peremption != null && peremption!.compareTo(formatDay(today)) < 0;

  /// Days before the expiry date (0 = today, negative = expired), or null without a date.
  int? daysLeft(DateTime today) {
    final end = DateTime.tryParse(peremption ?? '');
    if (end == null) return null;
    return DateTime.utc(
      end.year,
      end.month,
      end.day,
    ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  }
}

/// Same window as the server's "à utiliser vite" (functions/src/score.ts).
const useSoonDays = 3;

String formatDay(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';

class Kitchen {
  const Kitchen({this.config, this.articles = const {}});

  /// Null until the kitchen has been set up.
  final KitchenConfig? config;
  final Map<String, PantryItem> articles;

  Set<Zone> get zones => (config ?? const KitchenConfig()).zones;

  /// Usable ingredients: an expired item counts as missing, like on the server.
  Set<String> available(DateTime today) => {
    for (final MapEntry(:key, :value) in articles.entries)
      if (!value.isExpired(today)) key,
  };

  /// Items still good but close to their date, soonest first.
  List<MapEntry<String, PantryItem>> useSoon(DateTime today) {
    final soon = [
      for (final entry in articles.entries)
        if (entry.value.daysLeft(today) case final days? when days >= 0 && days <= useSoonDays) entry,
    ];
    return soon..sort((a, b) => a.value.peremption!.compareTo(b.value.peremption!));
  }

  Map<String, PantryItem> inZone(Zone zone) => {
    for (final MapEntry(:key, :value) in articles.entries)
      if (value.zone.within(zones) == zone) key: value,
  };
}
