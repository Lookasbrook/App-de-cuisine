import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_config.dart';

/// Lets Guy hide the photo from the console if the vision disappoints. The checklist always works.
final photoEnabledProvider = Provider<bool>((ref) => true);

Future<bool> loadPhotoEnabled(AppConfig config) async {
  if (config.isEmulator) return true;
  final remote = FirebaseRemoteConfig.instance;
  try {
    await remote.setDefaults(const {'photo_active': true});
    // Last known values now, fresh ones for the next start: never delay the launch.
    await remote.activate();
    remote.fetch().ignore();
    return remote.getBool('photo_active');
  } catch (error) {
    debugPrint('[remote config] $error');
    return true;
  }
}
