import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/l10n/lang.dart';
import '../../../../app/theme.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/voice.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../../core/widgets/chat.dart';
import '../../../../core/widgets/ui.dart';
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
    appBar: AppBar(title: const Text('Affiner l’IA (entretien vocal)')),
    body: PageBody(
      maxWidth: 760,
      child: AsyncView(
        value: ref.watch(recipeProvider(recipeId)),
        onRetry: () => ref.invalidate(recipeProvider(recipeId)),
        builder: (recipe) {
          if (recipe == null) {
            return const MessageView(icon: Icons.menu_book_outlined, message: 'Cette recette est introuvable.');
          }
          if (!recipe.validee) {
            return MessageView(
              icon: Icons.edit_note,
              message: 'Publie d’abord cette recette pour pouvoir l’affiner avec l’IA.',
              actions: [
                FilledButton(
                  onPressed: () => context.push('/ressource/recette/${recipe.id}'),
                  child: const Text('Ouvrir la fiche'),
                ),
              ],
            );
          }
          return _InterviewBody(recipe: recipe);
        },
      ),
    ),
  );
}

class _InterviewBody extends ConsumerStatefulWidget {
  const _InterviewBody({required this.recipe});

  final Recipe recipe;

  @override
  ConsumerState<_InterviewBody> createState() => _InterviewBodyState();
}

enum _FailedOp { ask, save }

class _InterviewBodyState extends ConsumerState<_InterviewBody> {
  final _answerController = TextEditingController();
  final _noteController = TextEditingController();
  final _history = <({String question, String reponse})>[];

  late final Speaker _speaker;
  late final Dictation _dictation;

  InterviewRubrique _rubrique = InterviewRubrique.cuisson;
  InterviewReply? _reply;
  String? _lastQuestion;
  String? _lastRawAnswer;
  bool _autoRead = true;
  bool _listening = false;
  bool _busy = false;
  bool _savingNote = false;
  int _dictationSession = 0;
  String? _error;
  _FailedOp? _failedOp;

  @override
  void initState() {
    super.initState();
    _speaker = ref.read(speakerProvider);
    _dictation = ref.read(dictationProvider);
    ref.read(analyticsProvider).log('interview_cuisiniere_ouverte', {'recette': widget.recipe.id});
    WidgetsBinding.instance.addPostFrameCallback((_) => _askNext());
  }

  @override
  void dispose() {
    _dictationSession++;
    _dictation.stop();
    _speaker.stop();
    _answerController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _stopAudio() async {
    _dictationSession++;
    if (_listening && mounted) setState(() => _listening = false);
    await Future.wait([_dictation.stop(), _speaker.stop()]);
  }

  void _selectRubrique(InterviewRubrique rubrique) {
    if (_busy || _savingNote || rubrique == _rubrique) return;
    unawaited(HapticFeedback.selectionClick());
    unawaited(_stopAudio());
    setState(() {
      _rubrique = rubrique;
      _history.clear();
      _reply = null;
      _lastQuestion = null;
      _lastRawAnswer = null;
      _listening = false;
      _error = null;
      _failedOp = null;
    });
    _answerController.clear();
    _noteController.clear();
    unawaited(_askNext());
  }

  Future<void> _askNext({String? answer}) async {
    if (_busy || _savingNote) return;
    final previousQuestion = _reply?.question;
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
            history: _history,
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
      _noteController.text = next.noteProposee ?? '';
      setState(() => _reply = next);
      if (_autoRead && next.question.isNotEmpty) {
        unawaited(_speaker.speak(next.question, Lang.fr));
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _error = failureText(context, error);
          _failedOp = _FailedOp.ask;
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendAnswer() async {
    final text = _answerController.text.trim();
    if (text.isEmpty || _busy || _savingNote) return;
    if (_listening) {
      _dictationSession++;
      await _dictation.stop();
      if (mounted) setState(() => _listening = false);
    }
    await _askNext(answer: text);
  }

  Future<void> _toggleMic() async {
    if (_listening) {
      _dictationSession++;
      await _dictation.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    await _speaker.stop();
    if (!mounted) return;
    final session = ++_dictationSession;
    unawaited(HapticFeedback.selectionClick());
    setState(() {
      _listening = true;
      _error = null;
    });
    final started = await _dictation.start(
      lang: Lang.fr,
      onWords: (words, done) {
        if (!mounted || session != _dictationSession) return;
        setState(() {
          _answerController.text = words;
          if (done) _listening = false;
        });
      },
    );
    if (!started && mounted && session == _dictationSession) {
      setState(() {
        _listening = false;
        _error = 'Le micro n’est pas disponible. Autorise-le dans les réglages, ou écris ta réponse.';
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
      await ref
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
      showMessage(context, 'Précision enregistrée dans la base de vérité de l’IA.');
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

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
            children: [
              Text(widget.recipe.titre, style: theme.textTheme.headlineSmall),
              const SizedBox(height: 6),
              Text(
                'Choisis une rubrique et réponds à la voix ou par écrit : chaque précision confirmée devient une source de vérité pour l’assistant. '
                'Note : par sécurité allergènes, les notes libres ne sont pas envoyées aux personnes ayant une restriction alimentaire.',
                style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final r in InterviewRubrique.values)
                    ChoiceChip(
                      label: Text(r.label),
                      selected: _rubrique == r,
                      onSelected: (_) => _selectRubrique(r),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Lire les questions de l’IA à voix haute'),
                value: _autoRead,
                onChanged: (v) {
                  setState(() => _autoRead = v);
                  if (!v) _speaker.stop();
                },
              ),
              const SizedBox(height: 8),
              if (_busy)
                const ThinkingIndicator(label: 'L’IA analyse la recette…')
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
                            'Ingrédient manquant dans la fiche',
                            style: theme.textTheme.titleMedium?.copyWith(color: p.mangoInk),
                          ),
                          Text(
                            reply.raisonModification ??
                                'Ajoute cet ingrédient directement dans la fiche recette pour que le filtre allergènes reste fiable.',
                            style: theme.textTheme.bodyMedium?.copyWith(color: p.mangoInk),
                          ),
                          FilledButton.icon(
                            onPressed: () {
                              unawaited(_stopAudio());
                              context.push('/ressource/recette/${widget.recipe.id}');
                            },
                            icon: const Icon(Icons.edit_outlined),
                            label: const Text('Modifier la fiche recette'),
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
                            'Précision à enregistrer dans la base de vérité',
                            style: theme.textTheme.titleMedium?.copyWith(color: p.leafDeep),
                          ),
                          if (_lastRawAnswer != null)
                            Text(
                              'Ta réponse : « $_lastRawAnswer »',
                              style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                            ),
                          TextField(
                            controller: _noteController,
                            minLines: 2,
                            maxLines: 5,
                            maxLength: 600,
                            decoration: const InputDecoration(labelText: 'Note de vérité (modifiable)'),
                          ),
                          FilledButton.icon(
                            onPressed: _savingNote ? null : _saveNote,
                            icon: const Icon(Icons.verified_outlined),
                            label: Text(_savingNote ? 'Enregistrement…' : 'Enregistrer dans la base de vérité'),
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
                            if (_listening) {
                              _dictationSession++;
                              await _dictation.stop();
                              if (mounted) setState(() => _listening = false);
                            }
                            unawaited(_speaker.speak(reply.question, Lang.fr));
                          },
                          icon: const Icon(Icons.volume_up_outlined, size: 18),
                          label: const Text('Réécouter'),
                        ),
                        if (reply.demo)
                          const MetaPill(icon: Icons.science_outlined, label: 'Mode démonstration'),
                      ],
                    ),
                    child: Text(reply.question, style: theme.textTheme.bodyLarge?.copyWith(fontSize: 18, height: 1.4)),
                  )
                else
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'Cette rubrique est bien couverte ! Tu peux choisir une autre rubrique ci-dessus.',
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
                            if (op == _FailedOp.save) {
                              unawaited(_saveNote());
                            } else {
                              final pending = _answerController.text.trim();
                              unawaited(_askNext(answer: pending.isNotEmpty ? pending : null));
                            }
                          },
                          icon: const Icon(Icons.refresh, size: 18),
                          label: const Text('Réessayer'),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 18),
              const SectionTitle('Base de vérité documentée', padding: EdgeInsets.fromLTRB(0, 8, 0, 8)),
              switch (notesAsync) {
                AsyncValue(hasValue: true, :final value!) when value.isEmpty => Text(
                  'Aucune précision enregistrée pour cette recette.',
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
                                    MetaPill(icon: Icons.label_outline, label: r.label),
                                  if (note.versionRecette != null && note.versionRecette != widget.recipe.version)
                                    const MetaPill(
                                      icon: Icons.history,
                                      tone: PillTone.urgent,
                                      label: 'Version précédente · À reconfirmer',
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
                  'Impossible de charger les notes existantes.',
                  style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                ),
                _ => const LinearProgressIndicator(minHeight: 2),
              },
            ],
          ),
        ),
        ChatComposer(
          controller: _answerController,
          enabled: !_busy,
          maxLength: 1000,
          hintText: _listening ? 'Je t’écoute…' : 'Parle au micro ou écris ta précision',
          sendTooltip: 'Envoyer',
          onSend: _sendAnswer,
          trailingExtra: IconButton.filledTonal(
            tooltip: _listening ? 'Arrêter la dictée' : 'Répondre à la voix',
            isSelected: _listening,
            onPressed: _busy ? null : _toggleMic,
            style: IconButton.styleFrom(minimumSize: const Size(44, 44)),
            icon: Icon(_listening ? Icons.stop : Icons.mic_none, size: 20),
          ),
        ),
      ],
    );
  }
}
