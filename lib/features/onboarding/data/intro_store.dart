import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers on the device that the presentation was seen, so that it plays once.
abstract interface class IntroStore {
  bool load();
  Future<void> save();
}

class DeviceIntroStore implements IntroStore {
  DeviceIntroStore._(this._prefs);

  static const _key = 'presentation_vue';
  final SharedPreferencesWithCache _prefs;

  static Future<DeviceIntroStore> open() async => DeviceIntroStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {_key})),
  );

  @override
  bool load() => _prefs.getBool(_key) ?? false;

  @override
  Future<void> save() => _prefs.setBool(_key, true);
}

/// Kept for this run only: tests, and the fallback when the device store can't open.
class MemoryIntroStore implements IntroStore {
  MemoryIntroStore({this.seen = false});

  bool seen;

  @override
  bool load() => seen;

  @override
  Future<void> save() async => seen = true;
}

final introStoreProvider = Provider<IntroStore>((ref) => MemoryIntroStore());

/// True once the presentation has been seen or skipped on this device.
class IntroController extends Notifier<bool> {
  @override
  bool build() => ref.read(introStoreProvider).load();

  Future<void> done() async {
    state = true;
    await ref.read(introStoreProvider).save();
  }
}

final introSeenProvider = NotifierProvider<IntroController, bool>(IntroController.new);
