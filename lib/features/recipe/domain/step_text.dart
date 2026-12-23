import '../../../core/lang.dart';

const _number = r'\d+\s\d+/\d+|\d+/\d+|\d+(?:[.,]\d+)?\s?[½¼¾]?|[½¼¾]';

/// An amount written in a step: « 1,5 litre », « 200 à 300 g », « 1/2 c. à thé ». Never a temperature, a time, a size,
/// nor « 50 g par personne », which is already right for any number of people.
final _amount = RegExp(
  '(?<![\\p{L}\\d.,/½¼¾]|\\d\\s)($_number)(?:(\\s?[-–]\\s?|\\s(?:à|to|ou|or)\\s)($_number))?\\s?'
  r"(litres?|[Ll]|ml|kg|g|c\. à soupe|c\. à thé|tbsp|tsp|tasses?|cups?)(?![\p{L}\d’'])"
  r'(?!\s?(?:/|par|per|a|chacun|each)\s?(?:personne|portion|convive|person|serving|assiette|plate|bol|bowl))',
  unicode: true,
);

const _parts = {'¼': 0.25, '½': 0.5, '¾': 0.75};

/// « 1 1/2 », « 1 ½ », « 1,5 » : 1.5.
double _read(String text) {
  final trimmed = text.trim();
  if (RegExp(r'^(?:(\d+)\s)?(\d+)/(\d+)$').firstMatch(trimmed) case final m?) {
    return double.parse(m[1] ?? '0') + double.parse(m[2]!) / double.parse(m[3]!);
  }
  final whole = trimmed.replaceAll(RegExp('[½¼¾]'), '').trim().replaceAll(',', '.');
  return (whole.isEmpty ? 0 : double.parse(whole)) + (_parts[trimmed.substring(trimmed.length - 1)] ?? 0);
}

/// The same step for more or fewer people. Mirrors `scaleStep` in functions/src/etapes.ts.
String scaleStep(String text, double factor, Lang lang) {
  if (factor == 1) return text;
  return text.replaceAllMapped(_amount, (m) {
    final values = [
      for (final n in [m[1], m[3]])
        if (n != null) _read(n) * factor,
    ];
    if (!values.every((v) => v.isFinite && v > 0)) return m[0]!;
    final (first, unit) = _measure(values.first, m[4]!, lang);
    if (values.length == 1) return '$first $unit';
    final (last, lastUnit) = _measure(values.last, m[4]!, lang);
    final same = unit == lastUnit || '${unit}s' == lastUnit;
    return '$first${same ? '' : ' $unit'}${m[2]}$last $lastUnit';
  });
}

/// The number, then its unit. Rounded like the list of ingredients (`formatQuantity`), so that both say the same.
(String, String) _measure(double value, String unit, Lang lang) {
  if (unit.startsWith('tasse') || unit.startsWith('cup')) {
    final one = unit.replaceFirst(RegExp(r's$'), '');
    return (_quarters(value), (one == 'tasse' ? value >= 2 : value > 1) ? '${one}s' : one);
  }
  return switch (unit) {
    'ml' || 'g' => _metric(value, unit, lang),
    'kg' => _metric(value * 1000, 'g', lang),
    _ when unit.startsWith('c.') || unit.startsWith('t') => (_quarters(value), unit),
    _ => _metric(value * 1000, 'ml', lang),
  };
}

(String, String) _metric(double value, String unit, Lang lang) {
  final step = value >= 100 ? 10 : (value >= 20 ? 5 : 1);
  final rounded = (value / step).round() * step;
  if (rounded < 1000) return ('${rounded == 0 ? 1 : rounded}', unit);
  final big = (rounded / 10).round() / 100;
  final number = (big == big.roundToDouble() ? '${big.toInt()}' : '$big').replaceAll('.', lang == Lang.fr ? ',' : '.');
  return (number, unit == 'g' ? 'kg' : 'litre${(lang == Lang.fr ? big >= 2 : big != 1) ? 's' : ''}');
}

String _quarters(double value) {
  final quarters = (value * 4).round().clamp(1, 1 << 30);
  return [
    if (quarters >= 4) '${quarters ~/ 4}',
    if (quarters % 4 > 0) const ['', '¼', '½', '¾'][quarters % 4],
  ].join(' ');
}

/// What a voice should say: « c. à soupe » and « 74 °C » are written for the eyes.
String spokenStep(String text, Lang lang) {
  // « 1 c. », « ½ c. » : one spoon. « 1 ½ » and « 2 » : several in English, from two in French.
  String spoons(
    String text,
    String short,
    String one,
    String many,
  ) => text.replaceAllMapped(RegExp('((?:\\d[\\d.,]*)?\\s?[½¼¾]?)\\s?${RegExp.escape(short)}(?![a-z])'), (m) {
    final amount = m[1]!.trim();
    final value = amount.isEmpty ? 1.0 : _read(amount);
    return '${m[1]!.trimRight()}${amount.isEmpty ? '' : ' '}${(lang == Lang.fr ? value >= 2 : value > 1) ? many : one}';
  });
  var said = spoons(text, 'c. à', 'cuillère à', 'cuillères à');
  said = spoons(said, 'tbsp', 'tablespoon', 'tablespoons');
  said = spoons(said, 'tsp', 'teaspoon', 'teaspoons');
  return said
      .replaceAll(RegExp(r'(?<=\d)\s?ml\b'), lang.t(' millilitres', ' millilitres'))
      .replaceAll(RegExp(r'(?<=\d)\s?kg\b'), lang.t(' kilos', ' kilos'))
      .replaceAll(RegExp(r'(?<=\d)\s?g\b'), lang.t(' grammes', ' grams'))
      .replaceAll(RegExp(r'(?<=\d)\s?cm\b'), lang.t(' centimètres', ' centimetres'))
      .replaceAll(RegExp(r'(?<=\d)\s?L\b'), lang.t(' litres', ' litres'))
      .replaceAll(RegExp(r'\s?°C'), lang.t(' degrés', ' degrees Celsius'))
      .replaceAll(RegExp(r'\s?°F'), lang.t(' degrés Fahrenheit', ' degrees Fahrenheit'));
}
