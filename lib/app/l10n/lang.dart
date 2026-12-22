import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/lang.dart';

export '../../core/lang.dart';

extension LangLocale on Lang {
  Locale get locale => Locale(code, 'CA');
}

/// Where the choice is kept between launches.
abstract interface class LanguageStore {
  Lang? load();
  Future<void> save(Lang lang);
}

/// Kept on the device, so the language screen shows only on the first launch.
class DeviceLanguageStore implements LanguageStore {
  DeviceLanguageStore._(this._prefs);

  static const _key = 'langue';
  final SharedPreferencesWithCache _prefs;

  /// Reads the stored choice once at startup; later reads come from the cache.
  static Future<DeviceLanguageStore> open() async => DeviceLanguageStore._(
    await SharedPreferencesWithCache.create(cacheOptions: const SharedPreferencesWithCacheOptions(allowList: {_key})),
  );

  @override
  Lang? load() => Lang.fromCode(_prefs.getString(_key));

  @override
  Future<void> save(Lang lang) => _prefs.setString(_key, lang.code);
}

/// Kept for this run only: tests, and the fallback when the device store can't open.
class MemoryLanguageStore implements LanguageStore {
  Lang? _lang;

  @override
  Lang? load() => _lang;

  @override
  Future<void> save(Lang lang) async => _lang = lang;

  /// For tests: start as if this language had been chosen.
  void preset(Lang? lang) => _lang = lang;
}

final languageStoreProvider = Provider<LanguageStore>((ref) => MemoryLanguageStore());

/// The chosen language; null until the person picks one on the first screen.
class LanguageController extends Notifier<Lang?> {
  @override
  Lang? build() => ref.read(languageStoreProvider).load();

  Future<void> choose(Lang lang) async {
    state = lang;
    await ref.read(languageStoreProvider).save(lang);
  }
}

final languageProvider = NotifierProvider<LanguageController, Lang?>(LanguageController.new);

/// Gives widgets the language without a ref: `context.lang`, `context.t('Bonjour', 'Hello')`.
class LangScope extends InheritedWidget {
  const LangScope({super.key, required this.lang, required super.child});

  final Lang lang;

  @override
  bool updateShouldNotify(LangScope old) => old.lang != lang;
}

extension LangContext on BuildContext {
  Lang get lang => dependOnInheritedWidgetOfExactType<LangScope>()?.lang ?? Lang.fr;

  /// The French text and its English translation side by side, so a translator sees both.
  String t(String fr, String en) => lang == Lang.en ? en : fr;
}
