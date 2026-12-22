import '../../../core/json.dart';
import '../../../core/lang.dart';

class Cuisine {
  const Cuisine({required this.id, required this.nom, this.drapeau = '', this.actif = true, this.photo, this.nomEn});

  final String id;
  final String nom;
  final String? nomEn;
  final String drapeau;

  String nomIn(Lang lang) => lang == Lang.en ? (nomEn ?? nom) : nom;
  final bool actif;

  /// A picture of the cuisine's market or table, shown on its card.
  final String? photo;

  factory Cuisine.fromMap(String id, Map<String, dynamic> map) => Cuisine(
    id: id,
    nom: readString(map['nom'], id),
    drapeau: readString(map['drapeau']),
    // No resource person, no cuisine.
    actif: map['actif'] == true && readStrings(map['ressourcesIds']).isNotEmpty,
    photo: map['photo'] is String ? map['photo'] as String : null,
    nomEn: map['nom_en'] is String ? map['nom_en'] as String : null,
  );
}
