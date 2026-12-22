import '../features/auth/domain/session.dart';

/// Decides where a session may go. Comfort only: the security rules protect the data.
String? guard(Session session, Uri uri, {bool languageChosen = true}) {
  final path = uri.path;
  final waiting = path == '/chargement' || path == '/connexion' || path == '/langue';
  final wanted = waiting ? _safeTarget(uri.queryParameters['de']) : uri.toString();
  String withTarget(String page) => Uri(path: page, queryParameters: wanted == '/' ? null : {'de': wanted}).toString();

  // The language comes first: every following screen speaks it.
  if (!languageChosen) return path == '/langue' ? null : withTarget('/langue');
  if (path == '/langue') return session is SignedIn ? wanted : withTarget('/connexion');
  switch (session) {
    case SessionLoading():
      return path == '/chargement' ? null : withTarget('/chargement');
    case SignedOut():
      return path == '/connexion' ? null : withTarget('/connexion');
    case SignedIn(:final profile):
      // A new account first tells Ribo how it eats (once; « Plus tard » counts). The web desk of cooks skips it.
      final desk =
          _isUnder(wanted, '/ressource') ||
          _isUnder(wanted, '/admin') ||
          _isUnder(path, '/ressource') ||
          _isUnder(path, '/admin');
      if (profile.needsWelcome && !desk) return path == '/bienvenue' ? null : '/bienvenue';
      // Once done, only on purpose: from the profile, to answer again.
      if (path == '/bienvenue') return uri.queryParameters['refaire'] == '1' ? null : '/';
      if (waiting) return wanted;
      if (_isUnder(path, '/admin') && !profile.roles.admin) return '/';
      if (_isUnder(path, '/ressource') && !profile.roles.canOpenRessource) return '/';
      return null;
  }
}

bool _isUnder(String path, String root) => path == root || path.startsWith('$root/');

/// Only paths of this app: a link must not send the user elsewhere after signing in.
String _safeTarget(String? target) {
  final uri = Uri.tryParse(target ?? '');
  final valid = uri != null && !uri.hasScheme && !uri.hasAuthority && uri.path.startsWith('/');
  return valid && !const {'/chargement', '/connexion', '/langue'}.contains(uri.path) ? target! : '/';
}
