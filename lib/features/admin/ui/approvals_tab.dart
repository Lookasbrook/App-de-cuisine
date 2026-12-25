import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../ressource/interview/data/interview_repository.dart';
import '../data/contribution_repository.dart';
import 'admin_frame.dart';

/// `/admin/approbations`: the queue in the admin space.
class ApprovalsScreen extends StatelessWidget {
  const ApprovalsScreen({super.key});

  @override
  Widget build(BuildContext context) => const AdminFrame(page: AdminPage.approvals, child: ApprovalsTab());
}

/// What the cooks sent: nothing reaches the AI, or the app, before the admin has read it here.
class ApprovalsTab extends ConsumerWidget {
  const ApprovalsTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView(
    value: ref.watch(pendingContributionsProvider),
    onRetry: () => ref.invalidate(pendingContributionsProvider),
    builder: (pending) => pending.isEmpty
        ? MessageView(
            icon: Icons.inbox_outlined,
            message: context.t('Rien à approuver pour l’instant.', 'Nothing to approve for now.'),
          )
        : ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [for (final c in pending) _ContributionCard(c, key: ValueKey(c.id))],
          ),
  );
}

class _ContributionCard extends ConsumerStatefulWidget {
  const _ContributionCard(this.contribution, {super.key});

  final Contribution contribution;

  @override
  ConsumerState<_ContributionCard> createState() => _ContributionCardState();
}

/// Kept alive: a corrected note must survive scrolling to the next card.
class _ContributionCardState extends ConsumerState<_ContributionCard> with AutomaticKeepAliveClientMixin {
  /// Same limits as the server.
  static const _minNote = 5;
  static const _maxNote = 600;
  static const _maxComment = 400;

  late final _text = TextEditingController(text: widget.contribution.texte);
  bool _busy = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _decide({required bool approve, String comment = ''}) async {
    final c = widget.contribution;
    final text = _text.text.trim();
    // Read before the wait: the card leaves the list as soon as it is handled.
    final analytics = ref.read(analyticsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final done = switch ((approve, c.isNote)) {
      (true, true) => context.t('Note ajoutée à l’IA.', 'Note added to the AI.'),
      (true, false) => context.t('Recette publiée.', 'Recipe published.'),
      (false, _) => context.t('Contribution refusée.', 'Contribution turned down.'),
    };
    setState(() => _busy = true);
    try {
      await ref
          .read(contributionRepositoryProvider)
          .review(
            c.id,
            approve: approve,
            texte: approve && c.isNote && text != c.texte.trim() ? text : null,
            commentaire: comment.isEmpty ? null : comment,
          );
      analytics.log('contribution_traitee', {'type': c.type, 'decision': approve ? 'approuver' : 'refuser'});
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(done)));
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refuse() async {
    var comment = '';
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Refuser cette contribution ?', 'Turn down this contribution?')),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Text(
                widget.contribution.isNote
                    ? context.t('L’IA ne lira pas cette note.', 'The AI will not read this note.')
                    : context.t(
                        'La recette reste telle quelle : la cuisinière peut la corriger et la soumettre de nouveau.',
                        'The recipe stays as it is: the cook can correct it and submit it again.',
                      ),
              ),
              TextField(
                onChanged: (words) => comment = words.trim(),
                maxLength: _maxComment,
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: context.t('Un mot pour la cuisinière', 'A word for the cook'),
                  helperText: context.t('Facultatif. Elle le lira dans son Studio.', 'Optional. Shown in her Studio.'),
                  helperMaxLines: 2,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Confirmer le refus', 'Turn down')),
          ),
        ],
      ),
    );
    if (sure == true && mounted) await _decide(approve: false, comment: comment);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final c = widget.contribution;
    final theme = Theme.of(context);
    final p = context.palette;
    final rubrique = InterviewRubrique.fromId(c.rubrique)?.labelIn(context.lang);
    final step = c.etape;
    final cook = c.auteurNom.isEmpty ? context.t('Cuisinière sans nom', 'Unnamed cook') : c.auteurNom;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(c.recetteTitre, style: theme.textTheme.titleLarge),
                Text(
                  [
                    cook,
                    c.isNote ? context.t('Note', 'Note') : context.t('Recette soumise', 'Submitted recipe'),
                    ?rubrique,
                    if (step != null) context.t('Étape ${step + 1}', 'Step ${step + 1}'),
                  ].join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            if (c.isNote) ...[
              _VersionWarning(c),
              if (c.question.isNotEmpty)
                Text(
                  context.t('Question : ${c.question}', 'Question: ${c.question}'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                ),
              TextField(
                controller: _text,
                enabled: !_busy,
                minLines: 2,
                maxLines: 8,
                maxLength: _maxNote,
                decoration: InputDecoration(labelText: context.t('Note (modifiable)', 'Note (editable)')),
              ),
            ] else
              Text(
                context.t(
                  'Lis la fiche avant d’approuver : elle sera publiée dans l’app.',
                  'Read the recipe before approving: it will be published in the app.',
                ),
                style: theme.textTheme.bodyMedium,
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () => context.push('/ressource/recette/${c.recetteId}'),
                icon: const Icon(Icons.menu_book_outlined),
                label: Text(context.t('Ouvrir la recette', 'Open the recipe')),
              ),
            ),
            ListenableBuilder(
              listenable: _text,
              builder: (context, _) => FilledButton.icon(
                onPressed: _busy || (c.isNote && _text.text.trim().length < _minNote)
                    ? null
                    : () => _decide(approve: true),
                icon: const Icon(Icons.check),
                label: Text(context.t('Approuver (ajouter à l’IA)', 'Approve (add to the AI)')),
              ),
            ),
            OutlinedButton(onPressed: _busy ? null : _refuse, child: Text(context.t('Refuser', 'Turn down'))),
          ],
        ),
      ),
    );
  }
}

/// The recipe changed after the note was written: the AI only reads the notes of the current version.
class _VersionWarning extends ConsumerWidget {
  const _VersionWarning(this.contribution);

  final Contribution contribution;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final noted = contribution.versionRecette;
    final current = ref.watch(recipeProvider(contribution.recetteId)).value?.version;
    if (noted == null || current == null || noted == current) return const SizedBox.shrink();
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.mangoSoft, borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Icon(Icons.history, color: p.mangoInk, size: context.iconSize(20)),
            Expanded(
              child: Text(
                context.t(
                  'La recette a changé depuis cette note (version $noted, maintenant $current). '
                      'Même approuvée, l’IA ne la lira pas : demande à la cuisinière de la refaire.',
                  'The recipe changed since this note (version $noted, now $current). '
                      'Even approved, the AI will not read it: ask the cook to write it again.',
                ),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.mangoInk),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
