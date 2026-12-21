class Roles {
  const Roles({this.admin = false, this.ressource = const []});

  final bool admin;

  /// Ids of the cuisines this account manages.
  final List<String> ressource;

  bool get canOpenRessource => admin || ressource.isNotEmpty;

  factory Roles.fromMap(Object? value) {
    if (value is! Map) return const Roles();
    final list = value['ressource'];
    return Roles(admin: value['admin'] == true, ressource: list is List ? list.whereType<String>().toList() : const []);
  }
}

class Profile {
  const Profile({this.nom = '', this.roles = const Roles()});

  final String nom;
  final Roles roles;
}

sealed class Session {
  const Session();
}

/// The account or its roles are not known yet.
class SessionLoading extends Session {
  const SessionLoading();
}

class SignedOut extends Session {
  const SignedOut();
}

class SignedIn extends Session {
  const SignedIn(this.uid, this.profile);

  final String uid;
  final Profile profile;
}
