import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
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
  final photoEnabled = await loadPhotoEnabled(config);
  runApp(
    ProviderScope(
      // Screens show their own error with a retry button.
      retry: (_, _) => null,
      overrides: [
        appConfigProvider.overrideWithValue(config),
        photoEnabledProvider.overrideWithValue(photoEnabled),
        crashReporterProvider.overrideWithValue(reporter),
        analyticsProvider.overrideWithValue(config.isEmulator ? LogAnalytics() : FirebaseAppAnalytics()),
      ],
      child: const App(),
    ),
  );
}
