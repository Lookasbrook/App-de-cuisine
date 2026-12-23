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
import '../../sent.dart';
import '../data/interview_repository.dart';

/// Where a cook tells, by voice first, how she makes a recipe: short questions, then a note she confirms, saved into
/// `recettes/{id}/notes`. Her words on screen, never ours: no « AI », « note » or « draft ».
class CookInterviewScreen extends ConsumerWidget {
  const CookInterviewScreen({super.key, required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Comment tu la prépares', 'How you make it'))),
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
                'Cette recette n’est pas encore dans l’app. Envoie-la d’abord : on en parlera ensuite.',
                'This recipe isn’t in the app yet. Send it first: we’ll talk about it next.',
              ),
              actions: [
                FilledButton(
                  onPressed: () => context.push('/ressource/recette/${recipe.id}'),
                  child: Text(context.t('Ouvrir ma recette', 'Open my recipe')),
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
    var waiting = false;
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
        _reply = InterviewReply(question: reply.question, versionRecette: reply.versionRecette, demo: reply.demo);
      });
      waiting = statut == 'en_attente';
      // An admin's own words count at once: nothing to wait for.
      if (!waiting) showMessage(context, context.t('C’est ajouté. Merci !', 'Added. Thank you!'));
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
    if (!waiting || !mounted) return;
    // The question read aloud would cover the good news.
    unawaited(_speaker.stop());
    final back = await showSentDialog(context, keepGoing: true);
    if (back && mounted) context.go('/ressource');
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
                          ? context.t('Déjà 1 explication ajoutée', '1 explanation added so far')
                          : context.t(
                              'Déjà ${active.length} explications ajoutées',
                              '${active.length} explanations added so far',
                            ),
                    ),
                  ),
                ),
              const SizedBox(height: 6),
              Text(
                context.t(
                  'Raconte comme tu fais chez toi, avec tes ingrédients et tes gestes. À l’œil, c’est très bien : l’app adaptera à ce que chacun a dans sa cuisine.',
                  'Tell it the way you do it at home, with your ingredients and your gestures. No exact measures needed: the app adapts to what each person has. Questions are in French.',
                ),
                style: theme.textTheme.bodyLarge?.copyWith(color: p.muted),
              ),
              if (admin)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    context.t(
                      'Par sécurité, les explications libres ne sont pas envoyées aux personnes ayant une allergie ou un régime.',
                      'For safety, free explanations are not sent to people with an allergy or a diet.',
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                  ),
                ),
              const SizedBox(height: 16),
              if (_busy)
                ThinkingIndicator(label: context.t('Je prépare ma question…', 'Getting my question ready…'))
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
                            context.t(
                              'Il manque un ingrédient dans ta recette',
                              'Your recipe is missing an ingredient',
                            ),
                            style: theme.textTheme.titleMedium?.copyWith(color: p.mangoInk),
                          ),
                          Text(
                            reply.raisonModification ??
                                context.t(
                                  'Ajoute-le dans ta recette : c’est ce qui protège les personnes allergiques.',
                                  'Add it to your recipe: that is what protects people with allergies.',
                                ),
                            style: theme.textTheme.bodyLarge?.copyWith(color: p.mangoInk),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              unawaited(_stopAudio());
                              context.push('/ressource/recette/${widget.recipe.id}');
                            },
                            icon: const Icon(Icons.edit_outlined),
                            label: Text(context.t('Ajouter l’ingrédient', 'Add the ingredient')),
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
                            context.t('Voilà ce que j’ai compris', 'Here is what I understood'),
                            style: theme.textTheme.titleMedium?.copyWith(color: p.leafDeep),
                          ),
                          if (_lastRawAnswer != null)
                            Text(
                              context.t('Ta réponse : « $_lastRawAnswer »', 'Your answer: “$_lastRawAnswer”'),
                              // Fifteen minutes of speech would push the note off the screen.
                              maxLines: 4,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                            ),
                          TextField(
                            controller: _noteController,
                            minLines: 2,
                            maxLines: 5,
                            maxLength: 600,
                            decoration: InputDecoration(
                              labelText: context.t('Tu peux corriger ici', 'You can correct it here'),
                            ),
                          ),
                          FilledButton.icon(
                            style: FilledButton.styleFrom(minimumSize: const Size(64, 60)),
                            onPressed: _savingNote ? null : _saveNote,
                            icon: const Icon(Icons.check),
                            label: Text(
                              _savingNote
                                  ? context.t('Envoi…', 'Sending…')
                                  : context.t('Oui, c’est ça : envoyer', 'Yes, that’s it: send'),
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
                          style: TextButton.styleFrom(minimumSize: const Size(48, 56)),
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
                          style: TextButton.styleFrom(minimumSize: const Size(48, 56)),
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
                                'Plus de question là-dessus. Tu peux choisir un autre sujet ci-dessous.',
                                'No more questions on this. You can pick another topic below.',
                              )
                            : context.t(
                                'Merci, tu as tout dit là-dessus ! Tu peux choisir un autre sujet ci-dessous.',
                                'Thank you, you covered it all! You can pick another topic below.',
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
              SectionTitle(
                context.t('De quoi veux-tu parler ?', 'What do you want to talk about?'),
                padding: const EdgeInsets.fromLTRB(0, 16, 0, 10),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final r in InterviewRubrique.values)
                    ChoiceChip(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
                      labelStyle: theme.textTheme.titleMedium,
                      label: _RubriqueLabel(r, notes: active.where((n) => n.rubrique == r.id).length),
                      selected: _rubrique == r,
                      onSelected: (_) => _selectRubrique(r),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(context.t('Lire les questions à voix haute', 'Read the questions aloud')),
                value: _autoRead,
                onChanged: (v) {
                  setState(() => _autoRead = v);
                  if (!v) _speaker.stop();
                },
              ),
              const SizedBox(height: 8),
              _RecipePeek(widget.recipe),
              const SizedBox(height: 18),
              SectionTitle(
                context.t('Ce que tu as déjà expliqué', 'What you have explained so far'),
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 8),
              ),
              switch (notesAsync) {
                AsyncValue(hasValue: true, :final value!) when value.isEmpty => Text(
                  context.t(
                    'Rien encore. Commence par la question ci-dessus.',
                    'Nothing yet. Start with the question above.',
                  ),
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
                                  if (!note.approved) SentStatus(note.statut),
                                  if (!note.isCurrentFor(widget.recipe.version))
                                    MetaPill(
                                      icon: Icons.history,
                                      tone: PillTone.urgent,
                                      label: context.t(
                                        'La recette a changé depuis : à redire',
                                        'The recipe has changed since: tell it again',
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
                  context.t('Impossible de les afficher pour l’instant.', 'They can’t be shown right now.'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
                _ => const LinearProgressIndicator(minHeight: 2),
              },
            ],
          ),
        ),
        ListenableBuilder(
          listenable: Listenable.merge([_recorder, _answerController]),
          builder: (context, _) {
            final recording = _recorder.recording;
            final answered = !recording && !_busy && _answerController.text.trim().isNotEmpty;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Someone who types needs the room, unless the microphone is open.
                if (recording || !widget.typing)
                  _RecordingBar(
                    recorder: _recorder,
                    onToggle: _busy ? null : _toggleMic,
                    onSend: answered && !_savingNote ? _sendAnswer : null,
                  ),
                ChatComposer(
                  controller: _answerController,
                  enabled: !_busy,
                  readOnly: recording,
                  maxLength: _maxAnswer,
                  hintText: recording
                      ? context.t('Je t’écoute…', 'Listening…')
                      : context.t('Tu peux aussi écrire ici', 'You can also type here, in French'),
                  sendTooltip: context.t('Envoyer', 'Send'),
                  onSend: _sendAnswer,
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

/// The voice comes first: one large microphone in the middle, then one large button to send what was said.
class _RecordingBar extends StatelessWidget {
  const _RecordingBar({required this.recorder, required this.onToggle, required this.onSend});

  final VoiceRecorder recorder;
  final VoidCallback? onToggle;

  /// Null while there is nothing to send.
  final VoidCallback? onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final recording = recorder.recording;
    return Material(
      color: recording ? p.mangoSoft : p.card,
      shape: Border(top: BorderSide(color: p.line)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (recording) Center(child: RecordingTimer(elapsed: recorder.elapsed)),
            if (recorder.notice case final notice?) RecordingNoticeText(notice),
            // Smaller once there is an answer to send: the next thing to do is the button below.
            Center(
              child: BigMicButton(recording: recording, onPressed: onToggle, size: onSend == null ? 88 : 56),
            ),
            if (onSend != null)
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(64, 60)),
                onPressed: onSend,
                icon: const Icon(Icons.send_outlined),
                label: Text(context.t('Envoyer ma réponse', 'Send my answer')),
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
