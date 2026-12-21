import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_config.dart';

abstract interface class CrashReporter {
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false});

  /// Crashes the app on purpose, to check the console (dev builds only).
  void testCrash();
}

class CrashlyticsReporter implements CrashReporter {
  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false}) =>
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: fatal);

  @override
  void testCrash() => FirebaseCrashlytics.instance.crash();
}

/// Web has no Crashlytics, and the emulators have no crash service.
class LogCrashReporter implements CrashReporter {
  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false}) async =>
      debugPrint('[crash fatal=$fatal] $error\n${stack ?? ''}');

  @override
  void testCrash() => debugPrint('[crash] plantage de test');
}

Future<CrashReporter> createCrashReporter(AppConfig config) async {
  if (kIsWeb) return LogCrashReporter();
  await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!config.isEmulator);
  return config.isEmulator ? LogCrashReporter() : CrashlyticsReporter();
}

void installErrorHandlers(CrashReporter reporter) {
  final previous = FlutterError.onError;
  FlutterError.onError = (details) {
    previous?.call(details);
    reporter.record(details.exception, details.stack, fatal: true);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    reporter.record(error, stack, fatal: true);
    return true;
  };
}

final crashReporterProvider = Provider<CrashReporter>((ref) => LogCrashReporter());
final appConfigProvider = Provider<AppConfig>((ref) => AppConfig.fromEnvironment());
