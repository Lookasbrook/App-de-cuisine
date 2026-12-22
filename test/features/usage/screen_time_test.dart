import 'package:app_cuisine/features/usage/domain/usage.dart';
import 'package:app_cuisine/features/usage/screen_time.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late DateTime now;
  late List<(Section, int)> left;
  late List<Map<Section, SectionUse>> saved;
  late ScreenTime time;

  void wait(Duration d) => now = now.add(d);
  setUp(() {
    now = DateTime(2026, 12, 22, 18);
    left = [];
    saved = [];
    time = ScreenTime(now: () => now, onLeave: (s, n) => left.add((s, n)), save: saved.add);
  });

  test('counts each section and saves when the app is left', () {
    time.show(Section.home);
    wait(const Duration(seconds: 20));
    time.show(Section.recipe);
    wait(const Duration(seconds: 90));
    time.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(left, [(Section.home, 20), (Section.recipe, 90)]);
    expect(saved.single[Section.recipe]!.seconds, 90);
    expect(saved.single[Section.recipe]!.visits, 1);
  });

  test('the time in the background does not count', () {
    time.show(Section.recipe);
    wait(const Duration(seconds: 10));
    time.didChangeAppLifecycleState(AppLifecycleState.hidden);
    time.didChangeAppLifecycleState(AppLifecycleState.paused);
    wait(const Duration(hours: 5));
    time.didChangeAppLifecycleState(AppLifecycleState.resumed);
    wait(const Duration(seconds: 5));
    time.show(null);
    time.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect([for (final s in saved) s[Section.recipe]!.seconds], [10, 5]);
  });

  test('a forgotten screen is capped, cooking is allowed to be longer', () {
    time.show(Section.recipe);
    wait(const Duration(hours: 2));
    time.show(Section.cooking);
    wait(const Duration(hours: 2));
    time.show(null);
    expect(left, [(Section.recipe, 1800), (Section.cooking, 7200)]);
  });

  test('passing through is not a visit, and signing out drops the rest', () {
    time.show(Section.home);
    wait(const Duration(milliseconds: 300));
    time.show(Section.recipe);
    wait(const Duration(seconds: 8));
    time.show(Section.profile);
    time.clear();
    time.didChangeAppLifecycleState(AppLifecycleState.paused);
    expect(left, [(Section.recipe, 8)]);
    expect(saved, isEmpty);
  });

  test('no address ever gives a section its dish', () {
    expect(Section.of('/recette/:id'), Section.recipe);
    expect(Section.of('/recette/yassa'), isNull);
    expect(Section.of('/admin'), isNull);
  });

  test('the report ranks sections, counts people and survives wrong data', () {
    final report = UsageReport.of([
      DayUse.fromMap('a', {
        'jour': '2026-12-21',
        'sections': {
          'recette': {'s': 100, 'v': 2},
          'accueil': {'s': 10, 'v': 1},
        },
      }),
      DayUse.fromMap('a', {
        'jour': '2026-12-22',
        'sections': {
          'recette': {'s': 50, 'v': 1},
        },
      }),
      DayUse.fromMap('b', {
        'jour': '2026-12-22',
        'sections': {
          'recette': {'s': -5, 'v': 'x'},
          'accueil': {'s': 30, 'v': 1},
        },
      }),
    ]);
    expect(report.sections.first.section, Section.recipe);
    expect(report.sections.first.use.seconds, 150);
    expect(report.sections.first.people, 1);
    expect(report.people.first.days, 2);
    expect(report.people, hasLength(2));
    expect(report.seconds, 190);
    expect(spokenDuration(3900), '1 h 05');
  });
}
