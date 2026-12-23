import '../../../core/lang.dart';

/// An amount written in a step: « 1,5 litre », « 200 ml », « 4 c. à soupe ». Never a temperature, a time or a size.
final _amount = RegExp(
  r'(?<![\p{L}\d.,]|\d\s)(\d+(?:[.,]\d+)?)\s?(litres?|L|ml|kg|g|c\. à soupe|c\. à thé|tbsp|tsp)(?![\p{L}\d])',
  unicode: true,
);

/// The same step for more or fewer people. Mirrors `scaleStep` in functions/src/etapes.ts.
String scaleStep(String text, double factor, Lang lang) {
  if (factor == 1) return text;
  return text.replaceAllMapped(_amount, (m) {
    final value = double.parse(m[1]!.replaceAll(',', '.')) * factor;
    return switch (m[2]!) {
      'ml' => _measure(value, 'ml', lang),
      'g' => _measure(value, 'g', lang),
      'kg' => _measure(value * 1000, 'g', lang),
      final spoon when spoon.startsWith('c.') || spoon.startsWith('t') => '${_quarters(value)} $spoon',
      _ => _measure(value * 1000, 'ml', lang),
    };
  });
}

String _measure(double value, String unit, Lang lang) {
  if (value < 1000) {
    final step = value >= 100 ? 10 : (value >= 20 ? 5 : 1);
    final rounded = (value / step).round() * step;
    if (rounded < 1000) return '${rounded == 0 ? 1 : rounded} $unit';
  }
  final big = (value / 100).round() / 10;
  final number = (big == big.roundToDouble() ? '${big.toInt()}' : '$big').replaceAll('.', lang == Lang.fr ? ',' : '.');
  if (unit == 'g') return '$number kg';
  final plural = lang == Lang.fr ? big >= 2 : big != 1;
  return '$number litre${plural ? 's' : ''}';
}

String _quarters(double value) {
  final quarters = (value * 4).round().clamp(1, 1 << 30);
  return [
    if (quarters >= 4) '${quarters ~/ 4}',
    if (quarters % 4 > 0) const ['', '¼', '½', '¾'][quarters % 4],
  ].join(' ');
}

/// What a voice should say: « c. à soupe » and « 74 °C » are written for the eyes.
String spokenStep(String text, Lang lang) => text
    .replaceAll('c. à', 'cuillères à')
    .replaceAll(RegExp(r'\btbsp\b'), 'tablespoons')
    .replaceAll(RegExp(r'\btsp\b'), 'teaspoons')
    .replaceAll(RegExp(r'\bml\b'), lang.t('millilitres', 'millilitres'))
    .replaceAll(RegExp(r'\s?°C'), lang.t(' degrés', ' degrees Celsius'))
    .replaceAll(RegExp(r'\s?°F'), lang.t(' Fahrenheit', ' Fahrenheit'));
