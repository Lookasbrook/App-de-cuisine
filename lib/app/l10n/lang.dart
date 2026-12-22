import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

/// Kept for this run only, until a device store is added (see JOURNAL: `shared_preferences` awaits Guy).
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
