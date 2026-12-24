import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/firebase/crash_reporter.dart';
import '../../../core/reminders.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../admin/data/contribution_repository.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../onboarding/data/tips_store.dart';
import '../../subscription/data/subscription_repository.dart';
import '../../subscription/domain/subscription.dart';
import '../../subscription/subscription_providers.dart';
import '../../subscription/ui/subscription_actions.dart';
import '../../suggestions/data/suggestion_repository.dart';
import '../domain/food_profile.dart';
import '../reminder_planner.dart';
import 'food_choices.dart';

/// Everything about the person: how they eat, when it reminds them, language and account.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('profil_vu');
  }

  Future<void> _save(FoodProfile food, String what) async {
    final session = ref.read(sessionProvider);
    if (session is! SignedIn) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    try {
      await ref.read(authRepositoryProvider).updateFoodProfile(session.uid, food.copyWith(completed: true));
      // Dishes suggested before this change may no longer be safe.
      ref.invalidate(suggestionsProvider);
      ref.read(analyticsProvider).log('profil_modifie', {'champ': what});
      unawaited(ref.read(reminderPlannerProvider).applyProfile(food, lang));
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(Failure.from(error).messageIn(lang))));
    }
  }

  Future<void> _edit<T>({
    required String title,
    String? subtitle,
    required T initial,
    required Widget Function(T value, ValueChanged<T> set) builder,
    required FoodProfile Function(T value) apply,
    required String what,
  }) async {
    final result = await showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _EditSheet<T>(title: title, subtitle: subtitle, initial: initial, builder: builder),
    );
    if (result != null) await _save(apply(result), what);
  }

  Future<void> _editName(Profile profile, String uid) async {
    final controller = TextEditingController(text: profile.nom);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Ton prénom', 'Your first name')),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 40,
          textCapitalization: TextCapitalization.words,
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text),
            child: Text(context.t('Enregistrer', 'Save')),
          ),
        ],
      ),
    );
    controller.dispose();
    if (name == null || name.trim() == profile.nom || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    try {
      await ref.read(authRepositoryProvider).updateName(uid, name.trim());
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(Failure.from(error).messageIn(lang))));
    }
  }

  /// Turning it off also erases what was counted: see screenTimeProvider.
  Future<void> _setUsageStats(FoodProfile food, bool on) => _save(food.copyWith(usageStats: on), 'mesure');

  Future<void> _setReminder(FoodProfile food, bool on) async {
    if (!on) return _save(food.copyWith(reminder: () => null), 'rappel');
    final time = await showTimePicker(
      context: context,
      initialTime: food.reminder ?? const TimeOfDay(hour: 17, minute: 0),
    );
    if (time == null || !mounted) return;
    final granted = await ref.read(remindersProvider).requestPermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.t(
              'Les notifications sont refusées. Active-les dans les réglages du téléphone, puis réessaie.',
              'Notifications are off. Turn them on in the phone settings, then try again.',
            ),
          ),
        ),
      );
      return;
    }
    await _save(food.copyWith(reminder: () => time), 'rappel');
  }

  Future<void> _setExpiryAlerts(FoodProfile food, bool on) async {
    if (on && !await ref.read(remindersProvider).requestPermission()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.t(
              'Les notifications sont refusées. Active-les dans les réglages du téléphone, puis réessaie.',
              'Notifications are off. Turn them on in the phone settings, then try again.',
            ),
          ),
        ),
      );
      return;
    }
    await _save(food.copyWith(expiryAlerts: on), 'alertes');
  }

  void _showTipsAgain() {
    ref.read(analyticsProvider).log('conseils_reaffiches');
    unawaited(ref.read(seenTipsProvider.notifier).reset());
    showMessage(
      context,
      context.t('C’est fait\u00A0: les conseils reviennent sur chaque écran.', 'Done: tips are back on each screen.'),
    );
  }

  Future<void> _chooseLanguage() async {
    final current = context.lang;
    final choice = await showModalBottomSheet<Lang>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _LanguageSheet(current: current),
    );
    if (choice == null || choice == current) return;
    ref.read(analyticsProvider).log('langue_changee', {'langue': choice.code});
    await ref.read(languageProvider.notifier).choose(choice);
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session is! SignedIn) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final profile = session.profile;
    final food = profile.food;
    final lang = context.lang;
    final theme = Theme.of(context);
    final p = context.palette;
    final cuisines = ref.watch(cuisinesProvider).value ?? const [];
    final names = ref.watch(ingredientsByIdProvider).value ?? const {};
    final toApprove = profile.roles.admin ? ref.watch(pendingContributionsProvider).value?.length ?? 0 : 0;
    final cookOnly = profile.roles.isCookOnly;
    final assignedCuisines = [
      for (final c in cuisines)
        if (profile.roles.ressource.contains(c.id)) '${c.drapeau} ${c.nomIn(lang)}',
    ];
    final favourites = [
      for (final c in cuisines)
        if (food.cuisines.contains(c.id)) c.nomIn(lang),
    ];
    return Scaffold(
      appBar: AppBar(titleSpacing: 16, title: Text(context.t('Profil', 'Profile'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    contentPadding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                    leading: CircleAvatar(
                      radius: 24,
                      backgroundColor: p.mangoSoft,
                      foregroundColor: p.mangoInk,
                      child: profile.nom.isEmpty
                          ? const Icon(Icons.person_outline)
                          : Text(
                              profile.nom.characters.first.toUpperCase(),
                              style: theme.textTheme.titleLarge?.copyWith(color: p.mangoInk),
                            ),
                    ),
                    title: Text(
                      profile.nom.isEmpty
                          ? context.t('Ajouter mon prénom', 'Add my first name')
                          : capitalize(profile.nom),
                      style: theme.textTheme.titleMedium,
                    ),
                    subtitle: cookOnly ? Text(context.t('Cuisinière contributrice', 'Contributing cook')) : null,
                    trailing: Icon(Icons.edit_outlined, color: p.muted),
                    onTap: () => _editName(profile, session.uid),
                  ),
                ),
                if (cookOnly) ...[
                  SectionTitle(context.t('Mon espace cuisinière', 'My cook studio')),
                  _Group(
                    children: [
                      ListTile(
                        title: Text(context.t('Mes pays', 'My countries')),
                        subtitle: Text(
                          assignedCuisines.isEmpty ? profile.roles.ressource.join(', ') : assignedCuisines.join(' · '),
                        ),
                      ),
                    ],
                  ),
                  SectionTitle(context.t('Réglages', 'Settings')),
                  _Group(
                    children: [
                      _Row(title: context.t('Langue', 'Language'), value: lang.name, onTap: _chooseLanguage),
                      _Row(
                        title: context.t('Crédits des photos', 'Photo credits'),
                        value: context.t('Les photographes de nos plats', 'The people who shot our dishes'),
                        onTap: () => context.push('/credits'),
                      ),
                    ],
                  ),
                ] else ...[
                  SectionTitle(context.t('Abonnement', 'Subscription')),
                  const _SubscriptionGroup(),
                  SectionTitle(context.t('Ce que je mange', 'How I eat')),
                  _Group(
                    children: [
                      _Row(
                        title: context.t('Allergies', 'Allergies'),
                        value: food.allergies.isEmpty
                            ? context.t('Aucune', 'None')
                            : food.allergies.map((a) => a.labelIn(lang)).join(', '),
                        highlight: food.allergies.isNotEmpty,
                        onTap: () => _edit<Set<Allergen>>(
                          title: context.t('Mes allergies', 'My allergies'),
                          subtitle: context.t(
                            'Les plats qui en contiennent sont écartés.',
                            'Dishes that contain them are left out.',
                          ),
                          initial: food.allergies,
                          builder: (value, set) => AllergyPicker(selected: value, onChanged: set),
                          apply: (value) => food.copyWith(allergies: value),
                          what: 'allergies',
                        ),
                      ),
                      _Row(
                        title: context.t('Alimentation', 'Diet'),
                        value: food.diet.labelIn(lang),
                        onTap: () => _edit<Diet>(
                          title: context.t('Mon alimentation', 'My diet'),
                          initial: food.diet,
                          builder: (value, set) => DietPicker(selected: value, onChanged: set),
                          apply: (value) => food.copyWith(diet: value),
                          what: 'regime',
                        ),
                      ),
                      _Row(
                        title: context.t('Je n’en mange pas', 'I don’t eat'),
                        value: food.excluded.isEmpty
                            ? context.t('Rien à écarter', 'Nothing to leave out')
                            : food.excluded
                                  .map((id) => names[id]?.nomIn(lang) ?? '')
                                  .where((n) => n.isNotEmpty)
                                  .join(', '),
                        onTap: () => _edit<Set<String>>(
                          title: context.t('Ce que je ne mange pas', 'What I don’t eat'),
                          subtitle: context.t(
                            'Les plats qui en ont besoin ne te seront plus proposés.',
                            'Dishes that need them won’t be suggested any more.',
                          ),
                          initial: food.excluded,
                          builder: (value, set) => ExclusionPicker(selected: value, onChanged: set),
                          apply: (value) => food.copyWith(excluded: value),
                          what: 'exclus',
                        ),
                      ),
                      _Row(
                        title: context.t('Objectif', 'Goal'),
                        value: food.goal.labelIn(lang),
                        highlight: food.goal != Goal.balanced,
                        onTap: () => _edit<Goal>(
                          title: context.t('Mon objectif', 'My goal'),
                          subtitle: context.t(
                            'Les protéines affichées sont des estimations, pas un avis médical.',
                            'Protein figures are estimates, not medical advice.',
                          ),
                          initial: food.goal,
                          builder: (value, set) => GoalPicker(selected: value, onChanged: set),
                          apply: (value) => food.copyWith(goal: value),
                          what: 'objectif',
                        ),
                      ),
                      _Row(
                        title: context.t('Cuisines préférées', 'Favourite cuisines'),
                        value: favourites.isEmpty ? context.t('Toutes', 'All of them') : favourites.join(', '),
                        onTap: () => _edit<Set<String>>(
                          title: context.t('Mes cuisines préférées', 'My favourite cuisines'),
                          subtitle: context.t('Elles passent en premier.', 'They come first.'),
                          initial: food.cuisines,
                          builder: (value, set) => CuisinePicker(selected: value, cuisines: cuisines, onChanged: set),
                          apply: (value) => food.copyWith(cuisines: value),
                          what: 'cuisines',
                        ),
                      ),
                      _Row(
                        title: context.t('Je cuisine pour', 'I cook for'),
                        value: food.household == 1
                            ? context.t('Moi seul·e', 'Just me')
                            : context.t('${food.household} personnes', '${food.household} people'),
                        onTap: () => _edit<int>(
                          title: context.t('Je cuisine pour', 'I cook for'),
                          initial: food.household,
                          builder: (value, set) => ChoiceRow<int>(
                            options: const [1, 2, 3, 4, 5, 6, 8],
                            selected: value,
                            label: (n) => n == 1 ? context.t('1', '1') : '$n',
                            onChosen: set,
                          ),
                          apply: (value) => food.copyWith(household: value),
                          what: 'foyer',
                        ),
                      ),
                    ],
                  ),
                  SectionTitle(context.t('Rappels', 'Reminders')),
                  _Group(
                    children: [
                      SwitchListTile(
                        title: Text(context.t('Qu’est-ce qu’on mange aujourd’hui ?', 'What are we eating today?')),
                        subtitle: Text(
                          food.reminder == null
                              ? context.t(
                                  'Un message par jour, avec un plat pour ton frigo',
                                  'One message a day, with a dish for your fridge',
                                )
                              : context.t(
                                  'Chaque jour à ${formatTime(context, food.reminder!)}',
                                  'Every day at ${formatTime(context, food.reminder!)}',
                                ),
                        ),
                        value: food.reminder != null,
                        onChanged: (on) => _setReminder(food, on),
                      ),
                      SwitchListTile(
                        title: Text(context.t('Alertes de péremption', 'Expiry alerts')),
                        subtitle: Text(
                          context.t(
                            'La veille, quand un ingrédient va se perdre',
                            'The day before an ingredient goes off',
                          ),
                        ),
                        value: food.expiryAlerts,
                        onChanged: (on) => _setExpiryAlerts(food, on),
                      ),
                    ],
                  ),
                  SectionTitle(context.t('Réglages', 'Settings')),
                  _Group(
                    children: [
                      _Row(
                        title: context.t('Historique de préparation', 'Cooking history'),
                        value: context.t('Tes plats déjà cuisinés', 'Dishes you’ve cooked'),
                        onTap: () => context.push('/historique'),
                      ),
                      _Row(title: context.t('Langue', 'Language'), value: lang.name, onTap: _chooseLanguage),
                      _Row(
                        title: context.t('Refaire les questions d’accueil', 'Redo the welcome questions'),
                        value: context.t('Allergies, goûts, objectif, rappels', 'Allergies, tastes, goal, reminders'),
                        onTap: () => context.push('/bienvenue?refaire=1'),
                      ),
                      _Row(
                        title: context.t('Revoir la présentation', 'Watch the intro again'),
                        value: context.t('Comment ça marche', 'How it works'),
                        onTap: () => context.push('/decouvrir?revoir=1'),
                      ),
                      _Row(
                        title: context.t('Réafficher les conseils d’utilisation', 'Show usage tips again'),
                        value: context.t('Un petit mot d’aide sur chaque écran', 'A short word of help on each screen'),
                        onTap: _showTipsAgain,
                      ),
                      _Row(
                        title: context.t('Crédits des photos', 'Photo credits'),
                        value: context.t('Les photographes de nos plats', 'The people who shot our dishes'),
                        onTap: () => context.push('/credits'),
                      ),
                    ],
                  ),
                  SectionTitle(context.t('Confidentialité', 'Privacy')),
                  _Group(
                    children: [
                      SwitchListTile(
                        title: Text(context.t('Statistiques d’utilisation', 'Usage statistics')),
                        subtitle: Text(
                          context.t(
                            'Le temps passé dans chaque section, pour améliorer l’app. Jamais ce que tu écris. Désactiver efface tout.',
                            'Time spent in each section, to improve the app. Never what you write. Turning it off erases it all.',
                          ),
                        ),
                        value: food.usageStats,
                        onChanged: (on) => _setUsageStats(food, on),
                      ),
                    ],
                  ),
                  SectionTitle(context.t('Partager', 'Share')),
                  _Group(
                    children: [
                      _Row(
                        title: context.t('Ajoute les recettes de ton pays', 'Add your country’s recipes'),
                        value: context.t('Propose-toi comme cuisinière ou cuisinier', 'Volunteer as a cook'),
                        onTap: () => context.push('/contribuer'),
                      ),
                      if (profile.roles.canOpenRessource)
                        _Row(
                          title: context.t('Mes recettes à valider', 'My recipes to review'),
                          value: context.t('Écrire, corriger, publier', 'Write, fix, publish'),
                          onTap: () => context.push('/ressource'),
                        ),
                      if (profile.roles.admin)
                        _Row(
                          title: context.t('Temps par section', 'Time per section'),
                          value: context.t('Où les gens passent leur temps', 'Where people spend their time'),
                          onTap: () => context.push('/admin/temps'),
                        ),
                      if (profile.roles.admin)
                        _Row(
                          title: context.t('Tableau de bord', 'Dashboard'),
                          value: toApprove == 0
                              ? context.t('Candidatures en attente', 'Pending applications')
                              : context.t(
                                  '$toApprove contribution${toApprove > 1 ? 's' : ''} à approuver',
                                  '$toApprove contribution${toApprove > 1 ? 's' : ''} to approve',
                                ),
                          highlight: toApprove > 0,
                          onTap: () => context.push(toApprove > 0 ? '/admin?onglet=approuver' : '/admin'),
                        ),
                    ],
                  ),
                ],
                SectionTitle(context.t('Compte', 'Account')),
                _Group(
                  children: [
                    ListTile(
                      title: Text(context.t('Me déconnecter', 'Sign out')),
                      onTap: () => confirmSignOut(context, ref),
                    ),
                    ListTile(
                      title: Text(
                        context.t('Supprimer mon compte', 'Delete my account'),
                        style: TextStyle(color: p.chili),
                      ),
                      onTap: () => confirmDeleteAccount(context, ref),
                    ),
                  ],
                ),
                if (ref.watch(appConfigProvider).env != AppEnv.prod)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: TextButton(
                      onPressed: ref.read(crashReporterProvider).testCrash,
                      style: TextButton.styleFrom(foregroundColor: p.muted),
                      child: Text(context.t('Plantage de test (dev)', 'Test crash (dev)')),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Both languages written in their own words, so that anyone lost in the wrong one finds the way back.
class _LanguageSheet extends StatelessWidget {
  const _LanguageSheet({required this.current});

  final Lang current;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(context.t('Langue de l’app', 'App language'), style: theme.textTheme.headlineSmall),
            for (final (lang, line) in [
              (Lang.fr, 'L’app et les rappels en français'),
              (Lang.en, 'The app and reminders in English'),
            ])
              Material(
                color: lang == current ? p.leafSoft : p.card,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(color: lang == current ? p.leaf : p.line, width: lang == current ? 2 : 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => Navigator.pop(context, lang),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Row(
                      spacing: 14,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(lang.name, style: theme.textTheme.titleLarge),
                              Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
                            ],
                          ),
                        ),
                        Icon(
                          lang == current ? Icons.check_circle : Icons.circle_outlined,
                          color: lang == current ? p.leaf : p.line,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EditSheet<T> extends StatefulWidget {
  const _EditSheet({required this.title, required this.initial, required this.builder, this.subtitle});

  final String title;
  final String? subtitle;
  final T initial;
  final Widget Function(T value, ValueChanged<T> set) builder;

  @override
  State<_EditSheet<T>> createState() => _EditSheetState<T>();
}

class _EditSheetState<T> extends State<_EditSheet<T>> {
  late T _value = widget.initial;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(widget.title, style: Theme.of(context).textTheme.titleLarge),
          if (widget.subtitle case final subtitle?)
            Text(subtitle, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted)),
          widget.builder(_value, (v) => setState(() => _value = v)),
          FilledButton(onPressed: () => Navigator.pop(context, _value), child: Text(context.t('Enregistrer', 'Save'))),
        ],
      ),
    ),
  );
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[if (index > 0) const Divider(indent: 16), child],
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row({required this.title, required this.value, required this.onTap, this.highlight = false});

  final String title;
  final String value;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    // A short answer sits at the end of the line, a sentence goes under the title.
    final short = value.length <= 18 && MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    final style = theme.textTheme.bodyMedium?.copyWith(color: highlight ? p.mangoInk : p.muted);
    return ListTile(
      minTileHeight: 60,
      contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
      title: Text(title),
      subtitle: short ? null : Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: style),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (short) Text(value, style: style),
          Icon(Icons.chevron_right, color: p.muted, size: context.iconSize(20)),
        ],
      ),
      onTap: onTap,
    );
  }
}

/// Free or Ribo+, and what to do about it. A role gives Ribo+: nothing to buy, manage or restore.
class _SubscriptionGroup extends ConsumerWidget {
  const _SubscriptionGroup();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subscription = ref.watch(subscriptionStateProvider);
    final active = subscription.status != SubscriptionStatus.free;
    return _Group(
      children: [
        ListTile(
          title: Text(active ? context.t('Ribo+ actif', 'Ribo+ active') : context.t('Gratuit', 'Free')),
          subtitle: Text(
            subscription.complimentary
                ? context.t('Compris avec ton rôle dans l’équipe', 'Included with your role on the team')
                : active
                ? context.t('Merci de soutenir l’app', 'Thank you for supporting the app')
                : context.t(
                    'Recettes, Ma cuisine et liste de courses compris',
                    'Recipes, My kitchen and shopping list included',
                  ),
          ),
        ),
        if (!active)
          _Row(
            title: context.t('Passer à Ribo+', 'Get Ribo+'),
            value: context.t('Questions, voix et scans photo illimités', 'Unlimited questions, voice and photo scans'),
            highlight: true,
            onTap: () => context.push('/abonnement'),
          )
        else if (!subscription.complimentary)
          _Row(
            title: context.t('Gérer mon abonnement', 'Manage my subscription'),
            value: context.t('Changer de formule ou annuler', 'Change plan or cancel'),
            onTap: () => manageSubscription(context, ref),
          ),
        if (!subscription.complimentary)
          ListTile(
            title: Text(context.t('Restaurer mes achats', 'Restore purchases')),
            onTap: () => restoreSubscription(context, ref),
          ),
      ],
    );
  }
}

/// The store's identity follows the account: the next person on this phone must not get this one's Ribo+.
Future<void> _leaveStore(SubscriptionRepository store) async {
  try {
    await store.logOut();
  } catch (error) {
    // The account is already closed; the next sign-in ties the store to the new one anyway.
    debugPrint('[abonnement] $error');
  }
}

/// Required by Apple and Quebec's Law 25: one confirmation, then everything that is the person's is erased.
Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final palette = context.palette;
  final store = ref.read(subscriptionRepositoryProvider);
  final subscription = ref.read(subscriptionStateProvider);
  final paying = subscription.status != SubscriptionStatus.free && !subscription.complimentary;
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.t('Supprimer ton compte ?', 'Delete your account?')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Text(
              context.t(
                'Ta cuisine, tes photos et ta candidature seront effacées pour de bon. Les recettes déjà publiées restent dans l’app.',
                'Your kitchen, your photos and your application will be erased for good. Recipes already published stay in the app.',
              ),
            ),
            // Only the store can stop the payments.
            if (paying)
              Text(
                context.t(
                  'Ton abonnement Ribo+ ne s’arrête pas tout seul\u00A0: annule-le d’abord avec «\u00A0Gérer mon abonnement\u00A0».',
                  'Your Ribo+ subscription doesn’t stop by itself: cancel it first with “Manage my subscription”.',
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          style: TextButton.styleFrom(foregroundColor: palette.chili),
          child: Text(context.t('Supprimer', 'Delete')),
        ),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.t('La suppression a échoué\u00A0:', 'Deleting failed:');
  final lang = context.lang;
  ref.read(analyticsProvider).log('compte_suppression_demandee');
  // Closed in `finally`; not awaited, or the deletion would wait for it.
  unawaited(
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    ),
  );
  try {
    await ref.read(authRepositoryProvider).deleteAccount();
    // Nothing of a deleted account should ring on the phone.
    final reminders = ref.read(remindersProvider);
    await reminders.cancelDaily();
    await reminders.scheduleExpiry(const []);
    await _leaveStore(store);
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('$failed ${Failure.from(error).messageIn(lang)}')));
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

/// Signing out by accident costs a password: ask first.
Future<void> confirmSignOut(BuildContext context, WidgetRef ref) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(context.t('Te déconnecter ?', 'Sign out?')),
      content: Text(
        context.t(
          'Ta cuisine reste enregistrée. Tu pourras te reconnecter quand tu veux.',
          'Your kitchen stays saved. You can sign back in anytime.',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
        TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Me déconnecter', 'Sign out'))),
      ],
    ),
  );
  if (yes != true || !context.mounted) return;
  final messenger = ScaffoldMessenger.of(context);
  final lang = context.lang;
  final reminders = ref.read(remindersProvider);
  final store = ref.read(subscriptionRepositoryProvider);
  try {
    await ref.read(authRepositoryProvider).signOut();
  } catch (error) {
    messenger.showSnackBar(SnackBar(content: Text(Failure.from(error).messageIn(lang))));
    return;
  }
  // Only once signed out: a failed sign-out keeps the person's reminders.
  await reminders.cancelDaily();
  await reminders.scheduleExpiry(const []);
  await _leaveStore(store);
}
