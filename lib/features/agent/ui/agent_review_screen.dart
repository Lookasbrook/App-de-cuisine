import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../ressource/managed_cuisines.dart';
import '../../ressource/recipe_editor/ui/ressource_screen.dart';
import '../data/agent_repository.dart';

/// The cook rates what the agent answered about their recipes. Each verdict makes the agent better:
/// a correction becomes a note it reads from then on, and every rated answer joins its test list.
class AgentReviewScreen extends ConsumerWidget {
  const AgentReviewScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: Text(context.t('Réponses de l’assistant', 'Assistant answers'))),
    body: PageBody(
      maxWidth: 800,
      child: AsyncView(
        value: ref.watch(managedCuisinesProvider),
        onRetry: () => ref.invalidate(cuisinesProvider),
        builder: (managed) {
          final cuisine = ref.currentCuisine(managed);
          if (cuisine == null) {
            return MessageView(
              icon: Icons.forum_outlined,
              message: context.t('Aucune cuisine ne t’est encore confiée.', 'No cuisine has been given to you yet.'),
            );
          }
          final provider = pendingAgentQuestionsProvider(cuisine.id);
          return Column(
            children: [
              CuisineSelector(managed: managed, selected: cuisine),
              Expanded(
                child: AsyncView(
                  value: ref.watch(provider),
                  onRetry: () => ref.invalidate(provider),
                  builder: (questions) {
                    if (questions.isEmpty) {
                      return MessageView(
                        icon: Icons.forum_outlined,
                        message: context.t(
                          'Rien à noter. Les questions posées pendant la cuisson arriveront ici.',
                          'Nothing to rate. Questions asked while cooking will show up here.',
                        ),
                      );
                    }
                    return ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            context.t(
                              'Dis si chaque réponse est juste. Ta correction sera reprise par l’assistant à la prochaine question.',
                              'Say whether each answer is right. The assistant will use your correction from the next question on.',
                            ),
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                          ),
                        ),
                        for (final question in questions) _QuestionCard(question, key: ValueKey(question.id)),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

class _QuestionCard extends ConsumerStatefulWidget {
  const _QuestionCard(this.question, {super.key});

  final AgentQuestion question;

  @override
  ConsumerState<_QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends ConsumerState<_QuestionCard> {
  final _correction = TextEditingController();
  bool _correcting = false;
  bool _busy = false;
  String? _fieldError;

  @override
  void dispose() {
    _correction.dispose();
    super.dispose();
  }

  Future<void> _rate({required bool right}) async {
    final correction = _correction.text.trim();
    if (!right && correction.length < 5) {
      return setState(
        () => _fieldError = context.t(
          'Écris la bonne réponse (5 caractères au moins).',
          'Write the right answer (at least 5 characters).',
        ),
      );
    }
    setState(() {
      _busy = true;
      _fieldError = null;
    });
    try {
      await ref
          .read(agentRepositoryProvider)
          .rate(widget.question.id, right: right, correction: right ? null : correction);
      ref.read(analyticsProvider).log('agent_note', {'verdict': right ? 'juste' : 'a_corriger'});
      if (mounted) {
        showMessage(
          context,
          right
              ? context.t('Merci, c’est noté.', 'Thanks, noted.')
              : context.t(
                  'Merci : l’assistant reprendra ta correction.',
                  'Thanks: the assistant will use your correction.',
                ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() => _busy = false);
      showMessage(context, failureText(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = widget.question;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Text(
              question.etape == null
                  ? question.recetteTitre
                  : context.t(
                      '${question.recetteTitre}, étape ${question.etape! + 1}',
                      '${question.recetteTitre}, step ${question.etape! + 1}',
                    ),
              style: theme.textTheme.titleMedium,
            ),
            Text(
              context.t('« ${question.question} »', '“${question.question}”'),
              style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: context.palette.ground, borderRadius: BorderRadius.circular(12)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    question.horsFiche
                        ? context.t(
                            'L’assistant a répondu que la fiche ne le dit pas :',
                            'The assistant said the recipe doesn’t say:',
                          )
                        : context.t('L’assistant a répondu :', 'The assistant answered:'),
                    style: theme.textTheme.labelMedium?.copyWith(color: context.palette.muted),
                  ),
                  Text(question.reponse, style: theme.textTheme.bodyLarge),
                ],
              ),
            ),
            if (_correcting)
              TextField(
                controller: _correction,
                enabled: !_busy,
                autofocus: true,
                minLines: 2,
                maxLines: 5,
                maxLength: 600,
                onChanged: (_) => _fieldError == null ? null : setState(() => _fieldError = null),
                decoration: InputDecoration(
                  labelText: context.t('La bonne réponse', 'The right answer'),
                  helperText: context.t(
                    'Elle s’ajoute à la recette comme précision.',
                    'It is added to the recipe as a note.',
                  ),
                  errorText: _fieldError,
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.end,
              children: _correcting
                  ? [
                      TextButton(
                        onPressed: _busy ? null : () => setState(() => _correcting = false),
                        child: Text(context.t('Annuler', 'Cancel')),
                      ),
                      FilledButton(
                        onPressed: _busy ? null : () => _rate(right: false),
                        child: Text(context.t('Enregistrer la correction', 'Save the correction')),
                      ),
                    ]
                  : [
                      OutlinedButton.icon(
                        onPressed: _busy ? null : () => setState(() => _correcting = true),
                        icon: const Icon(Icons.edit_outlined),
                        label: Text(context.t('À corriger', 'Needs fixing')),
                      ),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _rate(right: true),
                        icon: const Icon(Icons.check),
                        label: Text(context.t('Juste', 'Right')),
                      ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}
