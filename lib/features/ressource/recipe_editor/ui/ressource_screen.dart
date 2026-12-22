import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/theme.dart';
import '../../../../core/analytics/analytics.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../cuisine_choice/data/cuisine_repository.dart';
import '../../../cuisine_choice/domain/cuisine.dart';
import '../../../recipe/data/recipe_repository.dart';
import '../../../recipe/domain/recipe.dart';
import '../../managed_cuisines.dart';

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Mes recettes'),
      actions: [
        TextButton.icon(
          onPressed: () => context.push('/ressource/signalements'),
          icon: const Icon(Icons.flag_outlined),
          label: const Text('Signalements'),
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
            return const MessageView(
              icon: Icons.menu_book_outlined,
              message: 'Aucune cuisine ne t’est encore confiée.',
            );
          }
          return Column(
            children: [
              CuisineSelector(managed: managed, selected: cuisine),
              Expanded(child: _RecipeList(cuisine)),
            ],
          );
        },
      ),
    ),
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

class _RecipeList extends ConsumerWidget {
  const _RecipeList(this.cuisine);

  final Cuisine cuisine;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void create() => context.push('/ressource/recette/nouvelle?cuisine=${cuisine.id}');
    return AsyncView<List<Recipe>>(
      value: ref.watch(cuisineRecipesProvider(cuisine.id)),
      onRetry: () => ref.invalidate(cuisineRecipesProvider(cuisine.id)),
      builder: (recipes) => recipes.isEmpty
          ? MessageView(
              icon: Icons.menu_book_outlined,
              message: 'Aucune recette pour ${cuisine.nom}.',
              actions: [FilledButton(onPressed: create, child: const Text('Créer une recette'))],
            )
          : Builder(
              builder: (context) {
                final theme = Theme.of(context);
                final drafts = recipes.where((r) => !r.validee).toList();
                final published = recipes.where((r) => r.validee).toList();
                Widget row(Recipe recipe) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => context.push('/ressource/recette/${recipe.id}'),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
                      child: Row(
                        spacing: 14,
                        children: [
                          IconBadge(
                            icon: recipe.validee ? Icons.verified_outlined : Icons.edit_note,
                            background: recipe.validee ? context.palette.leafSoft : context.palette.mangoSoft,
                            foreground: recipe.validee ? context.palette.leaf : context.palette.mangoInk,
                            size: 44,
                          ),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 2,
                              children: [
                                Text(recipe.titre, style: theme.textTheme.titleMedium),
                                Text(
                                  recipe.validee
                                      ? 'Validée par ${recipe.valideeParNom ?? ''}'
                                      : 'Brouillon, invisible dans l’app',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          Icon(Icons.chevron_right, color: context.palette.muted),
                        ],
                      ),
                    ),
                  ),
                );
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                        children: [
                          if (drafts.isNotEmpty) ...[
                            SectionTitle(
                              'Brouillons',
                              trailing: Text(
                                '${drafts.length}',
                                style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted),
                              ),
                            ),
                            for (final r in drafts) row(r),
                          ],
                          if (published.isNotEmpty) ...[
                            SectionTitle(
                              'Publiées',
                              trailing: Text(
                                '${published.length}',
                                style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted),
                              ),
                            ),
                            for (final r in published) row(r),
                          ],
                        ],
                      ),
                    ),
                    BottomAction(
                      child: FilledButton.icon(
                        onPressed: create,
                        icon: const Icon(Icons.add),
                        label: const Text('Créer une recette'),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }
}
