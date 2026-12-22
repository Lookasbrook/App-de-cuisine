import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

/// The bottom tabs: reached with `go`, never pushed on top of another screen.
const tabRoots = ['/', '/explorer', '/ma-cuisine', '/courses', '/profil'];

extension FromHome on BuildContext {
  /// Forgets the finished screens but keeps the home underneath, so that "back" works.
  /// A tab is its own root: going there is enough.
  void goFromHome(String location) {
    final router = GoRouter.of(this);
    if (tabRoots.contains(Uri.parse(location).path)) return router.go(location);
    router
      ..go('/')
      ..push(location);
  }
}
