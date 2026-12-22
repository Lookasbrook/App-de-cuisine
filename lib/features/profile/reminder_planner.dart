import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/clock.dart';
import '../../core/reminders.dart';
import '../ingredients/data/ingredient_repository.dart';
import '../ingredients/domain/ingredient.dart';
import '../kitchen/data/kitchen_repository.dart';
import '../kitchen/domain/kitchen.dart';
import '../../app/l10n/lang.dart';
import 'domain/food_profile.dart';
import 'profile_providers.dart';

/// Turns the food profile and the kitchen into the phone's notifications: one daily nudge, and a warning the
/// morning before something goes off. Rescheduled whenever the app opens or the kitchen changes.
class ReminderPlanner {
  ReminderPlanner(this._ref);

  final Ref _ref;

  Reminders get _reminders => _ref.read(remindersProvider);

  /// The daily message names what to use first, so it is worth opening.
  static String dailyBody(Lang lang, List<String> useSoon) => switch (useSoon) {
    [] => lang.t(
      'Avec ce qui reste dans ton frigo, voici ce que tu pourrais manger.',
      'With what’s left in your fridge, here’s what you could eat.',
    ),
    [final one] => lang.t(
      '$one est à utiliser vite : Ribo a un plat pour ça.',
      '$one should be used soon: Ribo has a dish for it.',
    ),
    [final a, final b, ...] => lang.t(
      '$a et $b sont à utiliser vite : voici ce que tu pourrais manger.',
      '$a and $b should be used soon: here’s what you could eat.',
    ),
  };

  static List<ExpiryAlert> expiryAlerts(Kitchen kitchen, Map<String, Ingredient> names, DateTime now, Lang lang) {
    final alerts = <ExpiryAlert>[];
    for (final MapEntry(:key, :value) in kitchen.articles.entries) {
      final end = DateTime.tryParse(value.peremption ?? '');
      if (end == null) continue;
      // 9 a.m. the day before it goes off.
      final at = DateTime(end.year, end.month, end.day - 1, 9);
      if (!at.isAfter(now)) continue;
      final name = names[key]?.nomIn(lang) ?? key;
      alerts.add(
        ExpiryAlert(
          id: 0, // numbered below, once sorted: never two alerts on one id
          at: at,
          title: lang.t('À utiliser demain : $name', 'Use tomorrow: $name'),
          body: lang.t('Ouvre Ribo pour un plat qui l’utilise.', 'Open Ribo for a dish that uses it.'),
        ),
      );
    }
    alerts.sort((a, b) => a.at.compareTo(b.at));
    // iOS keeps at most 64 pending notifications: the nearest ones matter.
    return [
      for (final (i, alert) in alerts.take(30).indexed)
        ExpiryAlert(id: 1000 + i, at: alert.at, title: alert.title, body: alert.body),
    ];
  }

  Future<void> applyProfile(FoodProfile profile, Lang lang) async {
    final now = _ref.read(clockProvider)();
    final kitchen = _ref.read(kitchenProvider).value;
    final names = _ref.read(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    if (profile.reminder case final TimeOfDay time?) {
      // The daily notification repeats with the same text: it never names an ingredient that may be gone by then.
      // Ingredients about to go off get their own dated alert below.
      await _reminders.scheduleDaily(
        time: time,
        title: lang.t('Qu’est-ce qu’on mange aujourd’hui ?', 'What are we eating today?'),
        body: dailyBody(lang, const []),
      );
    } else {
      await _reminders.cancelDaily();
    }
    await _reminders.scheduleExpiry(
      profile.expiryAlerts && kitchen != null ? expiryAlerts(kitchen, names, now, lang) : const [],
    );
  }
}

final reminderPlannerProvider = Provider<ReminderPlanner>(ReminderPlanner.new);

/// Keeps the phone's reminders in step with the profile and the kitchen (watched by the tab shell).
final reminderSyncProvider = Provider<void>((ref) {
  final food = ref.watch(foodProfileProvider);
  final kitchen = ref.watch(kitchenProvider).value;
  final names = ref.watch(ingredientsByIdProvider).value;
  final lang = ref.watch(languageProvider) ?? Lang.fr;
  // Nothing is scheduled before the person has said what they want.
  if (!food.completed || kitchen == null || names == null) return;
  Future.microtask(() => ref.read(reminderPlannerProvider).applyProfile(food, lang))
      .catchError((Object error) => debugPrint('[rappels] $error'));
});
