import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app_config.dart';

/// Lets Guy hide the photo from the console if the vision disappoints. The checklist always works.
final photoEnabledProvider = Provider<bool>((ref) => true);

/// Lets Guy switch off the questions to the agent during cooking (cost, or answers to review). Cook mode works without.
final agentEnabledProvider = Provider<bool>((ref) => true);

typedef Flags = ({bool photo, bool agent});

Future<Flags> loadFlags(AppConfig config) async {
  const all = (photo: true, agent: true);
  if (config.isEmulator) return all;
  final remote = FirebaseRemoteConfig.instance;
  try {
    await remote.setDefaults(const {'photo_active': true, 'agent_actif': true});
    // Last known values now, fresh ones for the next start: never delay the launch.
    await remote.activate();
    // The server enforces the agent switch too (config/app.agentActif): a stale value here only shows a button.
    remote.fetch().catchError((Object error) => debugPrint('[remote config] fetch $error')).ignore();
    return (photo: remote.getBool('photo_active'), agent: remote.getBool('agent_actif'));
  } catch (error) {
    debugPrint('[remote config] $error');
    return all;
  }
}
