import 'package:app_cuisine/app/guard.dart';
import 'package:app_cuisine/features/auth/domain/session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const user = SignedIn('u', Profile());
  const cook = SignedIn('r', Profile(roles: Roles(ressource: ['senegal'])));
  const admin = SignedIn('a', Profile(roles: Roles(admin: true)));
  String? go(Session session, String location) => guard(session, Uri.parse(location));

  test("un compte sans rôle ressource n'ouvre pas /ressource", () {
    for (final path in ['/ressource', '/ressource/recette/x', '/ressource/signalements', '/admin']) {
      expect(go(user, path), '/', reason: path);
    }
  });

  test('la ressource vit dans /ressource (jamais l’app grand public) ; l’admin ouvre tout', () {
    expect(go(cook, '/'), '/ressource');
    expect(go(cook, '/explorer'), '/ressource');
    expect(go(cook, '/ma-cuisine'), '/ressource');
    expect(go(cook, '/admin'), '/ressource');
    expect(go(cook, '/ressource'), isNull);
    expect(go(cook, '/ressource/recette/x'), isNull);
    expect(go(cook, '/profil'), isNull);
    expect(go(cook, '/credits'), isNull);
    expect(go(admin, '/'), isNull);
    expect(go(admin, '/ressource'), isNull);
    expect(go(admin, '/admin'), isNull);
  });

  test('une nouvelle cuisinière saute le questionnaire d’accueil et arrive dans /ressource', () {
    const freshCook = SignedIn('rc', Profile(needsWelcome: true, roles: Roles(ressource: ['burkina'])));
    expect(go(freshCook, '/'), '/ressource');
    expect(go(freshCook, '/connexion'), '/ressource');
    expect(go(freshCook, '/bienvenue'), '/ressource');
    expect(go(freshCook, '/ressource'), isNull);
  });

  test('premier lancement : la langue d’abord, puis la connexion, puis la page voulue', () {
    String? first(Session session, String location) => guard(session, Uri.parse(location), languageChosen: false);
    expect(first(const SignedOut(), '/'), '/langue');
    expect(first(const SessionLoading(), '/plats?cuisine=senegal'), '/langue?de=%2Fplats%3Fcuisine%3Dsenegal');
    expect(first(user, '/langue'), isNull);
    expect(go(const SignedOut(), '/langue?de=%2Fplats'), '/connexion?de=%2Fplats');
    expect(go(user, '/langue?de=%2Fplats'), '/plats');
    expect(go(user, '/connexion?de=%2Flangue'), '/');
  });

  test('présentation : une fois, avant la connexion ; jamais pour le bureau des cuisinières', () {
    String? first(Session session, String location) => guard(session, Uri.parse(location), introSeen: false);
    expect(first(const SignedOut(), '/plats'), '/decouvrir?de=%2Fplats');
    expect(first(const SignedOut(), '/connexion?de=%2Fplats'), '/decouvrir?de=%2Fplats');
    expect(first(const SignedOut(), '/decouvrir'), isNull);
    expect(first(const SignedOut(), '/ressource'), '/connexion?de=%2Fressource');
    expect(go(const SignedOut(), '/decouvrir?de=%2Fplats'), '/connexion?de=%2Fplats');
    expect(go(user, '/decouvrir'), '/');
    expect(go(user, '/decouvrir?revoir=1'), isNull);
  });

  test('langue choisie : droit à la présentation, sans passer par la connexion', () {
    String? first(Session session, String location) => guard(session, Uri.parse(location), introSeen: false);
    expect(first(const SignedOut(), '/langue?de=%2Fplats'), '/decouvrir?de=%2Fplats');
    expect(go(const SessionLoading(), '/langue?de=%2Fplats'), '/chargement?de=%2Fplats');
  });

  test('nouveau compte : les questions, puis la page voulue au départ', () {
    const fresh = SignedIn('n', Profile(needsWelcome: true));
    expect(go(fresh, '/recette/yassa?portions=4'), '/bienvenue?de=%2Frecette%2Fyassa%3Fportions%3D4');
    expect(go(fresh, '/connexion?de=%2Frecette%2Fyassa'), '/bienvenue?de=%2Frecette%2Fyassa');
    expect(go(fresh, '/'), '/bienvenue');
    expect(go(fresh, '/bienvenue?de=%2Frecette%2Fyassa'), isNull);
    expect(go(user, '/bienvenue?de=%2Frecette%2Fyassa'), '/recette/yassa');
    expect(go(user, '/bienvenue'), '/');
    expect(go(user, '/bienvenue?refaire=1'), isNull);
    expect(go(user, '/bienvenue?de=https%3A%2F%2Fpirate.test'), '/');
    expect(go(user, '/bienvenue?de=%2Fbienvenue'), '/');
    expect(go(fresh, '/ressource'), '/', reason: 'le bureau reste fermé sans le rôle');
  });

  test('un visiteur va à la connexion, puis revient où il voulait', () {
    expect(go(const SignedOut(), '/plats?cuisine=senegal'), '/connexion?de=%2Fplats%3Fcuisine%3Dsenegal');
    expect(go(user, '/connexion?de=%2Fplats%3Fcuisine%3Dsenegal'), '/plats?cuisine=senegal');
    expect(go(const SignedOut(), '/connexion'), isNull);
    expect(go(user, '/connexion'), '/');
  });

  test('pendant le chargement des rôles, rien de protégé ne s’affiche', () {
    expect(go(const SessionLoading(), '/ressource'), '/chargement?de=%2Fressource');
    expect(go(const SessionLoading(), '/chargement?de=%2Fressource'), isNull);
    expect(go(cook, '/chargement?de=%2Fressource'), '/ressource');
  });

  test('refuse une destination hors de l’app', () {
    for (final target in ['https://pirate.test', '//pirate.test/x', 'pirate', '/connexion', '/chargement']) {
      expect(
        go(user, Uri(path: '/connexion', queryParameters: {'de': target}).toString()),
        '/',
        reason: target,
      );
    }
  });

  test('des rôles mal formés ne donnent aucun droit', () {
    for (final value in [
      null,
      'admin',
      {'admin': 'true'},
      {'ressource': 'senegal'},
    ]) {
      final roles = Roles.fromMap(value);
      expect(roles.admin, isFalse);
      expect(roles.canOpenRessource, isFalse);
    }
  });
}
