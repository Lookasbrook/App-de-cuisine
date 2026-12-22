import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/router.dart';
import '../../core/analytics/analytics.dart';
import '../../core/clock.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/session.dart';
import 'data/usage_repository.dart';
import 'domain/usage.dart';

/// Counts the seconds a section is really on screen: nothing while the app is in the background or the phone is locked.
/// It knows the section and nothing else, neither the dish nor the words.
class ScreenTime with WidgetsBindingObserver {
  ScreenTime({required this.now, required this.onLeave, required this.save});

  final DateTime Function() now;
  final void Function(Section section, int seconds) onLeave;
  final void Function(Map<Section, SectionUse> uses) save;

  /// A phone left on a recipe all afternoon is not an afternoon of reading. Cooking keeps the screen on, and is longer.
  static const _longest = Duration(minutes: 30);
  static const _longestCooking = Duration(hours: 3);

  /// Passing through on the way to somewhere else is not a visit.
  static const _shortest = Duration(seconds: 1);

  /// Saved when the app is left; this limits what a crash can lose, without a write on every page.
  static const _saveEvery = 300;

  Section? _section;
  DateTime? _since;
  bool _counting = true;
  final _pending = <Section, SectionUse>{};

  void show(Section? section) {
    if (section == _section) return;
    _close();
    _section = section;
    _open();
    if (_pending.values.fold(0, (sum, u) => sum + u.seconds) >= _saveEvery) _flush();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      if (_counting) return;
      _counting = true;
      _open();
    } else if (state != AppLifecycleState.inactive && _counting) {
      // « inactive » is a notification shade or a call banner: the page is still there.
      _close();
      _counting = false;
      _flush();
    }
  }

  /// The person signed out or said no: what was not saved yet is dropped.
  void clear() {
    _pending.clear();
    _open();
  }

  void _open() => _since = _section == null || !_counting ? null : now();

  void _close() {
    final section = _section;
    final since = _since;
    _since = null;
    if (section == null || since == null) return;
    var spent = now().difference(since);
    if (spent < _shortest) return;
    final longest = section == Section.cooking ? _longestCooking : _longest;
    if (spent > longest) spent = longest;
    _pending[section] = (_pending[section] ?? const SectionUse()) + SectionUse(seconds: spent.inSeconds, visits: 1);
    onLeave(section, spent.inSeconds);
  }

  void _flush() {
    if (_pending.isEmpty) return;
    final uses = Map.of(_pending);
    _pending.clear();
    save(uses);
  }
}

/// Started by the app itself. Only for someone signed in who left « Statistiques d'utilisation » on.
final screenTimeProvider = Provider<ScreenTime>((ref) {
  final router = ref.watch(routerProvider);
  String? person() => switch (ref.read(sessionProvider)) {
    SignedIn(:final uid, :final profile) when profile.food.known && profile.food.usageStats => uid,
    _ => null,
  };
  String? refused() => switch (ref.read(sessionProvider)) {
    SignedIn(:final uid, :final profile) when profile.food.known && !profile.food.usageStats => uid,
    _ => null,
  };
  // Saying no also erases what was counted before. Done here and not behind the switch: it is tried again at every
  // start for as long as the answer is no, so a lost connection or a closed page cannot leave anything behind.
  String? erased;
  void eraseIfRefused() {
    final uid = refused();
    if (uid == erased) return;
    erased = uid;
    if (uid == null) return;
    unawaited(ref.read(usageRepositoryProvider).forget(uid).catchError((Object e) => debugPrint('[usage] $e')));
  }

  final now = ref.read(clockProvider);
  final time = ScreenTime(
    now: now,
    onLeave: (section, seconds) {
      if (person() == null) return;
      ref.read(analyticsProvider).log('section_quittee', {'section': section.id, 'secondes': seconds});
    },
    save: (uses) {
      final uid = person();
      if (uid == null) return;
      // Measuring must never break the journey. Offline, Firestore keeps it and sends it later.
      unawaited(
        ref.read(usageRepositoryProvider).add(uid, now(), uses).catchError((Object e) => debugPrint('[usage] $e')),
      );
    },
  );
  void moved() {
    final matches = router.routerDelegate.currentConfiguration;
    time.show(matches.isEmpty ? null : Section.of(router.state.fullPath));
  }

  final binding = WidgetsBinding.instance..addObserver(time);
  router.routerDelegate.addListener(moved);
  var last = person();
  eraseIfRefused();
  ref.listen(sessionProvider, (_, _) {
    if (person() != last) {
      last = person();
      time.clear();
    }
    eraseIfRefused();
  });
  ref.onDispose(() {
    router.routerDelegate.removeListener(moved);
    binding.removeObserver(time);
  });
  return time;
});
