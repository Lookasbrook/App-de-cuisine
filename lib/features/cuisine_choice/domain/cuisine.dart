import '../../../core/json.dart';

class Cuisine {
  const Cuisine({required this.id, required this.nom, this.drapeau = '', this.actif = true, this.photo});

  final String id;
  final String nom;
  final String drapeau;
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
  );
}
