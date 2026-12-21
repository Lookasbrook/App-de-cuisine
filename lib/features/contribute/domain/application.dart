import '../../../core/json.dart';

enum ApplicationStatus {
  pending('nouvelle'),
  accepted('acceptee'),
  refused('refusee');

  const ApplicationStatus(this.id);
  final String id;
}

/// An offer to bring the recipes of a country.
class Application {
  const Application({
    required this.nom,
    required this.pays,
    required this.cuisine,
    required this.exempleDePlat,
    this.uid = '',
    this.status = ApplicationStatus.pending,
  });

  final String uid;
  final String nom;
  final String pays;
  final String cuisine;
  final String exempleDePlat;
  final ApplicationStatus status;

  factory Application.fromMap(String uid, Map<String, dynamic> map) => Application(
    uid: uid,
    nom: readString(map['nom']),
    pays: readString(map['pays']),
    cuisine: readString(map['cuisine']),
    exempleDePlat: readString(map['exempleDePlat']),
    status: readEnum(ApplicationStatus.values, (s) => s.id, map['statut'], ApplicationStatus.pending),
  );

  Map<String, Object> toMap() => {'nom': nom, 'pays': pays, 'cuisine': cuisine, 'exempleDePlat': exempleDePlat};
}

/// Where an accepted person will work: an existing cuisine, or a new one.
sealed class CuisineTarget {
  const CuisineTarget();
}

class ExistingCuisine extends CuisineTarget {
  const ExistingCuisine(this.id);
  final String id;
}

class NewCuisine extends CuisineTarget {
  const NewCuisine({required this.nom, required this.pays, required this.drapeau});
  final String nom;
  final String pays;
  final String drapeau;
}
