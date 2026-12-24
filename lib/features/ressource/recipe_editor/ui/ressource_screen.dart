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
import '../../sent.dart';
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
          // A cook finds these two in plain words at the bottom of her Studio.
          if (!cookOnly) ...[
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
          ] else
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
                if (cookOnly) ...[_CookWelcomeBanner(name: profile?.nom ?? '')],
                const _MyContributions(),
                _CuisineStep(managed: managed, selected: cuisine),
                const SizedBox(height: 16),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(64, 76),
                    textStyle: Theme.of(context).textTheme.titleMedium,
                  ),
                  onPressed: () => context.push('/ressource/recette/nouvelle?cuisine=${cuisine.id}&voix=1'),
                  icon: const Icon(Icons.mic, size: 30),
                  label: Text(
                    context.t('Raconter une nouvelle recette (à la voix)', 'Tell a new recipe (by voice)'),
                    textAlign: TextAlign.center,
                  ),
                ),
                SectionTitle(context.t('Mes recettes', 'My recipes')),
                _RecipeList(cuisine),
                if (cookOnly) const _OtherTasks(),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          Text(greeting, style: theme.textTheme.titleLarge?.copyWith(color: p.onHero)),
          Text(
            context.t(
              'Raconte tes recettes avec ta voix, comme tu les fais chez toi. On s’occupe du reste.',
              'Tell your recipes with your voice, the way you make them at home. We take care of the rest.',
            ),
            style: theme.textTheme.bodyLarge?.copyWith(color: p.heroSub),
          ),
        ],
      ),
    );
  }
}

/// First gesture: everything below is about this country.
class _CuisineStep extends ConsumerWidget {
  const _CuisineStep({required this.managed, required this.selected});

  final List<Cuisine> managed;
  final Cuisine selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(
        managed.length < 2 ? context.t('Ton pays', 'Your country') : context.t('Choisis le pays', 'Pick the country'),
        padding: const EdgeInsets.fromLTRB(0, 24, 0, 6),
      ),
      if (managed.length < 2)
        Text('${selected.drapeau} ${selected.nomIn(context.lang)}', style: Theme.of(context).textTheme.titleMedium)
      else
        CuisineSelector(managed: managed, selected: selected, padding: const EdgeInsets.symmetric(vertical: 4)),
    ],
  );
}

/// Flags and names on one line to swipe: ten countries take no more room than two. Nothing to choose: nothing shown.
class CuisineSelector extends ConsumerStatefulWidget {
  const CuisineSelector({
    super.key,
    required this.managed,
    required this.selected,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
  });

  final List<Cuisine> managed;
  final Cuisine selected;
  final EdgeInsets padding;

  @override
  ConsumerState<CuisineSelector> createState() => _CuisineSelectorState();
}

class _CuisineSelectorState extends ConsumerState<CuisineSelector> {
  final _selectedKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Coming back, the chosen country can be far along the line. Only this line moves, never the page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final chip = _selectedKey.currentContext;
      final box = chip?.findRenderObject();
      if (chip == null || box == null) return;
      Scrollable.of(chip).position.ensureVisible(box, alignment: 0.5);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.managed.length < 2) return const SizedBox.shrink();
    final style = Theme.of(context).textTheme.titleMedium;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: widget.padding,
      child: Row(
        spacing: 8,
        children: [
          for (final cuisine in widget.managed)
            KeyedSubtree(
              key: cuisine.id == widget.selected.id ? _selectedKey : ValueKey(cuisine.id),
              child: ChoiceChip(
                // At least 56 high: a large target for any finger.
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 18),
                labelStyle: style,
                label: Text('${cuisine.drapeau} ${cuisine.nomIn(context.lang)}'),
                selected: cuisine.id == widget.selected.id,
                onSelected: (_) => ref.selectCuisine(cuisine.id),
              ),
            ),
        ],
      ),
    );
  }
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
    final p = context.palette;
    final title = SectionTitle(
      context.t('Ce que j’ai envoyé', 'What I have sent'),
      padding: const EdgeInsets.fromLTRB(0, 20, 0, 10),
    );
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
    final all = contributions.value ?? const <Contribution>[];
    if (all.isEmpty) return const SizedBox.shrink();
    // What waits first, the latest on top in each group.
    final sent = [...all.where((c) => c.isPending), ...all.where((c) => !c.isPending)];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sent.first.isPending)
                ColoredBox(
                  color: p.mangoSoft,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 10,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(color: p.mango, borderRadius: BorderRadius.circular(999)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            child: Text(
                              context.t('En attente', 'Pending'),
                              style: theme.textTheme.titleMedium?.copyWith(color: p.onMango),
                            ),
                          ),
                        ),
                        Text(receivedText(context), style: theme.textTheme.bodyLarge?.copyWith(color: p.mangoInk)),
                      ],
                    ),
                  ),
                ),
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
              _all
                  ? context.t('Voir moins', 'See less')
                  : context.t('Tout voir (${sent.length})', 'See all (${sent.length})'),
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
                ? [context.t('Mon explication', 'My explanation'), ?rubrique].join(' · ')
                : context.t('Ma recette', 'My recipe'),
            style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
          ),
          if (c.isNote && c.texte.isNotEmpty)
            Text(c.texte, maxLines: 2, overflow: TextOverflow.ellipsis, style: theme.textTheme.bodyLarge),
          SentStatus(c.statut),
          if (c.statut == Contribution.refused && c.commentaire.isNotEmpty)
            Text(context.t('« ${c.commentaire} »', '“${c.commentaire}”'), style: theme.textTheme.bodyLarge),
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
          message: context.t('Aucune recette pour ${cuisine.nom}.', 'No recipes for ${cuisine.nomIn(Lang.en)} yet.'),
          actions: [
            OutlinedButton(
              onPressed: () => context.push('/ressource/recette/nouvelle?cuisine=${cuisine.id}'),
              child: Text(context.t('Écrire une recette', 'Write a recipe')),
            ),
          ],
        );
      }
      final count = Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.muted);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (title, group) in [
            (context.t('Pas encore dans l’app', 'Not in the app yet'), recipes.where((r) => !r.validee).toList()),
            (context.t('Dans l’app', 'In the app'), recipes.where((r) => r.validee).toList()),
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

/// What people ask of a cook, in plain words. After her recipes: it can wait.
class _OtherTasks extends StatelessWidget {
  const _OtherTasks();

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SectionTitle(context.t('Quand tu as le temps', 'When you have time')),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final (title, path) in [
              (
                context.t('Vérifier les réponses de l’assistant', 'Check the assistant’s answers'),
                '/ressource/assistant',
              ),
              (
                context.t('Problèmes signalés dans mes recettes', 'Problems reported in my recipes'),
                '/ressource/signalements',
              ),
            ])
              ListTile(
                minTileHeight: 60,
                title: Text(title),
                trailing: Icon(Icons.chevron_right, color: context.palette.muted),
                onTap: () => context.push(path),
              ),
          ],
        ),
      ),
    ],
  );
}

/// A recipe and the one thing to do with it: explain it once in the app, tell it or send it before that.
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
      // Already in the Studio: the card at the top now says it too.
      if (mounted) showMessage(context, receivedText(context));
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
    final untold = recipe.ingredients.isEmpty && recipe.etapes.isEmpty;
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
                              ? context.t('Visible dans l’app', 'Shown in the app')
                              : context.t('Pas encore visible dans l’app', 'Not shown in the app yet'),
                          style: theme.textTheme.bodyMedium?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: p.muted),
                ],
              ),
              if (sent && !recipe.validee)
                const Align(alignment: AlignmentDirectional.centerStart, child: SentStatus(Contribution.pending))
              // The interview needs a recipe already in the app; one with only a title is told from the start.
              else if (recipe.validee || untold)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 60)),
                  onPressed: () => recipe.validee
                      ? context.push('/ressource/recette/${recipe.id}/affiner')
                      : context.push('/ressource/recette/${recipe.id}?voix=1'),
                  icon: const Icon(Icons.mic),
                  label: Text(
                    context.t('Expliquer comment je la prépare (vocal)', 'Explain how I make it (voice)'),
                    textAlign: TextAlign.center,
                  ),
                )
              // An admin publishes from the editor: nobody to ask.
              else if (!admin)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 60)),
                  onPressed: _busy ? null : _submit,
                  icon: const Icon(Icons.send_outlined),
                  label: Text(context.t('Envoyer ma recette', 'Send my recipe')),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
