import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/voice.dart';
import '../../../core/widgets/chat.dart';
import '../../../core/widgets/ui.dart';
import '../../recipe/domain/recipe.dart';
import '../../recipe/domain/step_text.dart';
import '../../report/ui/report_sheet.dart';
import '../../subscription/ui/subscription_actions.dart';
import '../data/agent_repository.dart';

/// One completed question-answer exchange in the cook-mode assistant thread.
@immutable
class AgentExchange {
  const AgentExchange({required this.question, required this.answer});

  final String question;
  final AgentAnswer answer;
}

/// Opens the agent over the current step. [onGoToStep] moves cook mode to the step the answer quotes.
Future<void> showAskAgent(
  BuildContext context, {
  required Recipe recipe,
  required int step,
  required void Function(int step) onGoToStep,
  required void Function(int? step, int seconds) onStartTimer,
  int? servings,
  List<AgentExchange>? history,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => AskAgentSheet(
    recipe: recipe,
    step: step,
    onGoToStep: onGoToStep,
    onStartTimer: onStartTimer,
    servings: servings,
    history: history,
  ),
);

class AskAgentSheet extends ConsumerStatefulWidget {
  const AskAgentSheet({
    super.key,
    required this.recipe,
    required this.step,
    required this.onGoToStep,
    required this.onStartTimer,
    this.servings,
    this.history,
  });

  final Recipe recipe;
  final int step;
  final void Function(int step) onGoToStep;
  final void Function(int? step, int seconds) onStartTimer;

  /// The servings being cooked; the recipe's own when null.
  final int? servings;

  /// Optional list owned by the parent cook screen so the thread survives closing the sheet.
  final List<AgentExchange>? history;

  @override
  ConsumerState<AskAgentSheet> createState() => _AskAgentSheetState();
}

class _AskAgentSheetState extends ConsumerState<AskAgentSheet> {
  final _question = TextEditingController();
  final _scroll = ScrollController();
  late final List<AgentExchange> _exchanges = widget.history ?? <AgentExchange>[];

  // Read once here: dispose must stop them when ref can no longer be read.
  late final Speaker _speaker;
  late final Dictation _dictation;
  bool _listening = false;
  bool _busy = false;

  /// A question asked by voice gets its answer read aloud: the hands are usually busy.
  bool _byVoice = false;
  String? _pendingQuestion;
  String? _error;

  /// The error is the free limit of the day.
  bool _limit = false;

  @override
  void initState() {
    super.initState();
    _speaker = ref.read(speakerProvider);
    _dictation = ref.read(dictationProvider);
  }

  @override
  void dispose() {
    _dictation.stop();
    _speaker.stop();
    _question.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final target = _scroll.position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context)) {
        _scroll.jumpTo(target);
      } else {
        _scroll.animateTo(target, duration: const Duration(milliseconds: 240), curve: Curves.easeOutCubic);
      }
    });
  }

  Future<void> _listen() async {
    if (_listening) {
      await _dictation.stop();
      return setState(() => _listening = false);
    }
    final lang = context.lang;
    await _speaker.stop();
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _listening = true;
      _error = null;
      _limit = false;
    });
    final started = await _dictation.start(
      lang: lang,
      onWords: (words, done) {
        if (!mounted) return;
        setState(() {
          _question.text = words;
          _byVoice = true;
          if (done) _listening = false;
        });
        if (done && words.trim().length >= 3) _send();
      },
    );
    if (!started && mounted) {
      setState(() {
        _listening = false;
        _error = context.t(
          'Le micro n’est pas disponible. Autorise-le dans les réglages, ou écris ta question.',
          'The microphone isn’t available. Allow it in Settings, or type your question.',
        );
      });
    }
  }

  Future<void> _send([String? preset]) async {
    final question = (preset ?? _question.text).trim();
    if (question.length < 3 || _busy) return;
    final byVoice = preset == null && _byVoice;
    final lang = context.lang;
    final analytics = ref.read(analyticsProvider)
      ..log('agent_question', {'recette': widget.recipe.id, 'voix': byVoice ? 1 : 0});
    unawaited(HapticFeedback.selectionClick());
    _question.clear();
    setState(() {
      _busy = true;
      _error = null;
      _limit = false;
      _pendingQuestion = question;
      _byVoice = false;
    });
    _scrollToBottom();
    try {
      final answer = await ref
          .read(agentRepositoryProvider)
          .ask(
            recipeId: widget.recipe.id,
            step: widget.step,
            question: question,
            lang: lang,
            servings: widget.servings,
            previous: [for (final e in _exchanges) (question: e.question, answer: e.answer.reponse)],
          );
      analytics.log('agent_reponse', {'hors_fiche': answer.horsFiche ? 1 : 0, 'notes': answer.fromNotes ? 1 : 0});
      if (!mounted) return;
      setState(() {
        _exchanges.add(AgentExchange(question: question, answer: answer));
        _pendingQuestion = null;
      });
      _scrollToBottom();
      if (byVoice) unawaited(_speaker.speak(spokenStep(answer.reponse, lang), lang));
    } catch (error) {
      final failure = Failure.from(error);
      analytics.log('agent_erreur', {'raison': failure.reason});
      if (mounted) {
        _question.text = question;
        setState(() {
          _pendingQuestion = null;
          _error = failure.messageIn(lang);
          _limit = isDailyLimit(failure);
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final cook = widget.recipe.valideeParNom;
    final totalSteps = widget.recipe.etapes.length;
    final starters = [
      (
        icon: Icons.swap_horiz_rounded,
        title: context.t('Je peux remplacer un ingrédient ?', 'Can I replace an ingredient?'),
        subtitle: context.t('Trouver un substitut compatible', 'Find a safe substitute'),
      ),
      (
        icon: Icons.local_fire_department_outlined,
        title: context.t('Comment savoir si c’est prêt ?', 'How do I know it’s done?'),
        subtitle: context.t('Repères visuels et cuisson', 'Visual cues and doneness'),
      ),
      (
        icon: Icons.schedule_outlined,
        title: context.t('Je peux préparer ça à l’avance ?', 'Can I make this ahead?'),
        subtitle: context.t('Organisation et conservation', 'Prep ahead and storage'),
      ),
    ];

    final maxHeight = MediaQuery.sizeOf(context).height * 0.84;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    spacing: 12,
                    children: [
                      LeadIcon(icon: Icons.auto_awesome, color: p.leafDeep),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(context.t('Une question ?', 'A question?'), style: theme.textTheme.titleLarge),
                            Text(
                              totalSteps > 0
                                  ? context.t(
                                      'Étape ${widget.step + 1} sur $totalSteps · ${widget.recipe.titreIn(context.lang)}',
                                      'Step ${widget.step + 1} of $totalSteps · ${widget.recipe.titreIn(context.lang)}',
                                    )
                                  : widget.recipe.titreIn(context.lang),
                              style: theme.textTheme.labelMedium?.copyWith(color: p.leafDeep),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Text(
                    context.t(
                      'Les réponses viennent seulement de la fiche${cook == null ? '' : ' de $cook'} et de ses précisions. '
                          'Tes questions, sans ton nom, sont relues par la cuisinière pour améliorer l’app.',
                      'Answers only come from ${cook == null ? 'the recipe' : '$cook’s recipe'} and the cook’s notes. '
                          'Your questions, without your name, are reviewed by the cook to improve the app.',
                    ),
                    style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                  ),
                ],
              ),
            ),
            const Divider(),
            Flexible(
              child: ListView(
                controller: _scroll,
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                children: [
                  if (_exchanges.isEmpty && !_busy && _pendingQuestion == null) ...[
                    Text(
                      context.t('Idées de questions', 'Suggested questions'),
                      style: theme.textTheme.labelMedium?.copyWith(color: p.muted),
                    ),
                    const SizedBox(height: 10),
                    for (final starter in starters)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _StarterCard(
                          icon: starter.icon,
                          title: starter.title,
                          subtitle: starter.subtitle,
                          onTap: () => _send(starter.title),
                        ),
                      ),
                  ],
                  for (final exchange in _exchanges) ...[
                    ChatBubble(
                      mine: true,
                      child: Text(exchange.question, style: theme.textTheme.bodyLarge?.copyWith(color: p.onLeaf)),
                    ),
                    _AnswerBubble(
                      answer: exchange.answer,
                      recipe: widget.recipe,
                      currentStep: widget.step,
                      onListen: () => _speaker.speak(spokenStep(exchange.answer.reponse, context.lang), context.lang),
                      onGoToStep: (step) {
                        Navigator.of(context).pop();
                        widget.onGoToStep(step);
                      },
                      onStartTimer: (step, seconds) {
                        Navigator.of(context).pop();
                        widget.onStartTimer(step, seconds);
                      },
                    ),
                  ],
                  if (_pendingQuestion case final pending?)
                    ChatBubble(
                      mine: true,
                      child: Text(pending, style: theme.textTheme.bodyLarge?.copyWith(color: p.onLeaf)),
                    ),
                  if (_busy) ThinkingIndicator(label: context.t('Lecture de la fiche…', 'Reading the recipe…')),
                  if (_error case final error?)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Semantics(
                        liveRegion: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(color: p.chiliSoft, borderRadius: BorderRadius.circular(14)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            child: Text(error, style: theme.textTheme.bodyMedium?.copyWith(color: p.chili)),
                          ),
                        ),
                      ),
                    ),
                  if (_limit) const Padding(padding: EdgeInsets.only(top: 10), child: UpgradeButton()),
                ],
              ),
            ),
            ChatComposer(
              controller: _question,
              enabled: !_busy,
              hintText: _listening
                  ? context.t('Je t’écoute…', 'I’m listening…')
                  : context.t('Écris ou dicte ta question', 'Type or say your question'),
              sendTooltip: context.t('Envoyer', 'Send'),
              onChanged: (_) => _byVoice = false,
              onSend: _send,
              trailingExtra: IconButton.filledTonal(
                tooltip: _listening
                    ? context.t('Arrêter la dictée', 'Stop dictation')
                    : context.t('Poser la question à voix haute', 'Ask out loud'),
                isSelected: _listening,
                onPressed: _busy ? null : _listen,
                style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
                icon: Icon(_listening ? Icons.stop : Icons.mic_none, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StarterCard extends StatelessWidget {
  const _StarterCard({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            spacing: 12,
            children: [
              LeadIcon(icon: icon, color: p.leaf),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 2,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: p.muted)),
                  ],
                ),
              ),
              Icon(Icons.north_east, size: 16, color: p.muted),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnswerBubble extends StatelessWidget {
  const _AnswerBubble({
    required this.answer,
    required this.recipe,
    required this.currentStep,
    required this.onListen,
    required this.onGoToStep,
    required this.onStartTimer,
  });

  final AgentAnswer answer;
  final Recipe recipe;
  final int currentStep;
  final VoidCallback onListen;
  final void Function(int step) onGoToStep;
  final void Function(int? step, int seconds) onStartTimer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final step = answer.etape;
    return Semantics(
      liveRegion: true,
      child: ChatBubble(
        mine: false,
        // The answer reads first in the code as on screen; the footer holds its actions.
        // ignore: sort_child_properties_last
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Text(answer.reponse, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.4)),
            if (answer.fromNotes)
              MetaPill(
                icon: Icons.verified_outlined,
                tone: PillTone.good,
                label: context.t('Précision ajoutée par la cuisinière', 'Note added by the cook'),
              ),
            if (answer.demo)
              MetaPill(icon: Icons.science_outlined, label: context.t('Réponse de démonstration', 'Demo answer')),
          ],
        ),
        footer: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: onListen,
              icon: const Icon(Icons.volume_up_outlined, size: 18),
              label: Text(context.t('Écouter', 'Listen')),
              style: TextButton.styleFrom(foregroundColor: p.leaf),
            ),
            if (answer.minuteur case final seconds?)
              TextButton.icon(
                onPressed: () => onStartTimer(answer.etape, seconds),
                icon: const Icon(Icons.timer_outlined, size: 18),
                label: Text(context.t('Lancer ${formatTimer(seconds)}', 'Start ${formatTimer(seconds)}')),
                style: TextButton.styleFrom(foregroundColor: p.leafDeep),
              ),
            if (step != null && step != currentStep)
              TextButton.icon(
                onPressed: () => onGoToStep(step),
                icon: const Icon(Icons.arrow_forward, size: 18),
                label: Text(context.t('Aller à l’étape ${step + 1}', 'Go to step ${step + 1}')),
                style: TextButton.styleFrom(foregroundColor: p.leafDeep),
              ),
            if (answer.horsFiche) ReportButton(recipe: recipe, etape: currentStep),
          ],
        ),
      ),
    );
  }
}
