import '../../../core/json.dart';

class Cuisine {
  const Cuisine({required this.id, required this.nom, this.drapeau = '', this.actif = true});

  final String id;
  final String nom;
  final String drapeau;
  final bool actif;

  factory Cuisine.fromMap(String id, Map<String, dynamic> map) => Cuisine(
    id: id,
    nom: readString(map['nom'], id),
    drapeau: readString(map['drapeau']),
    // No resource person, no cuisine.
    actif: map['actif'] == true && readStrings(map['ressourcesIds']).isNotEmpty,
  );
}
