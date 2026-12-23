import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Keeps the dish being cooked on the device: it must come back even without a network.
abstract interface class CookingStore {
  String? load();
  Future<void> save(String? text);
}

class DeviceCookingStore implements CookingStore {
  DeviceCookingStore._(this._prefs);

  static const _key = 'cuisson_en_cours';
  final SharedPreferencesWithCache _prefs;

  static Future<DeviceCookingStore> open() async => DeviceCookingStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {_key})),
  );

  @override
  String? load() => _prefs.getString(_key);

  @override
  Future<void> save(String? text) => text == null ? _prefs.remove(_key) : _prefs.setString(_key, text);
}

/// Kept for this run only: tests, and the fallback when the device store can't open.
class MemoryCookingStore implements CookingStore {
  MemoryCookingStore([this.text]);

  String? text;

  @override
  String? load() => text;

  @override
  Future<void> save(String? text) async => this.text = text;
}

final cookingStoreProvider = Provider<CookingStore>((ref) => MemoryCookingStore());
