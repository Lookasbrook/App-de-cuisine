import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'dev/demo_tour.dart';
import 'app/l10n/lang.dart';
import 'features/cook_mode/data/cooking_store.dart';
import 'features/ingredients/ui/ingredient_image.dart';
import 'features/onboarding/data/intro_store.dart';
import 'features/onboarding/data/tips_store.dart';
import 'core/analytics/analytics.dart';
import 'core/firebase/app_config.dart';
import 'core/firebase/crash_reporter.dart';
import 'core/firebase/feature_flags.dart';
import 'core/firebase/firebase_bootstrap.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  await bootstrapFirebase(config);
  final reporter = await createCrashReporter(config);
  installErrorHandlers(reporter);
  final flags = await loadFlags(config);
  final ingredientImages = await loadIngredientImages();
  LanguageStore languages;
  try {
    languages = await DeviceLanguageStore.open();
  } on Object catch (error, stack) {
    // The app still works: the language screen just comes back next launch.
    await reporter.record(error, stack);
    languages = MemoryLanguageStore();
  }
  IntroStore intro;
  try {
    intro = await DeviceIntroStore.open();
  } on Object catch (error, stack) {
    // The presentation just plays again.
    await reporter.record(error, stack);
    intro = MemoryIntroStore();
  }
  TipsStore tips;
  try {
    tips = await DeviceTipsStore.open();
  } on Object catch (error, stack) {
    // The tips just show again.
    await reporter.record(error, stack);
    tips = MemoryTipsStore();
  }
  CookingStore cooking;
  try {
    cooking = await DeviceCookingStore.open();
  } on Object catch (error, stack) {
    // Cooking works; only « resume » is lost when the app closes.
    await reporter.record(error, stack);
    cooking = MemoryCookingStore();
  }
  final container = ProviderContainer(
    // Screens show their own error with a retry button.
    retry: (_, _) => null,
    overrides: [
      appConfigProvider.overrideWithValue(config),
      photoEnabledProvider.overrideWithValue(flags.photo),
      agentEnabledProvider.overrideWithValue(flags.agent),
      crashReporterProvider.overrideWithValue(reporter),
      languageStoreProvider.overrideWithValue(languages),
      cookingStoreProvider.overrideWithValue(cooking),
      introStoreProvider.overrideWithValue(intro),
      tipsStoreProvider.overrideWithValue(tips),
      ingredientImagesProvider.overrideWithValue(ingredientImages),
      analyticsProvider.overrideWithValue(config.isEmulator ? LogAnalytics() : FirebaseAppAnalytics()),
    ],
  );
  runApp(UncontrolledProviderScope(container: container, child: const App()));
  if (demoTourEnabled) unawaited(runDemoTour(container));
}
