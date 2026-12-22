import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/navigation.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/photo_bar.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/widgets/pressable.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../lists/data/lists_repository.dart';
import '../../profile/profile_providers.dart';
import '../../recipe/data/recipe_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../data/cuisine_repository.dart';
import '../domain/cuisine.dart';

/// One card of the page: a known dish, with its recipe once a cook has validated it.
typedef CuisineDish = ({Specialty dish, Recipe? recipe});

/// Ready dishes first, in the cuisine's own order, then those still waiting for a cook.
List<CuisineDish> dishesOf(Cuisine cuisine, List<Recipe> validated) {
  final byId = {for (final r in validated) r.id: r};
  final known = {for (final s in cuisine.specialites) ?s.recetteId};
  final all = <CuisineDish>[
    for (final s in cuisine.specialites) (dish: s, recipe: byId[s.recetteId]),
    // A recipe a cook added on their own has its place here too.
    for (final r in validated)
      if (!known.contains(r.id)) (dish: Specialty(id: r.id, nom: r.titre, photo: r.photo, recetteId: r.id), recipe: r),
  ];
  return [...all.where((d) => d.recipe != null), ...all.where((d) => d.recipe == null)];
}

/// A country's table: every dish it is known for, the ones ready to cook and the ones to come.
class CuisineScreen extends ConsumerStatefulWidget {
  const CuisineScreen({super.key, required this.cuisineId});

  final String cuisineId;

  @override
  ConsumerState<CuisineScreen> createState() => _CuisineScreenState();
}

class _CuisineScreenState extends ConsumerState<CuisineScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('cuisine_ouverte', {'cuisine': widget.cuisineId});
  }

  @override
  Widget build(BuildContext context) {
    final cuisines = ref.watch(cuisinesProvider);
    final recipes = ref.watch(validatedRecipesProvider(widget.cuisineId));
    final cuisine = cuisines.value?.where((c) => c.id == widget.cuisineId && c.actif).firstOrNull;
    if (cuisine == null || !recipes.hasValue) {
      return Scaffold(
        appBar: AppBar(),
        body: PageBody(
          child: AsyncView(
            value: cuisines,
            onRetry: () => ref.invalidate(cuisinesProvider),
            builder: (_) => cuisine == null
                ? MessageView(
                    icon: Icons.public,
                    message: context.t('Cette cuisine n’est pas encore prête.', 'This cuisine isn’t ready yet.'),
                    actions: [
                      FilledButton(
                        onPressed: () => context.goFromHome('/cuisines'),
                        child: Text(context.t('Choisir une autre cuisine', 'Choose another cuisine')),
                      ),
                    ],
                  )
                : AsyncView(
                    value: recipes,
                    onRetry: () => ref.invalidate(validatedRecipesProvider(widget.cuisineId)),
                    builder: (_) => const SizedBox.shrink(),
                  ),
          ),
        ),
      );
    }
    final found = dishesOf(cuisine, recipes.value!);
    final dishes = [
      ...found.where((d) => d.recipe != null),
      ...found.where((d) => d.recipe == null && d.dish.photo != null),
      ...found.where((d) => d.recipe == null && d.dish.photo == null),
    ];
    final ready = found.where((d) => d.recipe != null).length;
    final pictured = found.where((d) => d.recipe != null || d.dish.photo != null).length;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          _Header(cuisine: cuisine, photo: _headerPhoto(cuisine, dishes)),
          SliverToBoxAdapter(
            child: _Centered(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    if (ready > 0)
                      FilledButton(
                        onPressed: () {
                          ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': cuisine.id, 'depuis': 'pays'});
                          context.push('/plats?cuisine=${cuisine.id}');
                        },
                        child: Text(context.t('Avec ce que j’ai chez moi', 'With what I have at home')),
                      ),
                    Text(
                      _summary(context, ready, dishes.length - ready),
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (dishes.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: MessageView(
                icon: Icons.menu_book_outlined,
                message: context.t(
                  'Les plats de cette cuisine arrivent bientôt.',
                  'Dishes from this cuisine are coming soon.',
                ),
              ),
            )
          else ...[
            if (ready > 0) ...[
              if (ready < dishes.length) _heading(context.t('À cuisiner maintenant', 'Ready to cook')),
              _grid(cuisine, dishes, 0, ready),
            ],
            if (ready < dishes.length) ...[
              if (ready > 0) _heading(context.t('Bientôt à table', 'Coming to the table')),
              // A dish with its photo is worth a card; without one, its name says more than an empty square.
              if (pictured > ready) _grid(cuisine, dishes, ready, pictured),
              if (pictured < dishes.length) _names(cuisine, dishes.sublist(pictured), pictured),
            ],
          ],
          SliverPadding(padding: EdgeInsets.only(bottom: 28 + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }

  /// Not the dish shown right below it, when there is another one to show.
  String? _headerPhoto(Cuisine cuisine, List<CuisineDish> dishes) {
    String? of(CuisineDish d) => d.recipe?.photo ?? d.dish.photo;
    final first = dishes.isEmpty ? null : of(dishes.first);
    final photos = [cuisine.photo, ...dishes.reversed.map(of)].nonNulls;
    return photos.where((p) => p != first).firstOrNull ?? photos.firstOrNull;
  }

  Widget _names(Cuisine cuisine, List<CuisineDish> dishes, int from) => SliverToBoxAdapter(
    child: _Centered(
      child: Column(
        children: [
          for (final (i, entry) in dishes.indexed) ...[
            if (i > 0) const Divider(indent: 16, endIndent: 16),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Text(entry.dish.nomIn(context.lang)),
              trailing: Text(
                context.t('Bientôt', 'Soon'),
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
              ),
              onTap: () => openCuisineDish(context, ref, entry, from + i),
            ),
          ],
        ],
      ),
    ),
  );

  Widget _heading(String text) => SliverToBoxAdapter(
    child: _Centered(child: SectionTitle(text, padding: const EdgeInsets.fromLTRB(16, 12, 16, 12))),
  );

  Widget _grid(Cuisine cuisine, List<CuisineDish> dishes, int from, int to) => SliverLayoutBuilder(
    builder: (context, constraints) {
      final side = ((constraints.crossAxisExtent - 760) / 2).clamp(16.0, double.infinity);
      // One wide card per row when the text is much larger.
      final large = MediaQuery.textScalerOf(context).scale(1) > 1.5;
      // An odd number on two columns leaves a hole: the first dish takes the whole width instead.
      final wide = !large && constraints.crossAxisExtent < 520 && (to - from).isOdd;
      final start = wide ? from + 1 : from;
      Widget card(int index) => Entrance(
        index: index - from,
        child: _DishCard(cuisine: cuisine, entry: dishes[index], index: index),
      );
      final grid = SliverPadding(
        padding: EdgeInsets.fromLTRB(side, 0, side, 12),
        sliver: SliverGrid.builder(
          gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: large ? 520 : 240,
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: large ? 1.25 : 0.8,
          ),
          itemCount: to - start,
          itemBuilder: (context, index) => card(start + index),
        ),
      );
      if (!wide) return grid;
      return SliverMainAxisGroup(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, 0, side, 12),
            sliver: SliverToBoxAdapter(
              child: AspectRatio(aspectRatio: 16 / 10, child: card(from)),
            ),
          ),
          if (start < to) grid,
        ],
      );
    },
  );

  String _summary(BuildContext context, int ready, int soon) {
    final now = ready == 0
        ? context.t(
            'Aucune recette validée pour l’instant : je préfère te le dire que d’en inventer une.',
            'No checked recipe yet: I’d rather tell you than make one up.',
          )
        : context.t(
            '$ready plat${ready > 1 ? 's' : ''} à cuisiner dès maintenant.',
            '$ready dish${ready > 1 ? 'es' : ''} ready to cook.',
          );
    if (soon == 0) return now;
    return '$now ${context.t('$soon autre${soon > 1 ? 's' : ''} en préparation avec nos cuisinières.', '$soon more in the works with our cooks.')}';
  }
}

class _Centered extends StatelessWidget {
  const _Centered({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: child),
  );
}

class _Header extends StatelessWidget {
  const _Header({required this.cuisine, required this.photo});

  final Cuisine cuisine;
  final String? photo;

  @override
  Widget build(BuildContext context) {
    final height = 270 + (MediaQuery.textScalerOf(context).scale(30) - 30);
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: height,
      backgroundColor: context.palette.hero,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leading: Navigator.canPop(context) ? const PhotoBackButton() : null,
      flexibleSpace: PhotoTitleBar(
        title: cuisine.nomIn(context.lang),
        expandedHeight: height,
        background: LayoutBuilder(
          builder: (context, box) =>
              LivingPhoto(photo: photo, aspectRatio: box.maxWidth / box.maxHeight, radius: 0, shade: true),
        ),
      ),
    );
  }
}

class _DishCard extends ConsumerWidget {
  const _DishCard({required this.cuisine, required this.entry, required this.index});

  final Cuisine cuisine;
  final CuisineDish entry;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final (:dish, :recipe) = entry;
    final food = ref.watch(foodProfileProvider);
    final names = ref.watch(ingredientsByIdProvider).value;
    // Same rule as the recipe page: an unknown ingredient is unsafe for anyone with a restriction.
    final unverified = recipe != null && !food.known;
    final unsafe =
        recipe != null &&
        food.known &&
        names != null &&
        recipe.ingredients.any(
          (i) =>
              !i.optionnel && (names[i.ingredientId]?.unsafeFor(food) ?? (food.restricted || food.excluded.isNotEmpty)),
        );
    final wanted = ref.watch(wishesProvider).value?.contains(dish.id) ?? false;
    final photo = LayoutBuilder(
      builder: (context, box) => LivingPhoto(
        photo: recipe?.photo ?? dish.photo,
        aspectRatio: box.maxWidth / box.maxHeight,
        steam: dish.chaud,
        shade: true,
        // Neighbours do not breathe in step.
        delay: Duration(milliseconds: 160 * (index % 5)),
      ),
    );
    return Semantics(
      button: true,
      child: Pressable(
        child: Material(
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          color: context.palette.sunken,
          child: Stack(
            fit: StackFit.expand,
            children: [
              recipe == null ? photo : Hero(tag: dishHeroTag(recipe.id), child: photo),
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      dish.nomIn(context.lang),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                    ),
                    Text(
                      unverified
                          ? context.t('Allergies à vérifier', 'Allergies not checked')
                          : unsafe
                          ? context.t('Contient ce que tu évites', 'Contains what you avoid')
                          : recipe != null
                          ? '${formatMinutes(recipe.temps)} · ${recipe.niveau.labelIn(context.lang)}'
                          : wanted
                          ? context.t('Bientôt · tu la veux', 'Soon · on your wish list')
                          : context.t('Bientôt', 'Soon'),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: unsafe || unverified ? const Color(0xFFFFD9A0) : const Color(0xE6FFFFFF),
                      ),
                    ),
                  ],
                ),
              ),
              if (recipe == null && wanted)
                const PositionedDirectional(top: 10, end: 10, child: _RoundBadge(icon: Icons.favorite))
              else if (unsafe || unverified)
                const PositionedDirectional(top: 10, end: 10, child: _RoundBadge(icon: Icons.shield_outlined)),
              Material(
                type: MaterialType.transparency,
                child: InkWell(onTap: () => openCuisineDish(context, ref, entry, index)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The recipe when a cook has checked it; otherwise what the dish is, and how to ask for it.
void openCuisineDish(BuildContext context, WidgetRef ref, CuisineDish entry, int index) {
  final recipe = entry.recipe;
  HapticFeedback.lightImpact();
  ref.read(analyticsProvider).log(recipe == null ? 'plat_en_attente_vu' : 'plat_choisi', {
    if (recipe == null) 'plat': entry.dish.id else 'recette': recipe.id,
    'rang': index + 1,
  });
  if (recipe != null) {
    context.push('/recette/${recipe.id}');
    return;
  }
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => PendingDishSheet(dish: entry.dish),
  );
}

class _RoundBadge extends StatelessWidget {
  const _RoundBadge({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(7),
    decoration: const BoxDecoration(color: Color(0x8C000000), shape: BoxShape.circle),
    child: Icon(icon, size: 16, color: Colors.white),
  );
}

/// A dish everyone knows whose recipe no cook has validated yet: say so, and let the person ask for it.
class PendingDishSheet extends ConsumerWidget {
  const PendingDishSheet({super.key, required this.dish});

  final Specialty dish;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final wanted = ref.watch(wishesProvider).value?.contains(dish.id) ?? false;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LivingPhoto(photo: dish.photo, steam: dish.chaud, aspectRatio: 4 / 3, radius: 12),
          const SizedBox(height: 16),
          Text(dish.nomIn(context.lang), style: theme.textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(dish.envieIn(context.lang), style: theme.textTheme.titleLarge?.copyWith(height: 1.3)),
          if (dish.envieIn(context.lang) != dish.ligneIn(context.lang)) ...[
            const SizedBox(height: 6),
            Text(dish.ligneIn(context.lang), style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.muted)),
          ],
          const SizedBox(height: 14),
          Text(
            context.t(
              'La recette est en attente : une cuisinière doit encore l’écrire et la valider. L’app n’en invente pas.',
              'The recipe is on its way: a cook still has to write and check it. The app never makes recipes up.',
            ),
            style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            style: wanted
                ? FilledButton.styleFrom(
                    backgroundColor: context.palette.leafSoft,
                    foregroundColor: context.palette.leafDeep,
                  )
                : null,
            onPressed: () async {
              ref.read(analyticsProvider).log('plat_voulu', {'plat': dish.id, 'oui': wanted ? 0 : 1});
              try {
                await ref.read(listsRepositoryProvider).setWish(ref.read(currentUidProvider), dish.id, !wanted);
              } catch (error) {
                if (context.mounted) showMessage(context, failureText(context, error));
              }
            },
            icon: Icon(wanted ? Icons.favorite : Icons.favorite_border),
            label: Text(
              wanted
                  ? context.t('Dans tes envies', 'On your wish list')
                  : context.t('J’ai envie de ce plat', 'I want this dish'),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              context.push('/contribuer');
            },
            child: Text(context.t('Je sais le cuisiner', 'I know how to cook it')),
          ),
        ],
      ),
    );
  }
}
