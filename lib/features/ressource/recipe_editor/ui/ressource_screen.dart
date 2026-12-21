import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/analytics.dart';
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
              message: "Aucune cuisine ne t'est encore confiée.",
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
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  onPressed: create,
                  icon: const Icon(Icons.add),
                  label: const Text('Créer une recette'),
                ),
                const SizedBox(height: 16),
                for (final recipe in recipes)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Card(
                      child: ListTile(
                        title: Text(recipe.titre),
                        subtitle: Text(
                          recipe.validee
                              ? 'Validée par ${recipe.valideeParNom ?? ''}'
                              : 'Brouillon, invisible dans l’app',
                        ),
                        leading: Icon(
                          recipe.validee ? Icons.check_circle : Icons.edit_note,
                          color: recipe.validee ? Theme.of(context).colorScheme.primary : null,
                        ),
                        onTap: () => context.push('/ressource/recette/${recipe.id}'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
