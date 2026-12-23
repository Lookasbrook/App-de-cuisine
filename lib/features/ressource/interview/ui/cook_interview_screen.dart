import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/l10n/lang.dart';
import '../../../../app/theme.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/screen_awake.dart';
import '../../../../core/voice.dart';
import '../../../../core/voice_recorder.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../../core/widgets/chat.dart';
import '../../../../core/widgets/recording.dart';
import '../../../../core/widgets/ui.dart';
import '../../../auth/auth_providers.dart';
import '../../../auth/domain/session.dart';
import '../../../ingredients/data/ingredient_repository.dart';
import '../../../ingredients/domain/ingredient.dart';
import '../../../recipe/data/recipe_repository.dart';
import '../../../recipe/domain/recipe.dart';
import '../data/interview_repository.dart';

/// Dedicated voice-first studio where a cook chooses a topic, answers the AI's targeted questions about
/// blind spots in her recipe, and confirms distilled truth notes saved into `recettes/{id}/notes`.
class CookInterviewScreen extends ConsumerWidget {
  const CookInterviewScreen({super.key, required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Affiner l’IA (entretien vocal)', 'Refine AI (voice interview)'))),
    body: PageBody(
      maxWidth: 760,
      child: AsyncView(
        value: ref.watch(recipeProvider(recipeId)),
        onRetry: () => ref.invalidate(recipeProvider(recipeId)),
        builder: (recipe) {
          if (recipe == null) {
            return MessageView(
              icon: Icons.menu_book_outlined,
              message: context.t('Cette recette est introuvable.', 'This recipe can’t be found.'),
            );
          }
          if (!recipe.validee) {
            return MessageView(
              icon: Icons.edit_note,
              message: context.t(
                'Publie d’abord cette recette pour pouvoir l’affiner avec l’IA.',
                'Publish this recipe first to refine it with the AI.',
              ),
              actions: [
                FilledButton(
                  onPressed: () => context.push('/ressource/recette/${recipe.id}'),
                  child: Text(context.t('Ouvrir la fiche', 'Open the recipe card')),
                ),
              ],
            );
          }
          // Read here: the Scaffold hides the keyboard's height from its body.
          return _InterviewBody(recipe: recipe, typing: MediaQuery.viewInsetsOf(context).bottom > 0);
        },
      ),
    ),
  );
}

class _InterviewBody extends ConsumerStatefulWidget {
  const _InterviewBody({required this.recipe, required this.typing});

  final Recipe recipe;

  /// The keyboard is open.
  final bool typing;

  @override
  ConsumerState<_InterviewBody> createState() => _InterviewBodyState();
}

enum _FailedOp { ask, skip, save }

class _InterviewBodyState extends ConsumerState<_InterviewBody> {
  /// What the AI reads in the history for a skipped question. Always French, like the interview: the prompt
  /// (`cookInterviewPrompt`) knows these exact words.
  static const _skipped = 'Passée par la cuisinière';

  /// About fifteen minutes of speech. The server takes a little more.
  static const _maxAnswer = 15000;

  final _answerController = TextEditingController();
  final _noteController = TextEditingController();
  final _history = <({String question, String reponse})>[];

  late final Speaker _speaker;
  late final VoiceRecorder _recorder;

  InterviewRubrique _rubrique = InterviewRubrique.cuisson;
  InterviewReply? _reply;
  String? _lastQuestion;
  String? _lastRawAnswer;
  bool _autoRead = true;
  bool _busy = false;
  bool _savingNote = false;
  String? _error;
  _FailedOp? _failedOp;

  @override
  void initState() {
    super.initState();
    _speaker = ref.read(speakerProvider);
    _recorder = VoiceRecorder(
      dictation: ref.read(dictationProvider),
      awake: ref.read(screenAwakeProvider),
      text: _answerController,
      maxLength: _maxAnswer,
    );
    ref.read(analyticsProvider).log('interview_cuisiniere_ouverte', {'recette': widget.recipe.id});
    WidgetsBinding.instance.addPostFrameCallback((_) => _askNext());
  }

  @override
  void dispose() {
    _recorder.dispose();
    _speaker.stop();
    _answerController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _stopAudio() => Future.wait([_recorder.discard(), _speaker.stop()]);

  /// Changing the question erases the answer: never minutes of voice, by a slip of the finger.
  bool _keepsRecording() {
    if (!_recorder.recording) return false;
    showMessage(context, context.t('Termine d’abord l’enregistrement.', 'Finish the recording first.'));
    return true;
  }

  void _selectRubrique(InterviewRubrique rubrique) {
    if (_busy || _savingNote || rubrique == _rubrique || _keepsRecording()) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(_stopAudio());
    setState(() {
      _rubrique = rubrique;
      _history.clear();
      _reply = null;
      _lastQuestion = null;
      _lastRawAnswer = null;
      _error = null;
      _failedOp = null;
    });
    _answerController.clear();
    _noteController.clear();
    unawaited(_askNext());
  }

  /// Asks for the next question, after [answer] or, with [skip], leaving the current one unanswered.
  Future<void> _askNext({String? answer, bool skip = false}) async {
    if (_busy || _savingNote) return;
    final previous = _reply;
    final previousQuestion = previous?.question;
    final history = [
      ..._history,
      if (skip && previousQuestion != null) (question: previousQuestion, reponse: _skipped),
    ];
    setState(() {
      _busy = true;
      _error = null;
      _failedOp = null;
    });
    try {
      final next = await ref
          .read(interviewRepositoryProvider)
          .ask(
            recipeId: widget.recipe.id,
            rubrique: _rubrique,
            history: history,
            currentQuestion: answer != null && previousQuestion != null && previousQuestion.isNotEmpty
                ? previousQuestion
                : null,
            answer: answer,
          );
      if (!mounted) return;
      if (answer != null) {
        _answerController.clear();
        if (previousQuestion != null && previousQuestion.isNotEmpty) {
          _history.add((question: previousQuestion, reponse: answer));
          _lastQuestion = previousQuestion;
          _lastRawAnswer = answer;
        }
      }
      if (skip && previous != null) {
        ref.read(analyticsProvider).log('interview_question_passee', {'rubrique': _rubrique.id});
        _history.add(history.last);
        // Written for the question left aside.
        _answerController.clear();
        // Only the question changes: a note not saved yet, or a missing ingredient, stays on screen.
        setState(
          () => _reply = InterviewReply(
            question: next.question,
            noteProposee: previous.noteProposee,
            etape: previous.etape,
            modifierRecette: previous.modifierRecette,
            raisonModification: previous.raisonModification,
            // That note is about the recipe as it was then: the server refuses it if the recipe has changed.
            versionRecette: previous.noteProposee != null ? previous.versionRecette : next.versionRecette,
            demo: next.demo,
          ),
        );
      } else {
        _noteController.text = next.noteProposee ?? '';
        setState(() => _reply = next);
      }
      if (_autoRead && next.question.isNotEmpty) {
        unawaited(_speaker.speak(next.question, Lang.fr));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = failureText(context, error);
          _failedOp = skip ? _FailedOp.skip : _FailedOp.ask;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendAnswer() async {
    if (_busy || _savingNote) return;
    // The last words arrive while it stops: read the answer after.
    await _recorder.stop();
    if (!mounted) return;
    final text = _answerController.text.trim();
    if (text.isEmpty) return;
    _recorder.clearNotice();
    await _askNext(answer: text);
  }

  Future<void> _skipQuestion() async {
    if (_busy || _savingNote || _keepsRecording()) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(_stopAudio());
    await _askNext(skip: true);
  }

  Future<void> _toggleMic() async {
    if (_recorder.recording) return _recorder.stop();
    if (_busy) return;
    await _speaker.stop();
    if (!mounted) return;
    unawaited(HapticFeedback.selectionClick());
    setState(() => _error = null);
    ref.read(analyticsProvider).log('interview_dictee', {'rubrique': _rubrique.id});
    final started = await _recorder.start(Lang.fr);
    if (!started && mounted) {
      setState(() {
        _error = context.t(
          'Le micro n’est pas disponible. Autorise-le dans les réglages, ou écris ta réponse.',
          'The microphone isn’t available. Allow it in Settings, or type your answer.',
        );
        _failedOp = null;
      });
    }
  }

  Future<void> _saveNote() async {
    final reply = _reply;
    final texte = _noteController.text.trim();
    if (reply == null || texte.length < 5 || _savingNote) return;
    setState(() {
      _savingNote = true;
      _error = null;
      _failedOp = null;
    });
    try {
      final statut = await ref
          .read(interviewRepositoryProvider)
          .saveNote(
            recipeId: widget.recipe.id,
            versionRecette: reply.versionRecette,
            rubrique: _rubrique,
            question: _lastQuestion ?? '',
            texte: texte,
            etape: reply.etape,
          );
      ref.read(analyticsProvider).log('interview_note_enregistree', {'rubrique': _rubrique.id});
      if (!mounted) return;
      _noteController.clear();
      setState(() {
        _lastRawAnswer = null;
        _reply = InterviewReply(
          question: reply.question,
          versionRecette: reply.versionRecette,
          demo: reply.demo,
        );
      });
      showMessage(
        context,
        statut == 'en_attente'
            ? context.t(
                'Envoyée à l’administrateur pour validation avant ajout dans l’IA.',
                'Sent to the admin for approval before it reaches the AI.',
              )
            : context.t(
                'Précision enregistrée dans la base de vérité de l’IA.',
                'Detail saved to the AI’s trusted notes.',
              ),
      );
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = failureText(context, error);
          _failedOp = _FailedOp.save;
        });
      }
    } finally {
      if (mounted) setState(() => _savingNote = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final reply = _reply;
    final notesAsync = ref.watch(recipeNotesProvider((recipeId: widget.recipe.id, cuisineId: widget.recipe.cuisineId)));
    // The assistant reads neither the notes the admin has not approved, nor those from an older version: they cover
    // nothing.
    final active = [
      for (final note in notesAsync.value ?? const <RecipeTruthNote>[])
        if (note.approved && note.isCurrentFor(widget.recipe.version)) note,
    ];
    final session = ref.watch(sessionProvider);
    final admin = session is SignedIn && session.profile.roles.admin;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              Text(widget.recipe.titre, style: theme.textTheme.headlineSmall),
              // Never a counter at zero: the list below already says there is nothing yet.
              if (active.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8, bottom: 4),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: MetaPill(
                      icon: Icons.verified_outlined,
                      tone: PillTone.good,
                      label: active.length == 1
                          ? context.t('1 précision active dans la base IA', '1 detail active in the AI notes')
                          : context.t(
                              '${active.length} précisions actives dans la base IA',
                              '${active.length} details active in the AI notes',
                            ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                context.t(
                  'Choisis une rubrique et réponds à la voix ou par écrit : chaque précision confirmée devient une source de vérité pour l’assistant'
                      '${admin ? '' : ', une fois validée par l’administrateur'}. '
                      'Note : par sécurité allergènes, les notes libres ne sont pas envoyées aux personnes ayant une restriction alimentaire.',
                  'Pick a topic and answer by voice or in writing: each detail you confirm becomes a trusted source for the assistant'
                      '${admin ? '' : ', once the admin has approved it'}. '
                      'The interview is in French. For allergy safety, free notes are not sent to people with a dietary restriction.',
                ),
                style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final r in InterviewRubrique.values)
                    ChoiceChip(
                      label: _RubriqueLabel(r, notes: active.where((n) => n.rubrique == r.id).length),
                      selected: _rubrique == r,
                      onSelected: (_) => _selectRubrique(r),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.t('Lire les questions de l’IA à voix haute', 'Read the AI’s questions aloud')),
                value: _autoRead,
                onChanged: (v) {
                  setState(() => _autoRead = v);
                  if (!v) _speaker.stop();
                },
              ),
              const SizedBox(height: 8),
              if (_busy)
                ThinkingIndicator(label: context.t('L’IA analyse la recette…', 'The AI is reading the recipe…'))
              else if (reply != null) ...[
                if (reply.modifierRecette)
                  Card(
                    color: p.mangoSoft,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Text(
                            context.t('Ingrédient manquant dans la fiche', 'Ingredient missing from the recipe card'),
                            style: theme.textTheme.titleMedium?.copyWith(color: p.mangoInk),
                          ),
                          Text(
                            reply.raisonModification ??
                                context.t(
                                  'Ajoute cet ingrédient directement dans la fiche recette pour que le filtre allergènes reste fiable.',
                                  'Add this ingredient to the recipe card itself so the allergen filter stays reliable.',
                                ),
                            style: theme.textTheme.bodyMedium?.copyWith(color: p.mangoInk),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              unawaited(_stopAudio());
                              context.push('/ressource/recette/${widget.recipe.id}');
                            },
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(context.t('Modifier la fiche recette', 'Edit the recipe card')),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (reply.noteProposee != null) ...[
                  const SizedBox(height: 10),
                  Card(
                    color: p.leafSoft.withValues(alpha: 0.45),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Text(
                            context.t(
                              'Précision à enregistrer dans la base de vérité',
                              'Detail to save to the trusted notes',
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(color: p.leafDeep),
                          ),
                          if (_lastRawAnswer != null)
                            Text(
                              context.t('Ta réponse : « $_lastRawAnswer »', 'Your answer: “$_lastRawAnswer”'),
                              // Fifteen minutes of speech would push the note off the screen.
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                            ),
                          TextField(
                            controller: _noteController,
                            minLines: 2,
                            maxLines: 5,
                            maxLength: 600,
                            decoration: InputDecoration(
                              labelText: context.t('Note de vérité (modifiable)', 'Trusted note (editable)'),
                            ),
                          ),
                          FilledButton.icon(
                            onPressed: _savingNote ? null : _saveNote,
                            icon: const Icon(Icons.verified_outlined),
                            label: Text(
                              _savingNote
                                  ? context.t('Enregistrement…', 'Saving…')
                                  : context.t('Enregistrer dans la base de vérité', 'Save to the trusted notes'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                if (reply.question.isNotEmpty)
                  ChatBubble(
                    mine: false,
                    footer: Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            // The microphone would write down the question.
                            await _recorder.stop();
                            if (!mounted) return;
                            unawaited(_speaker.speak(reply.question, Lang.fr));
                          },
                          icon: const Icon(Icons.volume_up_outlined, size: 18),
                          label: Text(context.t('Réécouter', 'Listen again')),
                        ),
                        TextButton.icon(
                          onPressed: _savingNote ? null : _skipQuestion,
                          icon: const Icon(Icons.skip_next_outlined, size: 18),
                          label: Text(context.t('Passer cette question', 'Skip this question')),
                        ),
                        if (reply.demo)
                          MetaPill(icon: Icons.science_outlined, label: context.t('Mode démonstration', 'Demo mode')),
                      ],
                    ),
                    child: Text(reply.question, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.4)),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        // Skipped questions are not coverage: never say so.
                        _history.any((h) => h.reponse == _skipped)
                            ? context.t(
                                'Plus de question pour cette rubrique. Tu peux en choisir une autre ci-dessus.',
                                'No more questions on this topic. You can pick another one above.',
                              )
                            : context.t(
                                'Cette rubrique est bien couverte ! Tu peux choisir une autre rubrique ci-dessus.',
                                'This topic is well covered! You can pick another one above.',
                              ),
                        style: theme.textTheme.bodyLarge,
                      ),
                    ),
                  ),
              ],
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Text(error, style: theme.textTheme.bodyMedium?.copyWith(color: p.chili)),
                      if (_failedOp case final op? when !_busy && !_savingNote)
                        OutlinedButton.icon(
                          onPressed: () {
                            switch (op) {
                              case _FailedOp.save:
                                unawaited(_saveNote());
                              case _FailedOp.skip:
                                unawaited(_askNext(skip: true));
                              case _FailedOp.ask:
                                final pending = _answerController.text.trim();
                                unawaited(_askNext(answer: pending.isNotEmpty ? pending : null));
                            }
                          },
                          icon: const Icon(Icons.refresh, size: 18),
                          label: Text(context.t('Réessayer', 'Try again')),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              _RecipePeek(widget.recipe),
              const SizedBox(height: 18),
              SectionTitle(
                context.t('Base de vérité documentée', 'Trusted notes so far'),
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
              ),
              switch (notesAsync) {
                AsyncValue(hasValue: true, :final value!) when value.isEmpty => Text(
                  context.t('Aucune précision enregistrée pour cette recette.', 'No details saved for this recipe yet.'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
                AsyncValue(hasValue: true, :final value!) => Column(
                  spacing: 8,
                  children: [
                    for (final note in value)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 6,
                            children: [
                              Text(note.texte, style: theme.textTheme.bodyLarge),
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                children: [
                                  if (InterviewRubrique.fromId(note.rubrique) case final r?)
                                    MetaPill(icon: Icons.label_outline, label: r.labelIn(context.lang)),
                                  if (note.pending)
                                    MetaPill(icon: Icons.hourglass_empty, label: context.t('En attente', 'Pending'))
                                  else if (!note.approved)
                                    MetaPill(icon: Icons.block, label: context.t('Refusée', 'Turned down')),
                                  if (!note.isCurrentFor(widget.recipe.version))
                                    MetaPill(
                                      icon: Icons.history,
                                      tone: PillTone.urgent,
                                      label: context.t(
                                        'Version précédente · À reconfirmer',
                                        'Earlier version · Confirm again',
                                      ),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                AsyncValue(hasError: true) => Text(
                  context.t('Impossible de charger les notes existantes.', 'Couldn’t load the existing notes.'),
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                _ => const LinearProgressIndicator(minHeight: 2),
              },
            ],
          ),
        ),
        ListenableBuilder(
          listenable: _recorder,
          builder: (context, _) {
            final recording = _recorder.recording;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Someone who types needs the room, unless the microphone is open.
                if (recording || !widget.typing) _RecordingBar(recorder: _recorder, onToggle: _busy ? null : _toggleMic),
                ChatComposer(
                  controller: _answerController,
                  enabled: !_busy,
                  readOnly: recording,
                  maxLength: _maxAnswer,
                  hintText: recording
                      ? context.t('Je t’écoute…', 'Listening…')
                      : context.t('Parle au micro ou écris ta précision', 'Speak or type your detail, in French'),
                  sendTooltip: context.t('Envoyer', 'Send'),
                  onSend: _sendAnswer,
                  trailingExtra: IconButton.filledTonal(
                    tooltip: recording
                        ? context.t('Arrêter la dictée', 'Stop dictation')
                        : context.t('Répondre à la voix', 'Answer by voice'),
                    isSelected: recording,
                    onPressed: _busy ? null : _toggleMic,
                    style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
                    icon: Icon(recording ? Icons.stop : Icons.mic_none, size: 20),
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The voice comes first: one large button, always at hand above the text.
class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.recorder, required this.onToggle});

  final VoiceRecorder recorder;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final recording = recorder.recording;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: recording ? p.mangoSoft : p.card,
        border: Border(top: BorderSide(color: p.line)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (recording) Center(child: RecordingTimer(elapsed: recorder.elapsed)),
            if (recorder.notice case final notice?) RecordingNoticeText(notice),
            FilledButton.icon(
              onPressed: onToggle,
              icon: Icon(recording ? Icons.stop : Icons.mic),
              label: Text(
                recording
                    ? context.t('Terminer l’enregistrement', 'Finish recording')
                    : context.t('Parler librement (15 min+)', 'Speak freely (15 min+)'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The recipe as people read it, to check a detail without leaving the interview.
class _RecipePeek extends ConsumerWidget {
  const _RecipePeek(this.recipe);

  final Recipe recipe;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    final theme = Theme.of(context);
    final lang = context.lang;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ExpansionTile(
        shape: const Border(),
        collapsedShape: const Border(),
        leading: const Icon(Icons.menu_book_outlined),
        title: Text(context.t('Voir la recette', 'See the recipe')),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.t('Ingrédients', 'Ingredients'), style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final i in recipe.ingredients)
            Text(
              [
                '• ${names[i.ingredientId]?.nomIn(lang) ?? capitalize(i.ingredientId.replaceAll('_', ' '))}',
                if (i.quantite > 0) formatQuantity(i.quantite, i.unite, lang),
                if (i.optionnel) context.t('facultatif', 'optional'),
              ].join(' · '),
              style: theme.textTheme.bodyLarge,
            ),
          const SizedBox(height: 12),
          Text(context.t('Étapes', 'Steps'), style: theme.textTheme.titleMedium),
          for (final (index, step) in recipe.etapes.indexed)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                [
                  '${index + 1}. ${step.textIn(lang)}',
                  if (step.minuteur case final seconds?) formatTimer(seconds),
                ].join(' · '),
                style: theme.textTheme.bodyLarge,
              ),
            ),
        ],
      ),
    );
  }
}

/// A topic and, once documented, how many notes cover it.
class _RubriqueLabel extends StatelessWidget {
  const _RubriqueLabel(this.rubrique, {required this.notes});

  final InterviewRubrique rubrique;
  final int notes;

  @override
  Widget build(BuildContext context) {
    final leaf = context.palette.leaf;
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [
        // Two lines rather than cut off, with a large text size.
        Flexible(
          child: Text(rubrique.labelIn(context.lang), softWrap: true, maxLines: 2, overflow: TextOverflow.ellipsis),
        ),
        if (notes > 0) ...[
          Icon(Icons.check_circle_outline, size: context.iconSize(16), color: leaf),
          Text(
            '$notes',
            style: TextStyle(color: leaf),
            semanticsLabel: notes == 1
                ? context.t('1 précision', '1 detail')
                : context.t('$notes précisions', '$notes details'),
          ),
        ],
      ],
    );
  }
}
