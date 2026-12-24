import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The screens that explain themselves once. [id] is what the device and Analytics keep: never rename it.
enum Tip {
  home('accueil'),
  kitchen('ma_cuisine'),
  ribo('cuisiner'),
  recipe('recette');

  const Tip(this.id);

  final String id;
}

/// Remembers on the device which tips were closed, so that each one shows once.
abstract interface class TipsStore {
  Set<Tip> load();
  Future<void> save(Set<Tip> seen);
}

class DeviceTipsStore implements TipsStore {
  DeviceTipsStore._(this._prefs);

  static const _key = 'conseils_vus';
  final SharedPreferencesWithCache _prefs;

  static Future<DeviceTipsStore> open() async => DeviceTipsStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {_key})),
  );

  @override
  Set<Tip> load() {
    final ids = _prefs.getStringList(_key) ?? const [];
    return {
      for (final tip in Tip.values)
        if (ids.contains(tip.id)) tip,
    };
  }

  @override
  Future<void> save(Set<Tip> seen) => _prefs.setStringList(_key, [for (final tip in seen) tip.id]);
}

/// Kept for this run only: tests, and the fallback when the device store can't open.
class MemoryTipsStore implements TipsStore {
  MemoryTipsStore([Set<Tip> seen = const {}]) : seen = {...seen};

  Set<Tip> seen;

  @override
  Set<Tip> load() => {...seen};

  @override
  Future<void> save(Set<Tip> seen) async => this.seen = {...seen};
}

final tipsStoreProvider = Provider<TipsStore>((ref) => MemoryTipsStore());

/// The tips already closed on this device.
class TipsController extends Notifier<Set<Tip>> {
  @override
  Set<Tip> build() => ref.read(tipsStoreProvider).load();

  Future<void> close(Tip tip) => _set({...state, tip});

  /// Every tip shows again, once, on its own screen.
  Future<void> reset() => _set(const {});

  Future<void> _set(Set<Tip> seen) {
    state = seen;
    return ref.read(tipsStoreProvider).save(seen);
  }
}

final seenTipsProvider = NotifierProvider<TipsController, Set<Tip>>(TipsController.new);
