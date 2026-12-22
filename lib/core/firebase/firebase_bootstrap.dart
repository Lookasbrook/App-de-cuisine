import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';

import 'app_config.dart';

const functionsRegion = 'northamerica-northeast1';

FirebaseFunctions get appFunctions => FirebaseFunctions.instanceFor(region: functionsRegion);

Future<void> bootstrapFirebase(AppConfig config) async {
  await Firebase.initializeApp(options: config.options);
  if (!config.isEmulator) return;

  const override = String.fromEnvironment('EMULATOR_HOST');
  final host = override.isNotEmpty
      ? override
      : (!kIsWeb && defaultTargetPlatform == TargetPlatform.android ? '10.0.2.2' : 'localhost');
  // The host is already right for each case; the plugins' own mapping would turn 127.0.0.1 into 10.0.2.2,
  // which breaks a real phone reaching the Mac through `adb reverse` (EMULATOR_HOST=127.0.0.1).
  await FirebaseAuth.instance.useAuthEmulator(host, 9099, automaticHostMapping: false);
  FirebaseFirestore.instance.useFirestoreEmulator(host, 8080, automaticHostMapping: false);
  await FirebaseStorage.instance.useStorageEmulator(host, 9199, automaticHostMapping: false);
  appFunctions.useFunctionsEmulator(host, 5001, automaticHostMapping: false);
}
