import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../lists/data/lists_repository.dart';
import '../../profile/profile_providers.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../data/cuisine_repository.dart';
import '../domain/cuisine.dart';
import 'cuisine_photo_card.dart';

/// The world's cuisines and the dishes the person loves.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('explorer_vu');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final favouriteCuisines = ref.watch(foodProfileProvider).cuisines;
    return Scaffold(
      appBar: AppBar(titleSpacing: 16, title: Text(context.t('Explorer', 'Explore'))),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: AsyncView(
              value: ref.watch(cuisinesProvider),
              onRetry: () => ref.invalidate(cuisinesProvider),
              builder: (all) {
                final cuisines = all.where((c) => c.actif).toList()
                  ..sort((a, b) {
                    final fav = (favouriteCuisines.contains(b.id) ? 1 : 0) - (favouriteCuisines.contains(a.id) ? 1 : 0);
                    // Otherwise the order of the provider, around the world.
                    return fav != 0 ? fav : all.indexOf(a) - all.indexOf(b);
                  });
                return CustomScrollView(
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.t('Le monde dans ta cuisine', 'The world in your kitchen'),
                              style: theme.textTheme.headlineMedium,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              context.t('Choisis un pays pour voir ses plats.', 'Pick a country to see its dishes.'),
                              style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                            ),
                            const _Favourites(),
                            if (ref.watch(favouritesProvider).value?.isNotEmpty ?? false)
                              SectionTitle(context.t('Toutes les cuisines', 'All cuisines'))
                            else
                              const SizedBox(height: 16),
                          ],
                        ),
                      ),
                    ),
                    if (cuisines.isEmpty)
                      SliverFillRemaining(
                        hasScrollBody: false,
                        child: MessageView(
                          icon: Icons.public,
                          message: context.t(
                            'Aucune cuisine n’est prête pour l’instant. Reviens bientôt.',
                            'No cuisine is ready yet. Come back soon.',
                          ),
                        ),
                      )
                    else ...[
                      // One to look at first, then the others side by side.
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        sliver: SliverToBoxAdapter(
                          child: AspectRatio(
                            aspectRatio: 16 / 9,
                            child: _CuisineCard(
                              cuisine: cuisines.first,
                              favourite: favouriteCuisines.contains(cuisines.first.id),
                            ),
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                        sliver: SliverGrid.builder(
                          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                            maxCrossAxisExtent: 220,
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            mainAxisExtent: 168 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6),
                          ),
                          itemCount: cuisines.length - 1,
                          itemBuilder: (context, index) => _CuisineCard(
                            cuisine: cuisines[index + 1],
                            favourite: favouriteCuisines.contains(cuisines[index + 1].id),
                          ),
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _CuisineCard extends ConsumerWidget {
  const _CuisineCard({required this.cuisine, required this.favourite});

  final Cuisine cuisine;
  final bool favourite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return CuisinePhotoCard(
      cuisine: cuisine,
      favourite: favourite,
      onTap: () {
        ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': cuisine.id, 'depuis': 'explorer'});
        context.push('/cuisine/${cuisine.id}');
      },
    );
  }
}

class _Favourites extends ConsumerWidget {
  const _Favourites();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(favouritesProvider).value ?? const [];
    if (ids.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionTitle(context.t('Mes plats favoris', 'My favourite dishes')),
        SizedBox(
          // The photo keeps its size, the title and the time grow with the text setting.
          height: 122 + MediaQuery.textScalerOf(context).scale(56),
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [for (final id in ids.reversed) _FavouriteCard(recipeId: id)],
          ),
        ),
      ],
    );
  }
}

class _FavouriteCard extends ConsumerWidget {
  const _FavouriteCard({required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Recipe? recipe = ref.watch(recipeProvider(recipeId)).value;
    // A recipe taken back to draft disappears from favourites instead of showing a broken card.
    if (recipe == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: SizedBox(
        width: 168,
        child: Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => context.push('/recette/$recipeId'),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DishPhoto(photo: recipe.photo, aspectRatio: 16 / 10, radius: 0),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: Text(
                    recipe.titreIn(context.lang),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                  child: Text(
                    formatMinutes(recipe.temps),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.muted),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
