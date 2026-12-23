import 'dart:convert';

import '../../../core/json.dart';

/// Where the person is in a recipe, so that leaving the screen loses nothing.
class CookingProgress {
  const CookingProgress({
    required this.recipeId,
    required this.title,
    required this.at,
    this.step = 0,
    this.servings,
    this.ready = const {},
  });

  final String recipeId;

  /// Kept for the home page, which has no recipe loaded.
  final String title;

  /// Last time a step was opened.
  final DateTime at;
  final int step;
  final int? servings;

  /// Ingredients already taken out.
  final Set<String> ready;

  /// Nobody goes back to yesterday's dinner; a dish left to soak overnight is still there in the morning.
  static const keptFor = Duration(hours: 24);

  CookingProgress copyWith({DateTime? at, int? step, Set<String>? ready}) => CookingProgress(
    recipeId: recipeId,
    title: title,
    at: at ?? this.at,
    step: step ?? this.step,
    servings: servings,
    ready: ready ?? this.ready,
  );
}

/// Stores when it ends, not how much is left: stays right when the app was in the background or closed.
class CookTimer {
  const CookTimer({
    required this.id,
    required this.recipeId,
    required this.title,
    required this.step,
    required this.end,
    this.asked = false,
    this.rang = false,
  });

  final int id;
  final String recipeId;
  final String title;
  final int step;
  final DateTime end;

  /// Started from an answer: the step keeps its own button.
  final bool asked;
  final bool rang;

  CookTimer copyWith({int? id, DateTime? end, bool? rang}) => CookTimer(
    id: id ?? this.id,
    recipeId: recipeId,
    title: title,
    step: step,
    end: end ?? this.end,
    asked: asked,
    rang: rang ?? this.rang,
  );
}

class CookingState {
  const CookingState({this.progress, this.timers = const []});

  final CookingProgress? progress;

  /// In the order they were started; another dish can have its own.
  final List<CookTimer> timers;

  /// The account is written too: the next person on this phone must not find someone else's dinner.
  String encode(String uid) => jsonEncode({
    'uid': uid,
    if (progress case final p?)
      'recette': {
        'id': p.recipeId,
        'titre': p.title,
        'etape': p.step,
        'portions': p.servings,
        'sortis': p.ready.toList(),
        'le': p.at.millisecondsSinceEpoch,
      },
    'minuteurs': [
      for (final t in timers)
        {
          'id': t.id,
          'recette': t.recipeId,
          'titre': t.title,
          'etape': t.step,
          'fin': t.end.millisecondsSinceEpoch,
          'demande': t.asked,
          'sonne': t.rang,
        },
    ],
  });

  /// Empty for another account, an unreadable text, or anything too old to matter.
  static CookingState decode(String? text, {required String uid, required DateTime now}) {
    if (text == null) return const CookingState();
    try {
      final map = jsonDecode(text) as Map<String, dynamic>;
      if (map['uid'] != uid) return const CookingState();
      DateTime date(Object? value) => DateTime.fromMillisecondsSinceEpoch(value! as int);
      bool recent(DateTime at) => now.difference(at) < CookingProgress.keptFor;
      CookingProgress? progress;
      if (map['recette'] case final Map<String, dynamic> r) {
        final at = date(r['le']);
        // Still on the stove, whatever its age.
        final running = readMaps(map['minuteurs']).any((t) => t['recette'] == r['id'] && date(t['fin']).isAfter(now));
        if (recent(at) || running) {
          progress = CookingProgress(
            recipeId: r['id'] as String,
            title: r['titre'] as String,
            at: at,
            step: r['etape'] as int,
            servings: r['portions'] as int?,
            ready: readStrings(r['sortis']).toSet(),
          );
        }
      }
      return CookingState(
        progress: progress,
        timers: [
          for (final t in readMaps(map['minuteurs']))
            if (recent(date(t['fin'])))
              CookTimer(
                id: t['id']! as int,
                recipeId: t['recette']! as String,
                title: t['titre']! as String,
                step: t['etape']! as int,
                end: date(t['fin']),
                asked: t['demande'] == true,
                // Over while the app was closed: the phone has rung already.
                rang: t['sonne'] == true || !date(t['fin']).isAfter(now),
              ),
        ],
      );
    } on Object {
      return const CookingState();
    }
  }
}
