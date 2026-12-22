import 'package:flutter/foundation.dart';

import '../../../app/l10n/lang.dart';

/// The parts of the app whose time is measured. Sign-in and the staff tools are left out on purpose.
enum Section {
  home('accueil', 'Accueil', 'Home'),
  explore('explorer', 'Explorer', 'Explore'),
  country('pays', 'Page d’un pays', 'Country page'),
  search('cuisiner', 'Cuisiner', 'Cook tab'),
  dishes('plats', 'Plats proposés', 'Suggested dishes'),
  recipe('recette', 'Recette', 'Recipe'),
  cooking('cuisson', 'Cuisson pas à pas', 'Step-by-step cooking'),
  kitchen('ma_cuisine', 'Ma cuisine', 'My kitchen'),
  checklist('ingredients', 'Liste à cocher', 'Checklist'),
  photo('photo', 'Photo du frigo', 'Fridge photo'),
  shopping('courses', 'Courses', 'Shopping'),
  welcome('questions', 'Questions d’accueil', 'Welcome questions'),
  profile('profil', 'Profil', 'Profile');

  const Section(this.id, this._fr, this._en);

  final String id;
  final String _fr;
  final String _en;

  String label(Lang lang) => lang.t(_fr, _en);

  /// [path] is the route pattern, never the address: no dish or country id goes through here.
  static Section? of(String? path) => switch (path) {
    '/' => home,
    '/explorer' || '/cuisines' => explore,
    '/cuisine/:id' => country,
    '/ribo' => search,
    '/plats' => dishes,
    '/recette/:id' => recipe,
    '/recette/:id/cuisiner' => cooking,
    '/ma-cuisine' || '/installation' => kitchen,
    '/ingredients' => checklist,
    '/photo' => photo,
    '/courses' || '/ou-acheter' => shopping,
    '/bienvenue' => welcome,
    '/profil' || '/credits' => profile,
    _ => null,
  };
}

@immutable
class SectionUse {
  const SectionUse({this.seconds = 0, this.visits = 0});

  final int seconds;
  final int visits;

  SectionUse operator +(SectionUse other) =>
      SectionUse(seconds: seconds + other.seconds, visits: visits + other.visits);
}

/// One person, one day.
@immutable
class DayUse {
  const DayUse({required this.person, required this.day, required this.sections});

  final String person;
  final String day;
  final Map<Section, SectionUse> sections;

  factory DayUse.fromMap(String person, Map<String, dynamic> map) {
    final raw = map['sections'];
    // Written by phones: a wrong value counts for nothing instead of breaking the page.
    int read(Object? value, int max) => value is num && value.isFinite && value > 0 ? value.clamp(0, max).toInt() : 0;
    return DayUse(
      person: person,
      day: map['jour'] is String ? map['jour'] as String : '',
      sections: {
        if (raw is Map)
          for (final section in Section.values)
            if (raw[section.id] case final Map<dynamic, dynamic> use)
              section: SectionUse(seconds: read(use['s'], 86400), visits: read(use['v'], 5000)),
      },
    );
  }
}

@immutable
class SectionReport {
  const SectionReport({required this.section, required this.use, required this.people});

  final Section section;
  final SectionUse use;

  /// How many different people opened it.
  final int people;

  int get secondsPerPerson => people == 0 ? 0 : (use.seconds / people).round();
  int get secondsPerVisit => use.visits == 0 ? 0 : (use.seconds / use.visits).round();
}

@immutable
class PersonReport {
  const PersonReport({required this.seconds, required this.days, required this.sections});

  final int seconds;
  final int days;

  /// Longest first.
  final List<MapEntry<Section, SectionUse>> sections;
}

@immutable
class UsageReport {
  const UsageReport({required this.sections, required this.people});

  /// Every section, the most used first; those nobody opened come last and matter too.
  final List<SectionReport> sections;

  /// Longest first, without any name.
  final List<PersonReport> people;

  int get seconds => sections.fold(0, (sum, s) => sum + s.use.seconds);

  factory UsageReport.of(List<DayUse> days) {
    final total = <Section, SectionUse>{};
    final openedBy = <Section, Set<String>>{};
    final byPerson = <String, Map<Section, SectionUse>>{};
    final activeDays = <String, Set<String>>{};
    for (final day in days) {
      for (final MapEntry(key: section, value: use) in day.sections.entries) {
        if (use.seconds == 0 && use.visits == 0) continue;
        total[section] = (total[section] ?? const SectionUse()) + use;
        (openedBy[section] ??= {}).add(day.person);
        final mine = byPerson[day.person] ??= {};
        mine[section] = (mine[section] ?? const SectionUse()) + use;
        (activeDays[day.person] ??= {}).add(day.day);
      }
    }
    return UsageReport(
      sections: [
        for (final s in Section.values)
          SectionReport(section: s, use: total[s] ?? const SectionUse(), people: openedBy[s]?.length ?? 0),
      ]..sort((a, b) => b.use.seconds.compareTo(a.use.seconds)),
      people: [
        for (final MapEntry(key: person, value: sections) in byPerson.entries)
          PersonReport(
            seconds: sections.values.fold(0, (sum, u) => sum + u.seconds),
            days: activeDays[person]!.length,
            sections: sections.entries.toList()..sort((a, b) => b.value.seconds.compareTo(a.value.seconds)),
          ),
      ]..sort((a, b) => b.seconds.compareTo(a.seconds)),
    );
  }
}

/// « 45 s », « 12 min », « 1 h 05 ».
String spokenDuration(int seconds) {
  if (seconds < 60) return '$seconds s';
  final minutes = (seconds / 60).round();
  if (minutes < 60) return '$minutes min';
  return '${minutes ~/ 60} h ${(minutes % 60).toString().padLeft(2, '0')}';
}

/// « 2026-12-22 », on the phone's own calendar.
String dayId(DateTime day) =>
    '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
