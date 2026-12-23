import '../../../core/json.dart';
import '../../../core/lang.dart';

/// The 54 African countries, by ISO code.
const _african = {
  'DZ', 'AO', 'BJ', 'BW', 'BF', 'BI', 'CV', 'CM', 'CF', 'TD', 'KM', 'CG', 'CD', 'CI', 'DJ', 'EG', 'GQ', 'ER', //
  'SZ', 'ET', 'GA', 'GM', 'GH', 'GN', 'GW', 'KE', 'LS', 'LR', 'LY', 'MG', 'MW', 'ML', 'MR', 'MU', 'MA', 'MZ', //
  'NA', 'NE', 'NG', 'RW', 'ST', 'SN', 'SC', 'SL', 'SO', 'ZA', 'SS', 'SD', 'TZ', 'TG', 'TN', 'UG', 'ZM', 'ZW',
};

class Cuisine {
  const Cuisine({
    required this.id,
    required this.nom,
    this.drapeau = '',
    this.actif = true,
    this.photo,
    this.nomEn,
    this.specialites = const [],
  });

  final String id;
  final String nom;
  final String? nomEn;
  final String drapeau;

  String nomIn(Lang lang) => lang == Lang.en ? (nomEn ?? nom) : nom;

  /// Whether the flag is that of an African country: a country added later counts at once.
  bool get isAfrican {
    // A flag emoji is its country's two-letter code, written with "regional indicator" letters.
    const first = 0x1F1E6;
    final letters = drapeau.runes.where((r) => r >= first && r < first + 26).toList();
    return letters.length == 2 && _african.contains(String.fromCharCodes([for (final r in letters) r - first + 0x41]));
  }

  final bool actif;

  /// A picture of the cuisine's market or table, shown on its card.
  final String? photo;

  /// The dishes this cuisine is known for, best known first, with or without a recipe.
  final List<Specialty> specialites;

  factory Cuisine.fromMap(String id, Map<String, dynamic> map) => Cuisine(
    id: id,
    nom: readString(map['nom'], id),
    drapeau: readString(map['drapeau']),
    // No resource person, no cuisine.
    actif: map['actif'] == true && readStrings(map['ressourcesIds']).isNotEmpty,
    photo: map['photo'] is String ? map['photo'] as String : null,
    nomEn: map['nom_en'] is String ? map['nom_en'] as String : null,
    specialites: [for (final s in readMaps(map['specialites'])) Specialty.fromMap(s)],
  );
}

/// A dish people know a cuisine for: a name, a picture and one sentence, never a recipe.
/// [recetteId] points to its recipe card, readable only once a cook has validated it.
class Specialty {
  const Specialty({
    required this.id,
    required this.nom,
    this.nomEn,
    this.ligne = '',
    this.ligneEn,
    this.photo,
    this.chaud = true,
    this.recetteId,
    this.envie = '',
    this.envieEn,
  });

  final String id;
  final String nom;
  final String? nomEn;
  final String ligne;
  final String? ligneEn;
  final String? photo;

  /// Served hot: its picture steams.
  final bool chaud;
  final String? recetteId;

  /// What makes the mouth water: a sentence about taste, smell and sound. Never an instruction.
  final String envie;
  final String? envieEn;

  String nomIn(Lang lang) => lang == Lang.en ? (nomEn ?? nom) : nom;
  String ligneIn(Lang lang) => lang == Lang.en ? (ligneEn ?? ligne) : ligne;

  /// Falls back to the plain description.
  String envieIn(Lang lang) => switch (lang == Lang.en ? (envieEn ?? envie) : envie) {
    '' => ligneIn(lang),
    final text => text,
  };

  factory Specialty.fromMap(Map<String, dynamic> map) => Specialty(
    id: readString(map['id']),
    nom: readString(map['nom']),
    nomEn: map['nom_en'] is String ? map['nom_en'] as String : null,
    ligne: readString(map['ligne']),
    ligneEn: map['ligne_en'] is String ? map['ligne_en'] as String : null,
    photo: map['photo'] is String ? map['photo'] as String : null,
    chaud: map['chaud'] != false,
    recetteId: map['recetteId'] is String ? map['recetteId'] as String : null,
    envie: readString(map['envie']),
    envieEn: map['envie_en'] is String ? map['envie_en'] as String : null,
  );
}
