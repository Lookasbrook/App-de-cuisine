import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/navigation.dart';
import '../../../core/widgets/async_view.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../recipe/domain/recipe.dart';
import '../data/suggestion_repository.dart';
import '../domain/suggestion.dart';

class SuggestionsScreen extends ConsumerStatefulWidget {
  const SuggestionsScreen({super.key, this.cuisineId});

  final String? cuisineId;

  @override
  ConsumerState<SuggestionsScreen> createState() => _SuggestionsScreenState();
}

class _SuggestionsScreenState extends ConsumerState<SuggestionsScreen> {
  @override
  Widget build(BuildContext context) {
    final provider = suggestionsProvider(widget.cuisineId);
    ref.listen(provider, (previous, next) {
      if (previous?.hasValue != true && next.hasValue) {
        ref.read(analyticsProvider).log('plats_proposes', {
          'nb': next.value!.plats.length,
          'cuisine': widget.cuisineId ?? 'surprise',
        });
      }
    });
    return Scaffold(
      appBar: AppBar(title: const Text('Voici tes plats')),
      body: PageBody(
        child: AsyncView(
          value: ref.watch(provider),
          loadingLabel: 'Je compare les recettes à ta cuisine…',
          onRetry: () => ref.invalidate(provider),
          builder: (suggestions) {
            if (suggestions.plats.isEmpty) {
              return MessageView(
                icon: Icons.menu_book_outlined,
                message: "Aucune recette validée pour l'instant. Je préfère te le dire que d'en inventer une.",
                actions: [
                  FilledButton(
                    onPressed: () => context.goFromHome('/cuisines'),
                    child: const Text('Choisir une autre cuisine'),
                  ),
                ],
              );
            }
            return AsyncView(
              value: ref.watch(ingredientsByIdProvider),
              onRetry: () => ref.invalidate(ingredientsProvider),
              builder: (names) => ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (suggestions.aucuneRecettePourCuisine)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 16),
                      child: Text(
                        "Aucune recette validée dans cette cuisine pour l'instant. Voici la plus proche, venue d'une autre.",
                      ),
                    ),
                  for (final (index, dish) in suggestions.plats.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _DishCard(
                        dish: dish,
                        names: names,
                        onTap: () {
                          ref.read(analyticsProvider).log('plat_choisi', {
                            'recette': dish.recetteId,
                            'rang': index + 1,
                          });
                          context.push('/recette/${dish.recetteId}');
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _DishCard extends StatelessWidget {
  const _DishCard({required this.dish, required this.names, required this.onTap});

  final DishSuggestion dish;
  final Map<String, Ingredient> names;
  final VoidCallback onTap;

  String _list(Iterable<String> ids) => ids.map((id) => (names[id]?.nom ?? id).toLowerCase()).join(', ');

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final missing = dish.manquants;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(dish.titre, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              Text('${formatMinutes(dish.temps)}, ${dish.niveau.label.toLowerCase()}'),
              Text(
                missing.isEmpty
                    ? 'Tu as tout ce qu’il faut'
                    : 'Il manque ${missing.length} ingrédient${missing.length > 1 ? 's' : ''} : ${_list(missing)}',
                style: missing.isEmpty
                    ? TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600)
                    : null,
              ),
              for (final MapEntry(:key, :value) in dish.remplaces.entries)
                Text('${names[value]?.nom ?? value} à la place de ${(names[key]?.nom ?? key).toLowerCase()}'),
              if (dish.aUtiliserVite.isNotEmpty) Text('À utiliser vite : ${_list(dish.aUtiliserVite)}'),
              if (dish.fonctionsManquantes.isNotEmpty)
                Text(
                  'Il te faudrait : ${dish.fonctionsManquantes.map(CookingFunction.labelOf).join(', ')}',
                  style: TextStyle(color: theme.colorScheme.error),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
