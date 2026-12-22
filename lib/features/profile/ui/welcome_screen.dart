import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/brand.dart';
import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/reminders.dart';
import '../../../core/widgets/chat.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../domain/food_profile.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../suggestions/data/suggestion_repository.dart';
import '../profile_providers.dart';
import '../reminder_planner.dart';
import 'food_choices.dart';

enum _Step { name, cuisines, allergies, diet, exclusions, goal, household, level, reminder, done }

/// First conversation with Ribo: a minute of taps, no form. What it learns makes every suggestion safe and personal.
class WelcomeScreen extends ConsumerStatefulWidget {
  const WelcomeScreen({super.key, this.pause = const Duration(milliseconds: 650)});

  /// How long Ribo « types » before each message.
  final Duration pause;

  @override
  ConsumerState<WelcomeScreen> createState() => _WelcomeScreenState();
}

class _WelcomeScreenState extends ConsumerState<WelcomeScreen> {
  final _messages = <Widget>[];
  final _scroll = ScrollController();
  final _name = TextEditingController();
  var _step = _Step.name;
  var _typing = true;
  var _saving = false;
  String? _error;

  /// Starts from what is already known, when the person answers again from the profile.
  late var _profile = ref.read(foodProfileProvider);
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    final known = switch (ref.read(sessionProvider)) {
      SignedIn(:final profile) => profile.nom,
      _ => '',
    };
    _name.text = known;
    _ribo([
      (
        fr: 'Bonjour ! Je suis Ribo. « Ribo », c’est la nourriture en mooré.',
        en: 'Hi! I’m Ribo. « Ribo » means food in Mooré.',
      ),
      (
        fr: 'En une minute, je règle l’app pour toi : ce que tu aimes, ce que tu ne peux pas manger, et quand te faire signe.',
        en: 'In one minute I’ll set the app up for you: what you love, what you can’t eat, and when to check in.',
      ),
      (fr: 'Comment je t’appelle ?', en: 'What should I call you?'),
    ]);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _name.dispose();
    super.dispose();
  }

  void _ribo(List<({String fr, String en})> lines, [int index = 0]) {
    setState(() => _typing = true);
    _timer = Timer(widget.pause, () {
      if (!mounted) return;
      setState(() {
        _messages.add(_Line(text: context.lang.t(lines[index].fr, lines[index].en)));
        _typing = index + 1 < lines.length;
      });
      _toBottom();
      if (index + 1 < lines.length) _ribo(lines, index + 1);
    });
  }

  void _toBottom() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_scroll.hasClients) {
      _scroll.animateTo(
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  });

  void _answer(String said, _Step next, List<({String fr, String en})> lines) {
    ref.read(analyticsProvider).log('bienvenue_etape', {'etape': _step.name});
    setState(() {
      _messages.add(_Line(text: said, mine: true));
      _step = next;
    });
    _ribo(lines);
  }

  String _list(Iterable<String> items) => items.join(', ');

  Future<void> _finish() async {
    final session = ref.read(sessionProvider);
    if (session is! SignedIn) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final auth = ref.read(authRepositoryProvider);
    final lang = context.lang;
    try {
      final name = _name.text.trim();
      if (name.isNotEmpty && name != session.profile.nom) await auth.updateName(session.uid, name);
      final profile = _profile.copyWith(completed: true);
      await auth.updateFoodProfile(session.uid, profile);
      ref.invalidate(suggestionsProvider);
      ref.read(analyticsProvider).log('bienvenue_fini', {
        'allergies': profile.allergies.length,
        'regime': profile.diet.id,
        'cuisines': profile.cuisines.length,
        'exclus': profile.excluded.length,
        'objectif': profile.goal.id,
        'rappel': profile.reminder == null ? 0 : 1,
      });
      // The guard sends the person home once the profile says it is complete.
      unawaited(ref.read(reminderPlannerProvider).applyProfile(profile, lang));
      if (mounted) context.go('/');
    } catch (error) {
      if (mounted) setState(() => _error = Failure.from(error).messageIn(lang));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        title: const BrandMark(size: 30),
        actions: [
          if (_step != _Step.done)
            TextButton(
              onPressed: _typing
                  ? null
                  : () {
                      ref.read(analyticsProvider).log('bienvenue_passee', {'etape': _step.name});
                      setState(() => _step = _Step.done);
                      _finish();
                    },
              child: Text(context.t('Plus tard', 'Later')),
            ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                LinearProgressIndicator(
                  value: (_step.index + 1) / _Step.values.length,
                  minHeight: 3,
                  backgroundColor: p.line,
                  color: p.mango,
                  semanticsLabel: context.t('Progression', 'Progress'),
                ),
                Expanded(
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
                    children: [
                      ..._messages,
                      if (_typing) const ThinkingIndicator(avatarIcon: Icons.ramen_dining),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: _typing ? const SizedBox(key: ValueKey('wait'), height: 8) : _panel(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _panel(BuildContext context) {
    final lang = context.lang;
    return Container(
      key: ValueKey(_step),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      decoration: BoxDecoration(
        color: context.palette.card,
        border: Border(top: BorderSide(color: context.palette.line)),
      ),
      child: switch (_step) {
        _Step.name => Row(
          spacing: 8,
          children: [
            Expanded(
              child: TextField(
                controller: _name,
                autofocus: true,
                maxLength: 40,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(labelText: context.t('Ton prénom', 'Your first name'), counterText: ''),
                onSubmitted: (_) => _submitName(),
              ),
            ),
            FilledButton(onPressed: _submitName, child: Text(context.t('OK', 'OK'))),
          ],
        ),
        _Step.cuisines => CuisinePicker(
          selected: _profile.cuisines,
          cuisines: ref.watch(cuisinesProvider).value ?? const [],
          onChanged: (value) => setState(() => _profile = _profile.copyWith(cuisines: value)),
          action: context.t('Continuer', 'Continue'),
          onDone: () {
            final names = [
              for (final c in ref.read(cuisinesProvider).value ?? const [])
                if (_profile.cuisines.contains(c.id)) '${c.drapeau} ${c.nomIn(lang)}',
            ];
            _answer(names.isEmpty ? context.t('Surprends-moi', 'Surprise me') : _list(names), _Step.allergies, [
              (
                fr: names.isEmpty ? 'Parfait, je te ferai voyager.' : 'Bon choix. Je les mettrai en premier.',
                en: names.isEmpty ? 'Great, I’ll take you travelling.' : 'Good choice. I’ll put them first.',
              ),
              (
                fr: 'As-tu une allergie alimentaire ? Je ne te proposerai jamais un plat qui en contient.',
                en: 'Any food allergy? I will never suggest a dish that contains it.',
              ),
            ]);
          },
        ),
        _Step.allergies => AllergyPicker(
          selected: _profile.allergies,
          onChanged: (value) => setState(() => _profile = _profile.copyWith(allergies: value)),
          action: context.t('Continuer', 'Continue'),
          onDone: () => _answer(
            _profile.allergies.isEmpty
                ? context.t('Aucune allergie', 'No allergy')
                : _list(_profile.allergies.map((a) => a.labelIn(lang))),
            _Step.diet,
            [
              (
                fr: _profile.allergies.isEmpty ? 'Noté.' : 'Noté. Ribo vérifie chaque ingrédient pour toi.',
                en: _profile.allergies.isEmpty ? 'Noted.' : 'Noted. Ribo checks every ingredient for you.',
              ),
              (fr: 'Et ton alimentation ?', en: 'And how do you eat?'),
            ],
          ),
        ),
        _Step.diet => DietPicker(
          selected: _profile.diet,
          onChanged: (diet) {
            setState(() => _profile = _profile.copyWith(diet: diet));
            _answer(diet.labelIn(lang), _Step.exclusions, [
              (
                fr: 'Y a-t-il des ingrédients que tu ne manges pas ? Je les laisserai de côté.',
                en: 'Any ingredients you don’t eat? I’ll leave them out.',
              ),
            ]);
          },
        ),
        _Step.exclusions => ExclusionPicker(
          selected: _profile.excluded,
          onChanged: (value) => setState(() => _profile = _profile.copyWith(excluded: value)),
          action: context.t('Continuer', 'Continue'),
          onDone: () {
            final names = ref.read(ingredientsByIdProvider).value ?? const {};
            _answer(
              _profile.excluded.isEmpty
                  ? context.t('Je mange de tout ça', 'I eat all of these')
                  : _list(_profile.excluded.map((id) => names[id]?.nomIn(lang) ?? '').where((n) => n.isNotEmpty)),
              _Step.goal,
              [(fr: 'Et ton objectif ?', en: 'And your goal?')],
            );
          },
        ),
        _Step.goal => GoalPicker(
          onChanged: (goal) {
            setState(() => _profile = _profile.copyWith(goal: goal));
            _answer(goal.labelIn(lang), _Step.household, [
              if (goal == Goal.muscle)
                (
                  fr: 'Parfait, les plats riches en protéines passeront devant.',
                  en: 'Great, high-protein dishes will come first.',
                ),
              (
                fr: 'Pour combien de personnes cuisines-tu, d’habitude ?',
                en: 'How many people do you usually cook for?',
              ),
            ]);
          },
        ),
        _Step.household => ChoiceRow<int>(
          options: const [1, 2, 4, 6],
          label: (n) => switch (n) {
            1 => context.t('Juste moi', 'Just me'),
            2 => context.t('2', '2'),
            4 => context.t('3 ou 4', '3 or 4'),
            _ => context.t('5 et plus', '5 or more'),
          },
          onChosen: (n) {
            setState(() => _profile = _profile.copyWith(household: n));
            _answer(n == 1 ? context.t('Juste moi', 'Just me') : context.t('$n personnes', '$n people'), _Step.level, [
              (fr: 'En cuisine, tu dirais que…', en: 'In the kitchen, you would say…'),
            ]);
          },
        ),
        _Step.level => ChoiceRow<CookingLevel>(
          options: CookingLevel.values,
          label: (l) => l.labelIn(lang),
          onChosen: (level) {
            setState(() => _profile = _profile.copyWith(level: level));
            _answer(level.labelIn(lang), _Step.reminder, [
              (
                fr: 'Dernière chose : chaque jour, je peux te demander « Qu’est-ce qu’on mange aujourd’hui ? » et te proposer un plat avec ce qui reste dans ton frigo.',
                en: 'Last thing: every day I can ask « What are we eating today? » and suggest a dish with what’s left in your fridge.',
              ),
              (fr: 'À quelle heure ?', en: 'At what time?'),
            ]);
          },
        ),
        _Step.reminder => ReminderPicker(
          onChosen: (time) async {
            final granted = time == null || await ref.read(remindersProvider).requestPermission();
            if (!mounted) return;
            // « No thanks », or notifications refused: no notification at all, expiry alerts included.
            setState(
              () => _profile = _profile.copyWith(
                reminder: () => granted ? time : null,
                expiryAlerts: time != null && granted,
              ),
            );
            _answer(time == null ? this.context.t('Non merci', 'No thanks') : formatTime(this.context, time), _Step.done, [
              if (time != null && !granted)
                (
                  fr: 'Les notifications sont refusées : tu pourras les activer plus tard dans ton profil.',
                  en: 'Notifications are off: you can turn them on later in your profile.',
                ),
              if (time != null && granted)
                (
                  fr: 'Promis, un message par jour, et un mot la veille si un ingrédient va se perdre.',
                  en: 'Promise: one message a day, and a heads-up the day before something goes off.',
                ),
              if (time == null)
                (
                  fr: 'Pas de notification, alors. Tu peux activer les rappels dans ton profil.',
                  en: 'No notifications, then. You can turn reminders on in your profile.',
                ),
              (
                fr: 'C’est noté, ${_name.text.trim().isEmpty ? '' : '${_name.text.trim()}, '}tout est prêt. Tu peux tout changer dans ton profil.',
                en: 'All set${_name.text.trim().isEmpty ? '' : ', ${_name.text.trim()}'}. You can change everything in your profile.',
              ),
            ]);
          },
        ),
        _Step.done => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          spacing: 8,
          children: [
            if (_error case final error?) Text(error, style: TextStyle(color: context.palette.chili)),
            FilledButton.icon(
              onPressed: _saving ? null : _finish,
              icon: _saving
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.arrow_forward),
              label: Text(context.t('C’est parti', 'Let’s go')),
            ),
          ],
        ),
      },
    );
  }

  void _submitName() {
    final name = _name.text.trim();
    _answer(name.isEmpty ? context.t('Je préfère ne pas le dire', 'I’d rather not say') : name, _Step.cuisines, [
      (
        fr: name.isEmpty ? 'Pas de souci.' : 'Enchanté, $name !',
        en: name.isEmpty ? 'No problem.' : 'Nice to meet you, $name!',
      ),
      (
        fr: 'Quelles cuisines te font envie ? Choisis-en autant que tu veux.',
        en: 'Which cuisines make you hungry? Pick as many as you like.',
      ),
    ]);
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.text, this.mine = false});

  final String text;
  final bool mine;

  @override
  Widget build(BuildContext context) => ChatBubble(
    mine: mine,
    avatarIcon: Icons.ramen_dining,
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: mine ? context.palette.onLeaf : null, height: 1.4),
    ),
  );
}
