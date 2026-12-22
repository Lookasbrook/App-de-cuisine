import '../features/auth/domain/session.dart';

/// Decides where a session may go. Comfort only: the security rules protect the data.
String? guard(Session session, Uri uri, {bool languageChosen = true, bool introSeen = true}) {
  final path = uri.path;
  // The presentation can be watched again from the profile.
  final replay = path == '/decouvrir' && uri.queryParameters['revoir'] == '1';
  final waiting =
      path == '/chargement' ||
      path == '/connexion' ||
      path == '/creer-compte' ||
      path == '/langue' ||
      (path == '/decouvrir' && !replay);
  final wanted = waiting ? _safeTarget(uri.queryParameters['de']) : uri.toString();
  String withTarget(String page) => Uri(path: page, queryParameters: wanted == '/' ? null : {'de': wanted}).toString();

  // The language comes first: every following screen speaks it.
  if (!languageChosen) return path == '/langue' ? null : withTarget('/langue');
  if (path == '/langue') return session is SignedIn ? wanted : withTarget('/connexion');
  switch (session) {
    case SessionLoading():
      // Creating an account: the page keeps its own progress until the profile is there.
      return path == '/chargement' || path == '/creer-compte' ? null : withTarget('/chargement');
    case SignedOut():
      // The web desk of cooks goes straight to signing in.
      final page = introSeen || _isDesk(wanted) ? '/connexion' : '/decouvrir';
      if (path == '/creer-compte' && page == '/connexion') return null;
      return path == page ? null : withTarget(page);
    case SignedIn(:final profile):
      // A new account first says how it eats (once; « Plus tard » counts). The web desk of cooks skips it.
      final desk = _isDesk(wanted) || _isDesk(path);
      if (profile.needsWelcome && !desk) return path == '/bienvenue' ? null : '/bienvenue';
      // Once done, only on purpose: from the profile, to answer again.
      if (path == '/bienvenue') return uri.queryParameters['refaire'] == '1' ? null : '/';
      if (waiting) return wanted;
      if (_isUnder(path, '/admin') && !profile.roles.admin) return '/';
      if (_isUnder(path, '/ressource') && !profile.roles.canOpenRessource) return '/';
      return null;
  }
}

bool _isDesk(String path) => _isUnder(path, '/ressource') || _isUnder(path, '/admin');

bool _isUnder(String path, String root) => path == root || path.startsWith('$root/');

/// Only paths of this app: a link must not send the user elsewhere after signing in.
String _safeTarget(String? target) {
  final uri = Uri.tryParse(target ?? '');
  final valid = uri != null && !uri.hasScheme && !uri.hasAuthority && uri.path.startsWith('/');
  return valid && !const {'/chargement', '/connexion', '/creer-compte', '/langue', '/decouvrir'}.contains(uri.path)
      ? target!
      : '/';
}
