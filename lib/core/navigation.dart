import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';

extension FromHome on BuildContext {
  /// Forgets the finished screens but keeps the home underneath, so that "back" works.
  void goFromHome(String location) {
    final router = GoRouter.of(this)..go('/');
    router.push(location);
  }
}
