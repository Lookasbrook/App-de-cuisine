import 'package:flutter/material.dart';

import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/navigation.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/ui.dart';
import '../../profile/domain/food_profile.dart';
import '../../profile/profile_providers.dart';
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
      appBar: AppBar(
        title: Text(
          widget.cuisineId == null
              ? context.t('Toutes les cuisines', 'All cuisines')
              : context.t('Voici tes plats', 'Here are your dishes'),
        ),
      ),
      body: PageBody(
        child: AsyncView(
          value: ref.watch(provider),
          loadingLabel: context.t('Je compare les recettes à ta cuisine…', 'Comparing recipes with your kitchen…'),
          onRetry: () => ref.invalidate(provider),
          builder: (suggestions) {
            if (suggestions.plats.isEmpty) {
              return MessageView(
                icon: Icons.menu_book_outlined,
                message: context.t(
                  'Aucune recette validée pour l’instant. Je préfère te le dire que d’en inventer une.',
                  'No checked recipe yet. I’d rather tell you than make one up.',
                ),
                actions: [
                  FilledButton(
                    onPressed: () => context.goFromHome('/cuisines'),
                    child: Text(context.t('Choisir une autre cuisine', 'Choose another cuisine')),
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
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: context.palette.mangoSoft,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        spacing: 12,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline, color: context.palette.mangoInk),
                          Expanded(
                            child: Text(
                              context.t(
                                'Aucune recette validée dans cette cuisine pour l’instant. Voici la plus proche, venue d’une autre.',
                                'No checked recipe in this cuisine yet. Here is the closest one, from another cuisine.',
                              ),
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk),
                            ),
                          ),
                        ],
                      ),
                    ),
                  for (final (index, dish) in suggestions.plats.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _DishCard(
                        best: index == 0 && suggestions.plats.length > 1,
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
                  if (suggestions.ecartes > 0)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Row(
                        spacing: 8,
                        children: [
                          Icon(Icons.shield_outlined, size: 18, color: context.palette.leaf),
                          Expanded(
                            child: Text(
                              context.t(
                                suggestions.ecartes == 1
                                    ? '1 plat écarté pour tes allergies ou ton régime.'
                                    : '${suggestions.ecartes} plats écartés pour tes allergies ou ton régime.',
                                suggestions.ecartes == 1
                                    ? '1 dish left out for your allergies or diet.'
                                    : '${suggestions.ecartes} dishes left out for your allergies or diet.',
                              ),
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                            ),
                          ),
                        ],
                      ),
                    ),
                  // The promise is "3 plats": when a cuisine has fewer validated recipes, say so instead of leaving a gap.
                  if (widget.cuisineId != null &&
                      !suggestions.aucuneRecettePourCuisine &&
                      suggestions.plats.isNotEmpty &&
                      suggestions.plats.length < 3)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      child: Text(
                        suggestions.plats.length == 1
                            ? context.t(
                                'C’est la seule recette validée de cette cuisine pour l’instant. D’autres arrivent.',
                                'This is the only checked recipe in this cuisine for now. More are coming.',
                              )
                            : suggestions.ecartes > 0
                            ? context.t(
                                'Ce sont les ${suggestions.plats.length} recettes validées de cette cuisine que tu peux manger. D’autres arrivent.',
                                'These are the ${suggestions.plats.length} checked recipes in this cuisine you can eat. More are coming.',
                              )
                            : context.t(
                                'Ce sont les ${suggestions.plats.length} recettes validées de cette cuisine pour l’instant. D’autres arrivent.',
                                'These are the ${suggestions.plats.length} checked recipes in this cuisine for now. More are coming.',
                              ),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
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

class _DishCard extends ConsumerWidget {
  const _DishCard({required this.dish, required this.names, required this.onTap, required this.best});

  final DishSuggestion dish;
  final Map<String, Ingredient> names;
  final VoidCallback onTap;
  final bool best;

  String _name(BuildContext context, String id) => names[id]?.nomIn(context.lang) ?? id;
  String _list(BuildContext context, Iterable<String> ids) =>
      ids.map((id) => _name(context, id).toLowerCase()).join(', ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muscle = ref.watch(foodProfileProvider).goal == Goal.muscle;
    final missing = dish.manquants;
    final complete = missing.isEmpty;
    return Pressable(
      scale: 0.98,
      child: Card(
        clipBehavior: Clip.antiAlias,
        shape: best
            ? RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: context.palette.leaf, width: 2),
              )
            : null,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // The dish first: people choose what to cook with their eyes.
              Stack(
                children: [
                  Hero(
                    tag: dishHeroTag(dish.recetteId),
                    child: LivingPhoto(
                      photo: dish.photo,
                      aspectRatio: best ? 4 / 3 : 16 / 9,
                      radius: 0,
                      steam: ref.watch(servedHotProvider(dish.recetteId)),
                      flag: ref.watch(cuisineFlagProvider(dish.cuisineId)),
                    ),
                  ),
                  if (best)
                    Positioned(
                      left: 14,
                      top: 14,
                      child: MetaPill(
                        icon: Icons.emoji_events_outlined,
                        label: context.t('Le plus faisable', 'Easiest to make'),
                        tone: PillTone.good,
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(dish.titre, style: theme.textTheme.headlineSmall)),
                        Padding(
                          padding: const EdgeInsets.only(left: 8, top: 4),
                          child: Icon(Icons.arrow_forward, color: context.palette.leaf),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        MetaPill(icon: Icons.schedule, label: formatMinutes(dish.temps)),
                        MetaPill(icon: Icons.signal_cellular_alt, label: dish.niveau.labelIn(context.lang)),
                        if (muscle && dish.proteines > 0)
                          MetaPill(
                            icon: Icons.fitness_center,
                            label: context.t('≈ ${dish.proteines} g de protéines', '≈ ${dish.proteines} g protein'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _Line(
                      icon: complete ? Icons.check_circle : Icons.shopping_basket_outlined,
                      color: complete ? context.palette.leaf : context.palette.ink,
                      text: complete
                          ? context.t('Tu as tout ce qu’il faut', 'You have everything you need')
                          : context.t(
                              'Il manque ${missing.length} ingrédient${missing.length > 1 ? 's' : ''} : ${_list(context, missing)}',
                              'Missing ${missing.length} ingredient${missing.length > 1 ? 's' : ''}: ${_list(context, missing)}',
                            ),
                      strong: complete,
                    ),
                    for (final MapEntry(:key, :value) in dish.remplaces.entries)
                      _Line(
                        icon: Icons.swap_horiz,
                        color: context.palette.leaf,
                        text: context.t(
                          '${_name(context, value)} à la place de ${_name(context, key).toLowerCase()}',
                          '${_name(context, value)} instead of ${_name(context, key).toLowerCase()}',
                        ),
                      ),
                    if (dish.aRetirer.isNotEmpty)
                      _Line(
                        icon: Icons.shield_outlined,
                        color: context.palette.leaf,
                        text: context.t(
                          'Sans ${_list(context, dish.aRetirer).toLowerCase()}, pour toi',
                          'Without ${_list(context, dish.aRetirer).toLowerCase()}, for you',
                        ),
                      ),
                    if (dish.fonctionsManquantes.isNotEmpty)
                      _Line(
                        icon: Icons.info_outline,
                        color: context.palette.mangoInk,
                        text: context.t(
                          'Il te faudrait : ${dish.fonctionsManquantes.map(CookingFunction.labelOf).join(', ')}',
                          'You would need ${dish.fonctionsManquantes.map((id) => CookingFunction.labelOf(id, Lang.en)).join(', ')}',
                        ),
                      ),
                    if (dish.aUtiliserVite.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: MetaPill(
                          icon: Icons.schedule,
                          tone: PillTone.urgent,
                          label: context.t(
                            'À utiliser vite : ${_list(context, dish.aUtiliserVite)}',
                            'Use soon: ${_list(context, dish.aUtiliserVite)}',
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line({required this.icon, required this.color, required this.text, this.strong = false});

  final IconData icon;
  final Color color;
  final String text;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(icon, size: context.iconSize(18), color: color),
        ),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: strong ? color : null, fontWeight: strong ? FontWeight.w600 : null),
          ),
        ),
      ],
    ),
  );
}
