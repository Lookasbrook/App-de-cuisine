import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n/lang.dart';
import '../../core/analytics/analytics.dart';
import '../../core/chime.dart';
import '../../core/clock.dart';
import '../../core/timer_alarms.dart';
import '../auth/auth_providers.dart';
import '../recipe/domain/recipe.dart';
import 'data/cooking_store.dart';
import 'domain/cooking.dart';

/// The dish being cooked and its timers. Lives above the screens: leaving the recipe, locking the phone or closing the
/// app stops nothing.
class CookingController extends Notifier<CookingState> {
  Timer? _ticker;
  String? _uid;

  /// The phone rings by itself: the app stays silent.
  bool _phoneRings = false;

  /// Timers rung by the app, and how many times: it insists for a minute, then lets the message speak.
  final _rings = <int, int>{};
  static const _ringEvery = 4;
  static const _ringTimes = 15;

  DateTime get _now => ref.read(clockProvider)();
  Lang get _lang => ref.read(languageProvider) ?? Lang.fr;

  @override
  CookingState build() {
    ref.onDispose(() => _ticker?.cancel());
    final uid = ref.watch(uidProvider);
    // Still finding out who is there: touch nothing.
    if (uid.isLoading && !uid.hasValue) return const CookingState();
    final before = _uid;
    _uid = uid.value;
    if (_uid == null) {
      // Signed out: nothing of this account may ring or show any more.
      if (before != null) {
        unawaited(ref.read(cookingStoreProvider).save(null));
        unawaited(ref.read(timerAlarmsProvider).sync(const [], stop: ''));
      }
      _ticker?.cancel();
      _ticker = null;
      return const CookingState();
    }
    final saved = CookingState.decode(ref.read(cookingStoreProvider).load(), uid: _uid!, now: _now);
    if (saved.timers.any((t) => !t.rang)) {
      _tick();
      unawaited(Future(() => _sync(saved.timers)));
    }
    return saved;
  }

  void _set({CookingProgress? progress, bool noProgress = false, List<CookTimer>? timers}) {
    state = CookingState(progress: noProgress ? null : progress ?? state.progress, timers: timers ?? state.timers);
    if (_uid case final uid?) {
      final empty = state.progress == null && state.timers.isEmpty;
      unawaited(ref.read(cookingStoreProvider).save(empty ? null : state.encode(uid)));
    }
  }

  /// Opens a recipe where it was left, or at its start.
  void open(Recipe recipe, {int? servings}) {
    final p = state.progress;
    if (p != null && p.recipeId == recipe.id && (servings == null || servings == p.servings)) {
      if (p.step >= recipe.etapes.length) _set(progress: p.copyWith(step: recipe.etapes.length - 1));
      return;
    }
    // Other portions: same step, new amounts.
    final same = p != null && p.recipeId == recipe.id ? p : null;
    _set(
      progress: CookingProgress(
        recipeId: recipe.id,
        title: recipe.titreIn(_lang),
        at: _now,
        servings: servings,
        step: (same?.step ?? 0).clamp(0, recipe.etapes.length - 1),
        ready: same?.ready ?? const {},
      ),
    );
  }

  void toggleReady(String ingredientId) {
    final p = state.progress;
    if (p == null) return;
    final ready = {...p.ready};
    if (!ready.remove(ingredientId)) ready.add(ingredientId);
    _set(progress: p.copyWith(ready: ready));
  }

  void goTo(int step) {
    final p = state.progress;
    if (p == null) return;
    _set(
      progress: p.copyWith(step: step, at: _now),
    );
  }

  /// The dish is served, or the person gives it up: its timers go with it, those of another dish stay.
  void close() {
    final id = state.progress?.recipeId;
    _set(
      noProgress: true,
      timers: [
        for (final t in state.timers)
          if (t.recipeId != id) t,
      ],
    );
    unawaited(_sync(state.timers));
  }

  /// « It's ready »: nothing to go back to, but a timer still running keeps ringing until the dish is closed.
  void finish() {
    final id = state.progress?.recipeId;
    _set(
      noProgress: true,
      timers: [
        for (final t in state.timers)
          if (t.recipeId != id || !t.rang) t,
      ],
    );
    unawaited(_sync(state.timers));
  }

  /// Tapped « It's ready » too early.
  void reopen(CookingProgress progress) => _set(progress: progress.copyWith(at: _now));

  /// Drops the timers of a dish that is on the table.
  void stopAll(String recipeId) {
    _set(
      timers: [
        for (final t in state.timers)
          if (t.recipeId != recipeId) t,
      ],
    );
    unawaited(_sync(state.timers));
  }

  /// False when the phone may only ring with the app open.
  Future<bool> start({required int step, required int seconds, bool asked = false}) async {
    final p = state.progress;
    if (p == null || seconds <= 0) return true;
    final end = _now.add(Duration(seconds: seconds));
    // The same button tapped twice, before the sheet closes: one timer.
    if (state.timers.any(
      (t) =>
          t.recipeId == p.recipeId && t.step == step && t.asked == asked && t.end.difference(end).inSeconds.abs() < 3,
    )) {
      return true;
    }
    ref.read(analyticsProvider).log('minuteur_lance');
    _set(
      timers: [
        ...state.timers,
        CookTimer(id: _newId(), recipeId: p.recipeId, title: p.title, step: step, end: end, asked: asked),
      ],
    );
    _tick();
    final alarms = ref.read(timerAlarmsProvider);
    final allowed = await alarms.requestPermission();
    if (ref.mounted) await _sync(state.timers);
    return allowed;
  }

  void stop(int id) {
    _rings.remove(id);
    _set(
      timers: [
        for (final t in state.timers)
          if (t.id != id) t,
      ],
    );
    unawaited(_sync(state.timers));
  }

  /// Not done yet: one more minute, from now when it has rung.
  void addMinute(int id) {
    ref.read(analyticsProvider).log('minuteur_prolonge');
    _rings.remove(id);
    _set(
      timers: [
        for (final t in state.timers)
          t.id != id
              ? t
              // A new number: the phone takes it for a new alarm.
              : t.copyWith(id: _newId(), end: (t.rang ? _now : t.end).add(const Duration(minutes: 1)), rang: false),
      ],
    );
    _tick();
    unawaited(_sync(state.timers));
  }

  int _newId() {
    var id = _now.millisecondsSinceEpoch % 0x7fffffff;
    while (state.timers.any((t) => t.id == id)) {
      id++;
    }
    return id;
  }

  Future<void> _sync(List<CookTimer> timers) async {
    if (!ref.mounted) return;
    final lang = _lang;
    _phoneRings = await ref.read(timerAlarmsProvider).sync([
      // One that rang before the app was reopened must not ring again.
      for (final t in timers)
        if (!t.rang || _rings.containsKey(t.id))
          (
            id: t.id,
            at: t.end,
            title: lang.t('Étape ${t.step + 1} : ${t.title}', 'Step ${t.step + 1}: ${t.title}'),
            body: lang.t('Étape ${t.step + 1} : c’est l’heure !', 'Step ${t.step + 1}: time’s up!'),
          ),
    ], stop: lang.t('Arrêter', 'Stop'));
  }

  void _tick() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      final now = _now;
      final due = {
        for (final t in state.timers)
          if (!t.rang && !now.isBefore(t.end)) t.id,
      };
      if (due.isNotEmpty) {
        _rings.addAll({for (final id in due) id: 0});
        _set(timers: [for (final t in state.timers) due.contains(t.id) ? t.copyWith(rang: true) : t]);
      }
      // Again every few seconds: one ring is lost under a cooker hood. The message stays if the sound fails.
      final ringing = _rings.keys.toList();
      if (ringing.isNotEmpty) {
        var ring = false;
        for (final id in ringing) {
          final seconds = _rings[id]!;
          if (seconds % _ringEvery == 0) ring = true;
          seconds >= _ringEvery * _ringTimes ? _rings.remove(id) : _rings[id] = seconds + 1;
        }
        if (ring && !_phoneRings) ref.read(chimeProvider).ring().ignore();
      }
      if (_rings.isEmpty && state.timers.every((t) => t.rang)) {
        _ticker?.cancel();
        _ticker = null;
      }
    });
  }
}

final cookingProvider = NotifierProvider<CookingController, CookingState>(CookingController.new);
