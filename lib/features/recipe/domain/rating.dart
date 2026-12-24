import '../../../core/lang.dart';

const maxStars = 5;

/// What everyone thinks of a recipe: the average and how many people rated it.
class RatingSummary {
  const RatingSummary({required this.count, required this.average});

  static const none = RatingSummary(count: 0, average: 0);

  final int count;
  final double average;

  /// Nobody rated it yet: nothing is shown, never « 0,0 (0) ».
  bool get isEmpty => count <= 0 || average <= 0;

  String averageIn(Lang lang) => average.toStringAsFixed(1).replaceAll('.', lang.t(',', '.'));

  /// « ★ 4,8 (12) ».
  String labelIn(Lang lang) => '★\u00A0${averageIn(lang)}\u00A0($count)';

  /// The same, for a screen reader.
  String spokenIn(Lang lang) => lang.t(
    'Note moyenne\u00A0: ${averageIn(lang)} sur $maxStars, $count avis',
    'Average rating: ${averageIn(lang)} out of $maxStars, $count ${count > 1 ? 'ratings' : 'rating'}',
  );
}
