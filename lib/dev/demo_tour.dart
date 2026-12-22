import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app/l10n/lang.dart';
import '../app/router.dart';
import '../core/firebase/app_config.dart';
import '../features/auth/auth_providers.dart';

/// `--dart-define=DEMO_TOUR=true`: the app signs in to the demo account and walks through the main screens
/// by itself, so that a phone nobody can drive from the Mac (an iPhone) shows the journey. Off by default, and
/// the compiler drops this code from any build without the flag.
const demoTourEnabled = bool.fromEnvironment('DEMO_TOUR');

/// Each step and how long it stays on screen, so that screenshots can be taken at a known time.
const demoTourSteps = <(String, Duration)>[
  ('/', Duration(seconds: 8)),
  ('/ma-cuisine', Duration(seconds: 10)),
  ('/ingredients', Duration(seconds: 8)),
  ('/cuisines', Duration(seconds: 6)),
  ('/plats?cuisine=senegal', Duration(seconds: 10)),
  ('/recette/yassa-poulet', Duration(seconds: 10)),
  ('/recette/yassa-poulet/cuisiner?portions=4', Duration(seconds: 10)),
  ('/plats?cuisine=quebec', Duration(seconds: 10)),
  ('/recette/crepes', Duration(seconds: 10)),
  ('/', Duration(seconds: 1)),
];

Future<void> runDemoTour(ProviderContainer container) async {
  // Never against real data: the demo account only exists on the local emulators.
  if (!demoTourEnabled || !container.read(appConfigProvider).isEmulator) return;
  await Future<void>.delayed(const Duration(seconds: 4));
  await container.read(languageProvider.notifier).choose(Lang.fr);
  await container.read(authRepositoryProvider).signIn('utilisateur@demo.test', 'demo-1234');
  final router = container.read(routerProvider);
  for (final (location, stay) in demoTourSteps) {
    debugPrint('demo_tour $location');
    await Future<void>.delayed(const Duration(seconds: 2));
    router.go(location);
    await Future<void>.delayed(stay);
  }
}
