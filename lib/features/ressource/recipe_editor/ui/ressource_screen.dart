import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../admin/data/contribution_repository.dart';
import '../../../auth/auth_providers.dart';
import '../../../auth/domain/session.dart';
import '../../../cuisine_choice/data/cuisine_repository.dart';
import '../../../cuisine_choice/domain/cuisine.dart';
import '../../../recipe/data/recipe_repository.dart';
import '../../../recipe/domain/recipe.dart';
import '../../interview/data/interview_repository.dart';
import '../../managed_cuisines.dart';
import '../domain/recipe_checks.dart';
import '../../../../app/l10n/lang.dart';

/// The cook's studio: where recipes are written and refined, by voice first. Nobody cooks from here.
class RessourceScreen extends ConsumerStatefulWidget {
  const RessourceScreen({super.key});

  @override
  ConsumerState<RessourceScreen> createState() => _RessourceScreenState();
}

class _RessourceScreenState extends ConsumerState<RessourceScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('ressource_ouverte');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    final profile = session is SignedIn ? session.profile : null;
    final cookOnly = profile?.roles.isCookOnly ?? false;
    final p = context.palette;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: !cookOnly,
        titleSpacing: cookOnly ? 16 : null,
        title: Text(context.t('Studio Cuisinière', 'Cook’s studio')),
        actions: [
          IconButton(
            tooltip: context.t('Réponses de l’assistant', 'Assistant answers'),
            onPressed: () => context.push('/ressource/assistant'),
            icon: const Icon(Icons.forum_outlined),
          ),
          IconButton(
            tooltip: context.t('Signalements', 'Reports'),
            onPressed: () => context.push('/ressource/signalements'),
            icon: const Icon(Icons.flag_outlined),
          ),
          if (cookOnly)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: IconButton(
                tooltip: context.t('Mon profil', 'My profile'),
                onPressed: () => context.push('/profil'),
                icon: CircleAvatar(
                  radius: 17,
                  backgroundColor: p.mangoSoft,
                  foregroundColor: p.mangoInk,
                  child: (profile?.nom ?? '').isEmpty
                      ? const Icon(Icons.person_outline, size: 18)
                      : Text(
                          profile!.nom.characters.first.toUpperCase(),
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: p.mangoInk),
                        ),
                ),
              ),
            ),
        ],
      ),
      body: PageBody(
        maxWidth: 800,
        child: AsyncView(
          value: ref.watch(managedCuisinesProvider),
          onRetry: () => ref.invalidate(cuisinesProvider),
          builder: (managed) {
            final cuisine = ref.currentCuisine(managed);
            if (cuisine == null) {
              return MessageView(
                icon: Icons.menu_book_outlined,
                message: context.t('Aucune cuisine ne t’est encore confiée.', 'No cuisine has been given to you yet.'),
              );
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (cookOnly) ...[
                  _CookWelcomeBanner(name: profile?.nom ?? ''),
                  const SizedBox(height: 16),
                ],
                _CuisineStep(managed: managed, selected: cuisine),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: () => context.push('/ressource/recette/nouvelle?cuisine=${cuisine.id}'),
                  icon: const Icon(Icons.mic),
                  label: Text(
                    context.t('Créer une nouvelle recette (voix ou texte)', 'Create a new recipe (voice or text)'),
                  ),
                ),
                const _MyContributions(),
                SectionTitle(context.t('Mes recettes', 'My recipes')),
                _RecipeList(cuisine),
              ],
            );
          },
        ),
      ),
    );
  }
}

/// Warm editorial header shown to dedicated cook accounts so they immediately know they are in their studio.
class _CookWelcomeBanner extends StatelessWidget {
  const _CookWelcomeBanner({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final firstName = name.trim().split(RegExp(r'\s+')).firstOrNull ?? '';
    final greeting = firstName.isEmpty
        ? context.t('Bienvenue dans ton Studio', 'Welcome to your Studio')
        : context.t('Bonjour $firstName', 'Hello $firstName');
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(24)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 14,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: p.mango, borderRadius: BorderRadius.circular(14)),
            child: Icon(Icons.mic_none_rounded, color: p.onMango, size: 24),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(greeting, style: theme.textTheme.titleLarge?.copyWith(color: p.onHero)),
                Text(
                  context.t(
                    'Espace dédié à l’affinage et à la création des recettes. Parle librement à l’IA : chaque ajout est relu par l’administrateur avant d’enrichir l’assistant.',
                    'Dedicated studio for refining and adding recipes. Speak freely with the AI: every contribution is reviewed by the admin before updating the assistant.',
                  ),
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.heroSub),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Step 1: everything below is about this cuisine.
class _CuisineStep extends ConsumerWidget {
  const _CuisineStep({required this.managed, required this.selected});

  final List<Cuisine> managed;
  final Cuisine selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: 10,
    children: [
      Semantics(
        header: true,
        child: Text(
          managed.length < 2
              ? context.t('Ta cuisine', 'Your cuisine')
              : context.t('1. Choisis la cuisine', '1. Pick the cuisine'),
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final cuisine in managed)
            ChoiceChip(
              label: Text('${cuisine.drapeau} ${cuisine.nomIn(context.lang)}'),
              selected: cuisine.id == selected.id,
              onSelected: (_) => ref.selectCuisine(cuisine.id),
            ),
        ],
      ),
    ],
  );
}

class CuisineSelector extends ConsumerWidget {
  const CuisineSelector({super.key, required this.managed, required this.selected});

  final List<Cuisine> managed;
  final Cuisine selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) => managed.length < 2
      ? const SizedBox.shrink()
      : SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            spacing: 8,
            children: [
              for (final cuisine in managed)
                ChoiceChip(
                  label: Text('${cuisine.drapeau} ${cuisine.nom}'),
                  selected: cuisine.id == selected.id,
                  onSelected: (_) => ref.selectCuisine(cuisine.id),
                ),
            ],
          ),
        );
}

/// What the cook sent, and what the admin answered. Nothing sent: nothing shown.
class _MyContributions extends ConsumerStatefulWidget {
  const _MyContributions();

  @override
  ConsumerState<_MyContributions> createState() => _MyContributionsState();
}

class _MyContributionsState extends ConsumerState<_MyContributions> {
  static const _few = 3;
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final contributions = ref.watch(myContributionsProvider);
    final theme = Theme.of(context);
    final title = SectionTitle(context.t('Mes contributions envoyées', 'What I have sent'));
    if (contributions.hasError && !contributions.hasValue) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          title,
          Text(failureText(context, contributions.error!), style: theme.textTheme.bodyMedium),
          TextButton(
            onPressed: () => ref.invalidate(myContributionsProvider),
            child: Text(context.t('Réessayer', 'Try again')),
          ),
        ],
      );
    }
    final sent = contributions.value ?? const <Contribution>[];
    if (sent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        Card(
          child: Column(
            children: [
              for (final (index, c) in (_all ? sent : sent.take(_few)).indexed) ...[
                if (index > 0) const Divider(indent: 16),
                _ContributionRow(c),
              ],
            ],
          ),
        ),
        if (sent.length > _few)
          TextButton(
            onPressed: () => setState(() => _all = !_all),
            child: Text(
              _all ? context.t('Voir moins', 'See less') : context.t('Tout voir (${sent.length})', 'See all (${sent.length})'),
            ),
          ),
      ],
    );
  }
}

class _ContributionRow extends StatelessWidget {
  const _ContributionRow(this.contribution);

  final Contribution contribution;

  @override
  Widget build(BuildContext context) {
    final c = contribution;
    final theme = Theme.of(context);
    final rubrique = InterviewRubrique.fromId(c.rubrique)?.labelIn(context.lang);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Text(c.recetteTitre, style: theme.textTheme.titleMedium),
          Text(
            c.isNote
                ? [context.t('Note', 'Note'), ?rubrique].join(' · ')
                : context.t('Recette à publier', 'Recipe to publish'),
            style: theme.textTheme.bodySmall,
          ),
          if (c.isNote && c.texte.isNotEmpty)
            Text(c.texte, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyMedium),
          switch (c.statut) {
            Contribution.approved => MetaPill(
              icon: Icons.check,
              tone: PillTone.good,
              label: context.t('Approuvée', 'Approved'),
            ),
            Contribution.refused => MetaPill(icon: Icons.block, label: context.t('Refusée', 'Turned down')),
            _ => MetaPill(
              icon: Icons.hourglass_empty,
              tone: PillTone.urgent,
              label: context.t('En attente', 'Pending'),
            ),
          },
        ],
      ),
    );
  }
}

class _RecipeList extends ConsumerWidget {
  const _RecipeList(this.cuisine);

  final Cuisine cuisine;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncView<List<Recipe>>(
    value: ref.watch(cuisineRecipesProvider(cuisine.id)),
    onRetry: () => ref.invalidate(cuisineRecipesProvider(cuisine.id)),
    builder: (recipes) {
      if (recipes.isEmpty) {
        return MessageView(
          icon: Icons.menu_book_outlined,
          message: context.t('Aucune recette pour ${cuisine.nom}.', 'No recipes for ${cuisine.nom} yet.'),
          actions: [
            OutlinedButton(
              onPressed: () => context.push('/ressource/recette/nouvelle?cuisine=${cuisine.id}'),
              child: Text(context.t('Créer une recette', 'Create a recipe')),
            ),
          ],
        );
      }
      final count = Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.muted);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (title, group) in [
            (context.t('Brouillons', 'Drafts'), recipes.where((r) => !r.validee).toList()),
            (context.t('Publiées', 'Published'), recipes.where((r) => r.validee).toList()),
          ])
            if (group.isNotEmpty) ...[
              SectionTitle(
                title,
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 10),
                trailing: Text('${group.length}', style: count),
              ),
              for (final recipe in group) _RecipeCard(recipe, key: ValueKey(recipe.id)),
            ],
        ],
      );
    },
  );
}

/// A recipe and the one thing to do with it: refine it once published, submit it while a draft.
class _RecipeCard extends ConsumerStatefulWidget {
  const _RecipeCard(this.recipe, {super.key});

  final Recipe recipe;

  @override
  ConsumerState<_RecipeCard> createState() => _RecipeCardState();
}

class _RecipeCardState extends ConsumerState<_RecipeCard> {
  bool _busy = false;

  void _open() => context.push('/ressource/recette/${widget.recipe.id}');

  Future<void> _submit() async {
    final recipe = widget.recipe;
    final problems = publishProblems(
      recipe,
      // The admin who approves signs; the list of ingredients is checked in the editor.
      nom: 'admin',
      knownIngredients: {for (final i in recipe.ingredients) i.ingredientId},
      lang: context.lang,
    );
    if (problems.isNotEmpty) {
      showMessage(context, problems.first);
      return _open();
    }
    setState(() => _busy = true);
    try {
      await ref.read(contributionRepositoryProvider).submitRecipe(recipe.id);
      ref.read(analyticsProvider).log('recette_soumise');
      if (mounted) {
        showMessage(
          context,
          context.t('Envoyée à l’administrateur pour approbation.', 'Sent to the admin for approval.'),
        );
      }
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recipe = widget.recipe;
    final theme = Theme.of(context);
    final p = context.palette;
    final session = ref.watch(sessionProvider);
    final admin = session is SignedIn && session.profile.roles.admin;
    final sent = (ref.watch(myContributionsProvider).value ?? const <Contribution>[]).any(
      (c) => !c.isNote && c.isPending && c.recetteId == recipe.id,
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: _open,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Row(
                spacing: 14,
                children: [
                  LeadIcon(
                    icon: recipe.validee ? Icons.verified_outlined : Icons.edit_note,
                    color: recipe.validee ? p.leaf : p.mangoInk,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Text(recipe.titre, style: theme.textTheme.titleMedium),
                        Text(
                          recipe.validee
                              ? context.t(
                                  'Validée par ${recipe.valideeParNom ?? ''}',
                                  'Checked by ${recipe.valideeParNom ?? ''}',
                                )
                              : context.t('Brouillon, invisible dans l’app', 'Draft, not shown in the app'),
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: p.muted),
                ],
              ),
              if (recipe.validee)
                FilledButton.tonalIcon(
                  onPressed: () => context.push('/ressource/recette/${recipe.id}/affiner'),
                  icon: const Icon(Icons.mic_none),
                  label: Text(context.t('Affiner avec l’IA (vocal)', 'Refine with the AI (voice)')),
                )
              else if (sent)
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: MetaPill(
                    icon: Icons.hourglass_empty,
                    tone: PillTone.urgent,
                    label: context.t('En attente de l’admin', 'Waiting for the admin'),
                  ),
                )
              // An admin publishes from the editor: nobody to ask.
              else if (!admin)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _submit,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(context.t('Soumettre à l’admin', 'Submit to the admin')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
