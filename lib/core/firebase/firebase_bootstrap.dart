import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import 'app_config.dart';

const functionsRegion = 'northamerica-northeast1';

FirebaseFunctions get appFunctions => FirebaseFunctions.instanceFor(region: functionsRegion);

Future<void> bootstrapFirebase(AppConfig config) async {
  await Firebase.initializeApp(options: config.options);
  if (!config.isEmulator) {
    await _activateAppCheck(config.appCheckDebugToken);
    return;
  }

  const override = String.fromEnvironment('EMULATOR_HOST');
  final host = override.isNotEmpty
      ? override
      : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost');
  // The host is already right for each case; the plugins' own mapping would turn 127.0.0.1 into 10.0.2.2,
  // which breaks a real phone reaching the Mac through `adb reverse` (EMULATOR_HOST=127.0.0.1).
  // Other ports when the default ones are taken (a second set of emulators): --dart-define=AUTH_PORT=…
  await FirebaseAuth.instance.useAuthEmulator(
    host,
    const int.fromEnvironment('AUTH_PORT', defaultValue: 9099),
    automaticHostMapping: false,
  );
  FirebaseFirestore.instance.useFirestoreEmulator(
    host,
    const int.fromEnvironment('FIRESTORE_PORT', defaultValue: 8080),
    automaticHostMapping: false,
  );
  appFunctions.useFunctionsEmulator(
    host,
    const int.fromEnvironment('FUNCTIONS_PORT', defaultValue: 5001),
    automaticHostMapping: false,
  );
}

/// Store builds prove themselves through Google or Apple; dev builds with their debug token.
Future<void> _activateAppCheck(String? debugToken) async {
  // The web needs a reCAPTCHA key, which does not exist yet: without it only the debug token works there.
  if (kIsWeb && debugToken == null) return;
  try {
    await FirebaseAppCheck.instance.activate(
      providerWeb: debugToken == null ? null : WebDebugProvider(debugToken: debugToken),
      providerAndroid: debugToken == null
          ? const AndroidPlayIntegrityProvider()
          : AndroidDebugProvider(debugToken: debugToken),
      providerApple: debugToken == null
          ? const AppleAppAttestWithDeviceCheckFallbackProvider()
          : AppleDebugProvider(debugToken: debugToken),
    );
  } on Object catch (error) {
    // Dishes and recipes are read straight from Firestore and still work; only the functions would refuse.
    debugPrint('App Check: $error');
  }
}
