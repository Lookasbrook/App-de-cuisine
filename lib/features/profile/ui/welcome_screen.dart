import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/brand.dart';
import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/reminders.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/ui/ingredient_image.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../onboarding/ui/widgets/plate_stage.dart';
import '../../suggestions/data/suggestion_repository.dart';
import '../domain/food_profile.dart';
import '../profile_providers.dart';
import '../reminder_planner.dart';
import 'food_choices.dart';

enum _Step { name, cuisines, allergies, exclusions, eating, habits, staples, reminder, ready }

/// Ribo gets to know the person: one question a page, answered by tapping pictures. What it learns makes every
/// suggestion safe and personal. Nothing is saved, nor put in the kitchen, before the last button.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key});

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  /// What most kitchens hold, one tap each.
  static const _usual = [
    'oignon', 'ail', 'tomate', 'oeuf', 'riz_long', 'poulet_cuisses', 'carotte', 'pomme_de_terre', 'beurre', //
    'lait', 'pates', 'citron', 'farine_ble', 'concentre_tomate', 'piment_frais',
  ];

  final _name = TextEditingController();
  var _step = _Step.name;
  var _forward = true;
  var _saving = false;
  String? _error;

  /// Starts from what is already known, when the person answers again from the profile.
  late var _profile = ref.read(foodProfileProvider);
  final _staples = <String>{};

  @override
  void initState() {
    super.initState();
    _name.text = switch (ref.read(sessionProvider)) {
      SignedIn(:final profile) => profile.nom,
      _ => '',
    };
    _name.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _set(FoodProfile next) => setState(() => _profile = next);

  void _go(_Step step) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _forward = step.index > _step.index;
      _step = step;
      _error = null;
    });
  }

  void _next() {
    unawaited(HapticFeedback.selectionClick());
    ref.read(analyticsProvider).log('bienvenue_etape', {'etape': _step.name});
    _go(_Step.values[_step.index + 1]);
  }

  Future<void> _remind(TimeOfDay? time) async {
    final granted = time == null || await ref.read(remindersProvider).requestPermission();
    if (!mounted) return;
    if (!granted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.t(
              'Les notifications sont refusées : tu pourras les activer plus tard dans ton profil.',
              'Notifications are off: you can turn them on later in your profile.',
            ),
          ),
        ),
      );
    }
    // « No thanks », or notifications refused: no notification at all, expiry alerts included.
    _set(_profile.copyWith(reminder: () => granted ? time : null, expiryAlerts: time != null && granted));
    _next();
  }

  /// [withStaples] only from the last page, where the person has seen what goes in their kitchen.
  Future<void> _finish({required bool withStaples}) async {
    final session = ref.read(sessionProvider);
    if (session is! SignedIn || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    final lang = context.lang;
    try {
      if (withStaples) await _stock(session.uid);
      final name = _name.text.trim();
      if (name.isNotEmpty && name != session.profile.nom) await auth.updateName(session.uid, name);
      final profile = _profile.copyWith(completed: true);
      await auth.updateFoodProfile(session.uid, profile);
      if (!mounted) return;
      ref.invalidate(suggestionsProvider);
      ref.read(analyticsProvider).log('bienvenue_fini', {
        'allergies': profile.allergies.length,
        'regime': profile.diet.id,
        'cuisines': profile.cuisines.length,
        'exclus': profile.excluded.length,
        'objectif': profile.goal.id,
        'rappel': profile.reminder == null ? 0 : 1,
        'placard': withStaples ? _safeStaples().length : 0,
      });
      // The guard sends the person home once the profile says it is complete.
      unawaited(ref.read(reminderPlannerProvider).applyProfile(profile, lang));
      context.go('/');
    } catch (error) {
      if (mounted) setState(() => _error = Failure.from(error).messageIn(lang));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// What was tapped, without what the later answers ruled out.
  List<String> _safeStaples() {
    final byId = ref.read(ingredientsByIdProvider).value ?? const {};
    return [
      for (final id in _staples)
        if (byId[id] case final i? when !i.unsafeFor(_profile)) id,
    ];
  }

  Future<void> _stock(String uid) async {
    final chosen = _safeStaples();
    if (chosen.isEmpty) return;
    final byId = ref.read(ingredientsByIdProvider).value ?? const {};
    final kitchen = ref.read(kitchenRepositoryProvider);
    // Something already there keeps its quantity and its date.
    final there = await kitchen.watchArticles(uid).first.timeout(const Duration(seconds: 8));
    final fresh = {
      for (final id in chosen)
        if (!there.containsKey(id)) id: PantryItem(zone: byId[id]!.zone),
    };
    if (fresh.isNotEmpty) await kitchen.updateArticles(uid, set: fresh);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final first = _step == _Step.name;
    final ready = _step == _Step.ready;
    return PopScope(
      canPop: first,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && !_saving) _go(_Step.values[_step.index - 1]);
      },
      child: AnnotatedRegion(
        value: ready ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          backgroundColor: ready ? p.hero : p.ground,
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                if (!ready)
                  // A bar: very large text would leave no room for the progress.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.3,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
                      child: Row(
                        children: [
                          if (first && !Navigator.of(context).canPop())
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 10),
                              child: BrandMark(size: 28, showName: false),
                            )
                          else
                            IconButton(
                              tooltip: context.t('Retour', 'Back'),
                              onPressed: () => first ? context.pop() : _go(_Step.values[_step.index - 1]),
                              icon: const Icon(Icons.arrow_back),
                            ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: _Progress(step: _step.index, total: _Step.values.length - 1),
                          ),
                          const SizedBox(width: 4),
                          TextButton(
                            style: TextButton.styleFrom(foregroundColor: p.muted),
                            onPressed: _saving
                                ? null
                                : () {
                                    ref.read(analyticsProvider).log('bienvenue_passee', {'etape': _step.name});
                                    _finish(withStaples: false);
                                  },
                            child: Text(context.t('Plus tard', 'Later')),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_error case final error? when !ready)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: Text(error, style: TextStyle(color: p.chili)),
                  ),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 320),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, a) {
                      final entering = child.key == ValueKey(_step);
                      final side = (entering == _forward) ? 0.16 : -0.16;
                      return FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: Offset(side, 0), end: Offset.zero).animate(a),
                          child: child,
                        ),
                      );
                    },
                    child: KeyedSubtree(key: ValueKey(_step), child: _page(context)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(BuildContext context) {
    final lang = context.lang;
    final name = _name.text.trim();
    final go = context.t('Continuer', 'Continue');
    switch (_step) {
      case _Step.name:
        return _Question(
          title: context.t('Moi, c’est Ribo. Et toi ?', 'I’m Ribo. And you?'),
          line: context.t(
            '« Ribo » veut dire nourriture en mooré. Quelques questions, et je cuisine pour toi.',
            '“Ribo” means food in Mooré. A few questions, and I’ll cook for you.',
          ),
          action: name.isEmpty ? context.t('Continuer sans prénom', 'Continue without a name') : go,
          onDone: _next,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 14,
            children: [
              TextField(
                controller: _name,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                style: Theme.of(context).textTheme.headlineSmall,
                decoration: InputDecoration(labelText: context.t('Ton prénom', 'Your first name'), counterText: ''),
                onSubmitted: (_) => _next(),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: name.isEmpty
                    ? const SizedBox(height: 28)
                    : Text(
                        context.t('Content de te rencontrer, $name.', 'Good to meet you, $name.'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.leaf),
                      ),
              ),
            ],
          ),
        );
      case _Step.cuisines:
        return _Question(
          title: context.t('Qu’est-ce qui te fait envie ?', 'What are you hungry for?'),
          line: context.t('Tes préférées passeront en premier.', 'Your favourites will come first.'),
          action: _profile.cuisines.isEmpty ? context.t('Surprends-moi', 'Surprise me') : go,
          onDone: _next,
          child: CuisinePicker(
            selected: _profile.cuisines,
            cuisines: ref.watch(cuisinesProvider).value ?? const [],
            onChanged: (v) => _set(_profile.copyWith(cuisines: v)),
          ),
        );
      case _Step.allergies:
        return _Question(
          title: context.t('Une allergie ?', 'Any allergy?'),
          line: context.t(
            'Je ne te proposerai jamais un plat qui en contient.',
            'I will never suggest a dish that contains it.',
          ),
          action: _profile.allergies.isEmpty ? context.t('Aucune allergie', 'No allergy') : go,
          onDone: _next,
          child: AllergyPicker(
            selected: _profile.allergies,
            onChanged: (v) => _set(_profile.copyWith(allergies: v)),
          ),
        );
      case _Step.exclusions:
        return _Question(
          title: context.t('Et ce que tu n’aimes pas ?', 'Anything you don’t like?'),
          line: context.t('Touche ce qu’il faut laisser de côté.', 'Tap what I should leave out.'),
          action: _profile.excluded.isEmpty ? context.t('Je mange de tout ça', 'I eat all of these') : go,
          onDone: _next,
          child: ExclusionPicker(
            selected: _profile.excluded,
            onChanged: (v) => _set(_profile.copyWith(excluded: v)),
          ),
        );
      case _Step.eating:
        return _Question(
          title: context.t('Comment tu manges ?', 'How do you eat?'),
          action: go,
          onDone: _next,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DietPicker(
                selected: _profile.diet,
                onChanged: (v) => _set(_profile.copyWith(diet: v)),
              ),
              SectionTitle(context.t('Ton objectif', 'Your goal')),
              GoalPicker(
                selected: _profile.goal,
                onChanged: (v) => _set(_profile.copyWith(goal: v)),
              ),
            ],
          ),
        );
      case _Step.habits:
        return _Question(
          title: context.t('Tu cuisines pour combien ?', 'How many do you cook for?'),
          action: go,
          onDone: _next,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TileGrid(
                columns: 4,
                children: [
                  for (final (n, icon, label) in [
                    (1, Icons.person_outline, context.t('Juste moi', 'Just me')),
                    (2, Icons.people_outline, '2'),
                    (4, Icons.groups_outlined, context.t('3 ou 4', '3 or 4')),
                    (6, Icons.group_add_outlined, context.t('5 et plus', '5 or more')),
                  ])
                    PictureTile(
                      label: label,
                      icon: icon,
                      selected: switch (_profile.household) {
                        1 => n == 1,
                        2 => n == 2,
                        3 || 4 => n == 4,
                        _ => n == 6,
                      },
                      onTap: () => _set(_profile.copyWith(household: n)),
                    ),
                ],
              ),
              SectionTitle(context.t('Et aux fourneaux ? (facultatif)', 'And at the stove? (optional)')),
              for (final level in CookingLevel.values)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AnswerCard(
                    icon: switch (level) {
                      CookingLevel.beginner => Icons.egg_alt_outlined,
                      CookingLevel.comfortable => Icons.soup_kitchen_outlined,
                      _ => Icons.local_fire_department_outlined,
                    },
                    title: level.labelIn(lang),
                    line: switch (level) {
                      CookingLevel.beginner => context.t('Guide-moi étape par étape.', 'Guide me step by step.'),
                      CookingLevel.comfortable => context.t(
                        'Je cuisine souvent, donne-moi des idées.',
                        'I cook often, give me ideas.',
                      ),
                      _ => context.t('Emmène-moi loin.', 'Take me far.'),
                    },
                    selected: _profile.level == level,
                    onTap: () => _set(_profile.copyWith(level: level)),
                  ),
                ),
            ],
          ),
        );
      case _Step.staples:
        final byId = ref.watch(ingredientsByIdProvider).value ?? const {};
        final images = ref.watch(ingredientImagesProvider);
        final offered = [
          for (final id in _usual)
            if (byId[id] case final i? when !i.unsafeFor(_profile)) i,
        ];
        final count = _safeStaples().length;
        return _Question(
          title: context.t('Il y a quoi chez toi ?', 'What’s in your kitchen?'),
          line: context.t(
            'Touche ce que tu as là, maintenant. Ça me suffit pour trouver un premier plat.',
            'Tap what you have right now. It’s enough for me to find a first dish.',
          ),
          action: count == 0
              ? context.t('Je verrai plus tard', 'I’ll do it later')
              : context.t(
                  'Continuer avec $count ingrédient${count > 1 ? 's' : ''}',
                  'Continue with $count ingredient${count > 1 ? 's' : ''}',
                ),
          onDone: _next,
          child: offered.isEmpty
              ? Text(context.t('Les ingrédients se chargent…', 'Loading ingredients…'))
              : TileGrid(
                  children: [
                    for (final i in offered)
                      PictureTile(
                        label: i.nomIn(lang),
                        ingredient: images.contains(i.id) ? i.id : null,
                        selected: _staples.contains(i.id),
                        onTap: () => setState(() => _staples.remove(i.id) || _staples.add(i.id)),
                      ),
                  ],
                ),
        );
      case _Step.reminder:
        return _Question(
          title: context.t('Je te fais signe quand ?', 'When should I check in?'),
          line: context.t(
            'Un message par jour, avec un plat pour ce qui reste dans ton frigo.',
            'One message a day, with a dish for what’s left in your fridge.',
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 22,
            children: [
              const _NotificationPreview(),
              ReminderPicker(onChosen: _remind),
            ],
          ),
        );
      case _Step.ready:
        return _Ready(
          name: name,
          profile: _profile,
          staples: _safeStaples(),
          saving: _saving,
          error: _error,
          onBack: () => _go(_Step.reminder),
          onDone: () => _finish(withStaples: true),
        );
    }
  }
}

/// The frame of a question: what Ribo asks, the answers, and one button under the thumb.
class _Question extends StatelessWidget {
  const _Question({required this.title, required this.child, this.line, this.action, this.onDone});

  final String title;
  final String? line;
  final Widget child;
  final String? action;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
                children: [
                  Semantics(header: true, child: Text(title, style: theme.textTheme.displaySmall)),
                  if (line case final line?)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(line, style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted)),
                    ),
                  const SizedBox(height: 22),
                  child,
                ],
              ),
            ),
          ),
        ),
        if (action case final action?)
          SafeArea(
            top: false,
            child: Center(
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: onDone,
                      child: Text(action, textAlign: TextAlign.center),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.step, required this.total});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      label: context.t('Question ${step + 1} sur $total', 'Question ${step + 1} of $total'),
      child: Row(
        spacing: 3,
        children: [
          for (var i = 0; i < total; i++)
            Expanded(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                height: 5,
                decoration: BoxDecoration(
                  color: i < step
                      ? p.leaf
                      : i == step
                      ? p.mango
                      : p.line,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The daily message as it will look on the phone.
class _NotificationPreview extends StatelessWidget {
  const _NotificationPreview();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [BoxShadow(color: Color(0x1A000000), blurRadius: 24, offset: Offset(0, 10))],
      ),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const BrandMark(size: 40, showName: false),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  context.t('Qu’est-ce qu’on mange aujourd’hui ?', 'What are we eating today?'),
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  context.t(
                    'Tes tomates sont à utiliser vite. J’ai une idée.',
                    'Your tomatoes should be used soon. I have an idea.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The person's own plate: their ingredients fall in, a dish from their country comes out.
class _Ready extends ConsumerWidget {
  const _Ready({
    required this.name,
    required this.profile,
    required this.staples,
    required this.saving,
    required this.onDone,
    required this.onBack,
    this.error,
  });

  final String name;
  final FoodProfile profile;
  final List<String> staples;
  final bool saving;
  final String? error;
  final VoidCallback onDone;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final theme = Theme.of(context);
    final lang = context.lang;
    final cuisines = ref.watch(cuisinesProvider).value ?? const [];
    final chosen = cuisines.where((c) => profile.cuisines.contains(c.id)).toList();
    final photo =
        chosen.map((c) => c.photo).nonNulls.where((s) => s.startsWith('assets/')).firstOrNull ??
        'assets/photos/mafe-boeuf.jpg';
    final images = ref.watch(ingredientImagesProvider);
    final pictured = staples.where(images.contains).take(6).toList();
    final avoided = [...profile.allergies.map((a) => a.labelIn(lang))];
    final n = staples.length;
    final facts = [
      (
        Icons.public,
        chosen.isEmpty
            ? context.t('Toutes les cuisines, pour voyager', 'Every cuisine, to travel')
            : chosen.map((c) => c.nomIn(lang)).join(', '),
      ),
      if (avoided.isNotEmpty)
        (Icons.shield_outlined, context.t('Jamais de : ${avoided.join(', ')}', 'Never: ${avoided.join(', ')}')),
      if (n > 0)
        (
          Icons.kitchen_outlined,
          context.t(
            '$n ingrédient${n > 1 ? 's iront' : ' ira'} dans Ma cuisine',
            '$n ingredient${n > 1 ? 's' : ''} will go in My kitchen',
          ),
        ),
      if (profile.reminder case final time?)
        (
          Icons.notifications_active_outlined,
          context.t('Un message à ${formatTime(context, time)}', 'A message at ${formatTime(context, time)}'),
        ),
    ];
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: IconButton(
            tooltip: context.t('Retour', 'Back'),
            onPressed: saving ? null : onBack,
            color: p.onHero,
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              Positioned.fill(
                child: PlateStage(
                  photo: photo,
                  ingredients: pictured.length >= 3 ? pictured : const ['oignon', 'tomate', 'ail', 'piment_frais'],
                ),
              ),
              const Positioned.fill(child: IgnorePointer(child: _Confetti())),
            ],
          ),
        ),
        Container(
          width: double.infinity,
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.52),
          decoration: BoxDecoration(
            color: p.ground,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 18),
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        name.isEmpty
                            ? context.t('À table !', 'Dinner’s on!')
                            : context.t('À table, $name !', 'Dinner’s on, $name!'),
                        style: theme.textTheme.displaySmall,
                      ),
                      const SizedBox(height: 14),
                      for (final (icon, text) in facts)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Row(
                            spacing: 12,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(icon, color: p.leaf, size: context.iconSize(22)),
                              Expanded(child: Text(text, style: theme.textTheme.bodyLarge)),
                            ],
                          ),
                        ),
                      if (error case final error?)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(error, style: TextStyle(color: p.chili)),
                        ),
                      const SizedBox(height: 10),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: p.mango, foregroundColor: p.onMango),
                        onPressed: saving ? null : onDone,
                        child: saving
                            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : Text(context.t('Voir mes plats', 'See my dishes')),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// A pinch of spices thrown over the plate, once, when the dish appears.
class _Confetti extends StatefulWidget {
  const _Confetti();

  @override
  State<_Confetti> createState() => _ConfettiState();
}

class _ConfettiState extends State<_Confetti> with SingleTickerProviderStateMixin {
  late final AnimationController _throw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3900),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_throw.isAnimating && _throw.value == 0 && !MediaQuery.disableAnimationsOf(context)) _throw.forward();
  }

  @override
  void dispose() {
    _throw.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _SpicePainter(_throw, [context.palette.mango, const Color(0xFFD9542B), Colors.white]));
}

class _SpicePainter extends CustomPainter {
  _SpicePainter(this.time, this.colors) : super(repaint: time);

  final Animation<double> time;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    // Waits for the dish to land.
    final t = ((time.value - 0.6) / 0.4).clamp(0.0, 1.0);
    if (t == 0 || t == 1) return;
    final random = math.Random(7);
    final center = size.center(Offset.zero);
    for (var i = 0; i < 46; i++) {
      final angle = random.nextDouble() * 2 * math.pi;
      final far = (0.32 + random.nextDouble() * 0.42) * size.shortestSide;
      final out = Curves.easeOutCubic.transform(t);
      final at = center + Offset(math.cos(angle), math.sin(angle)) * far * out + Offset(0, 70 * t * t);
      final side = 2.5 + random.nextDouble() * 4;
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle + t * 5);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: side * 1.7, height: side),
          const Radius.circular(1.5),
        ),
        Paint()..color = colors[i % colors.length].withValues(alpha: math.min(1, (1 - t) * 2.2)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SpicePainter old) => old.time != time;
}
