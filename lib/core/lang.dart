/// The two languages of the app. French is the launch language (Québec); English is chosen at first launch.
enum Lang {
  fr('fr', 'Français'),
  en('en', 'English');

  const Lang(this.code, this.name);

  final String code;

  /// Written in its own language, as language pickers do.
  final String name;

  static Lang? fromCode(String? code) => values.where((l) => l.code == code).firstOrNull;
}

/// Straight apostrophes typed on a keyboard, shown as printed ones.
String typeset(String text) => text.replaceAll("'", '’');

extension LangText on Lang {
  /// The French text and its English translation side by side, so a translator sees both.
  String t(String fr, String en) => this == Lang.en ? en : fr;
}
