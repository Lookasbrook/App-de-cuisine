import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/voice.dart';
import '../../recipe/domain/recipe.dart';
import '../../report/ui/report_sheet.dart';
import '../data/agent_repository.dart';

/// Opens the agent over the current step. [onGoToStep] moves cook mode to the step the answer quotes.
Future<void> showAskAgent(
  BuildContext context, {
  required Recipe recipe,
  required int step,
  required void Function(int step) onGoToStep,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => AskAgentSheet(recipe: recipe, step: step, onGoToStep: onGoToStep),
);

class AskAgentSheet extends ConsumerStatefulWidget {
  const AskAgentSheet({super.key, required this.recipe, required this.step, required this.onGoToStep});

  final Recipe recipe;
  final int step;
  final void Function(int step) onGoToStep;

  @override
  ConsumerState<AskAgentSheet> createState() => _AskAgentSheetState();
}

class _AskAgentSheetState extends ConsumerState<AskAgentSheet> {
  final _question = TextEditingController();
  // Read once here: dispose must stop them when ref can no longer be read.
  late final Speaker _speaker;
  late final Dictation _dictation;
  bool _listening = false;
  bool _busy = false;

  /// A question asked by voice gets its answer read aloud: the hands are usually busy.
  bool _byVoice = false;
  AgentAnswer? _answer;
  String? _error;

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
    super.dispose();
  }

  Future<void> _listen() async {
    if (_listening) {
      await _dictation.stop();
      return setState(() => _listening = false);
    }
    final lang = context.lang;
    await _speaker.stop();
    if (!mounted) return;
    setState(() {
      _listening = true;
      _error = null;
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
    if (preset != null) _question.text = preset;
    final lang = context.lang;
    final analytics = ref.read(analyticsProvider)
      ..log('agent_question', {'recette': widget.recipe.id, 'voix': _byVoice ? 1 : 0});
    setState(() {
      _busy = true;
      _error = null;
      _answer = null;
    });
    try {
      final answer = await ref
          .read(agentRepositoryProvider)
          .ask(recipeId: widget.recipe.id, step: widget.step, question: question, lang: lang);
      analytics.log('agent_reponse', {'hors_fiche': answer.horsFiche ? 1 : 0, 'notes': answer.fromNotes ? 1 : 0});
      if (!mounted) return;
      setState(() => _answer = answer);
      if (_byVoice) unawaited(_speaker.speak(answer.reponse, lang));
    } catch (error) {
      final failure = Failure.from(error);
      analytics.log('agent_erreur', {'raison': failure.reason});
      if (mounted) setState(() => _error = failure.messageIn(lang));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final answer = _answer;
    final cook = widget.recipe.valideeParNom;
    final examples = [
      context.t('Je peux remplacer un ingrédient ?', 'Can I replace an ingredient?'),
      context.t('Comment savoir si c’est prêt ?', 'How do I know it’s done?'),
      context.t('Je peux préparer ça à l’avance ?', 'Can I make this ahead?'),
    ];
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            Text(context.t('Une question ?', 'A question?'), style: theme.textTheme.titleLarge),
            Text(
              context.t(
                'Je réponds seulement avec la fiche${cook == null ? '' : ' de $cook'} et ses précisions. '
                    'Tes questions, sans ton nom, sont relues par la cuisinière pour m’améliorer.',
                'I only answer from ${cook == null ? 'the recipe' : '$cook’s recipe'} and the cook’s notes. '
                    'Your questions, without your name, are reviewed by the cook to improve me.',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    controller: _question,
                    enabled: !_busy,
                    minLines: 1,
                    maxLines: 4,
                    maxLength: 300,
                    textInputAction: TextInputAction.send,
                    onChanged: (_) => _byVoice = false,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: _listening
                          ? context.t('Je t’écoute…', 'I’m listening…')
                          : context.t('Écris ou dicte ta question', 'Type or say your question'),
                      counterText: '',
                    ),
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: _listening
                      ? context.t('Arrêter la dictée', 'Stop dictation')
                      : context.t('Poser la question à voix haute', 'Ask out loud'),
                  isSelected: _listening,
                  onPressed: _busy ? null : _listen,
                  icon: Icon(_listening ? Icons.stop : Icons.mic_none),
                  constraints: const BoxConstraints.tightFor(width: 52, height: 52),
                ),
                IconButton.filled(
                  tooltip: context.t('Envoyer', 'Send'),
                  onPressed: _busy ? null : _send,
                  icon: const Icon(Icons.arrow_upward),
                  constraints: const BoxConstraints.tightFor(width: 52, height: 52),
                ),
              ],
            ),
            if (_busy)
              Row(
                spacing: 12,
                children: [
                  const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  Text(context.t('Je relis la fiche…', 'Reading the recipe…')),
                ],
              )
            else if (_error case final error?)
              Semantics(
                liveRegion: true,
                child: Text(error, style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.error)),
              )
            else if (answer != null)
              _AnswerCard(
                answer: answer,
                recipe: widget.recipe,
                currentStep: widget.step,
                onListen: () => _speaker.speak(answer.reponse, context.lang),
                onGoToStep: (step) {
                  Navigator.of(context).pop();
                  widget.onGoToStep(step);
                },
              )
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final example in examples) ActionChip(label: Text(example), onPressed: () => _send(example)),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _AnswerCard extends StatelessWidget {
  const _AnswerCard({
    required this.answer,
    required this.recipe,
    required this.currentStep,
    required this.onListen,
    required this.onGoToStep,
  });

  final AgentAnswer answer;
  final Recipe recipe;
  final int currentStep;
  final VoidCallback onListen;
  final void Function(int step) onGoToStep;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final step = answer.etape;
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 8),
        decoration: BoxDecoration(color: context.palette.ground, borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(answer.reponse, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 19, height: 1.4)),
            ),
            if (answer.fromNotes)
              Text(
                context.t('Précision ajoutée par la cuisinière', 'Note added by the cook'),
                style: theme.textTheme.labelMedium?.copyWith(color: context.palette.leaf),
              ),
            Wrap(
              spacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: onListen,
                  icon: const Icon(Icons.volume_up_outlined),
                  label: Text(context.t('Écouter', 'Listen')),
                ),
                if (step != null && step != currentStep)
                  TextButton.icon(
                    onPressed: () => onGoToStep(step),
                    icon: const Icon(Icons.arrow_forward),
                    label: Text(context.t('Aller à l’étape ${step + 1}', 'Go to step ${step + 1}')),
                  ),
                if (answer.horsFiche) ReportButton(recipe: recipe, etape: currentStep),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
