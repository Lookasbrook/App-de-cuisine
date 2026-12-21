import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/navigation.dart';
import '../../../core/widgets/async_view.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../report/ui/report_sheet.dart';
import '../data/recipe_repository.dart';
import '../domain/recipe.dart';
import '../domain/shopping.dart';

const maxServings = 20;

class RecipeGone extends StatelessWidget {
  const RecipeGone({super.key});

  @override
  Widget build(BuildContext context) => MessageView(
    icon: Icons.menu_book_outlined,
    message: "Cette recette n'est plus disponible. Sa cuisinière est peut-être en train de la corriger.",
    actions: [
      FilledButton(onPressed: () => context.goFromHome('/cuisines'), child: const Text('Choisir un autre plat')),
    ],
  );
}

class RecipeScreen extends ConsumerStatefulWidget {
  const RecipeScreen({super.key, required this.recipeId});

  final String recipeId;

  @override
  ConsumerState<RecipeScreen> createState() => _RecipeScreenState();
}

class _RecipeScreenState extends ConsumerState<RecipeScreen> {
  int? _servings;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('recette_ouverte', {'recette': widget.recipeId});
  }

  void _setServings(int value) {
    setState(() => _servings = value);
    ref.read(analyticsProvider).log('portions_modifiees', {'portions': value});
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(recipeProvider(widget.recipeId)),
        onRetry: () => ref.invalidate(recipeProvider(widget.recipeId)),
        builder: (recipe) => recipe == null
            ? const RecipeGone()
            : AsyncView(
                value: ref.watch(ingredientsByIdProvider),
                onRetry: () => ref.invalidate(ingredientsProvider),
                builder: (list) => _content(recipe, list),
              ),
      ),
    ),
  );

  Widget _content(Recipe recipe, Map<String, Ingredient> list) {
    final theme = Theme.of(context);
    final servings = _servings ?? recipe.portionsDeBase;
    // The recipe stays readable when the kitchen cannot be loaded.
    final available = ref.watch(kitchenProvider).value?.available(ref.watch(clockProvider)()) ?? const <String>{};
    final groups = groupIngredients(recipe, list, available);
    final factor = servings / recipe.portionsDeBase;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Text(recipe.titre, style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text('${formatMinutes(recipe.temps)}, ${recipe.niveau.label.toLowerCase()}'),
              if (recipe.valideeParNom != null)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    spacing: 6,
                    children: [
                      Icon(Icons.verified_outlined, size: 20, color: theme.colorScheme.primary),
                      Expanded(child: Text('Validée par ${recipe.valideeParNom}')),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text('$servings portion${servings > 1 ? 's' : ''}', style: theme.textTheme.titleMedium),
                  ),
                  IconButton.filledTonal(
                    tooltip: 'Moins de portions',
                    onPressed: servings > 1 ? () => _setServings(servings - 1) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: 'Plus de portions',
                    onPressed: servings < maxServings ? () => _setServings(servings + 1) : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              if (servings != recipe.portionsDeBase)
                const Text('Les temps de cuisson sont prévus pour la quantité de départ : surveille ton plat.'),
              _group("Tu l'as", groups.owned, factor),
              _group('Supermarché', groups.supermarket, factor),
              _group('Épicerie spécialisée', groups.specialty, factor),
              const SizedBox(height: 24),
              Text('Étapes', style: theme.textTheme.titleLarge),
              for (final (index, step) in recipe.etapes.indexed)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 28, child: Text('${index + 1}', style: theme.textTheme.titleMedium)),
                      Expanded(child: Text(step.texte)),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerLeft,
                child: ReportButton(recipe: recipe),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => context.push('/recette/${recipe.id}/cuisiner'),
              child: const Text('Commencer à cuisiner'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _group(String title, List<NeededIngredient> items, double factor) => items.isEmpty
      ? const SizedBox.shrink()
      : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 4),
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            for (final needed in items)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '${needed.ingredient?.nom ?? needed.item.ingredientId}'
                            '${needed.item.optionnel ? ' (optionnel)' : ''}',
                          ),
                        ),
                        Text(
                          formatQuantity(needed.item.quantite * factor, needed.item.unite),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                    for (final s in needed.substitutes)
                      Text(
                        '${s.owned ? 'Tu as' : 'Sinon'} : ${s.ingredient.nom.toLowerCase()} (${s.level.label})',
                        style: s.owned
                            ? TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)
                            : Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
          ],
        );
}
