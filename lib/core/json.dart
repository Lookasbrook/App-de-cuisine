/// Tolerant readers for Firestore data: a bad field must not crash a screen.
String readString(Object? value, [String fallback = '']) => value is String ? value : fallback;
int readInt(Object? value, [int fallback = 0]) => value is num ? value.toInt() : fallback;
List<String> readStrings(Object? value) => value is List ? value.whereType<String>().toList() : const [];
List<Map<String, dynamic>> readMaps(Object? value) => value is List
    ? [
        for (final item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ]
    : const [];

T readEnum<T extends Enum>(List<T> values, String Function(T) id, Object? value, T fallback) {
  for (final candidate in values) {
    if (id(candidate) == value) return candidate;
  }
  return fallback;
}

/// Lowercase without accents, for search.
String fold(String text) {
  const from = 'àâäáãçéèêëîïíôöóõùûüúÿñ';
  const to = 'aaaaaceeeeiiioooouuuuyn';
  final buffer = StringBuffer();
  for (final char in text.toLowerCase().replaceAll('œ', 'oe').replaceAll('æ', 'ae').replaceAll('’', "'").split('')) {
    final index = from.indexOf(char);
    buffer.write(index < 0 ? char : to[index]);
  }
  return buffer.toString();
}
