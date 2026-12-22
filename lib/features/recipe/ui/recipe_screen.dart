import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../auth/auth_providers.dart';
import '../../lists/data/lists_repository.dart';
import '../../lists/domain/shopping_item.dart';
import '../../profile/domain/food_profile.dart';
import '../../profile/profile_providers.dart';
import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/navigation.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../report/ui/report_sheet.dart';
import '../data/recipe_repository.dart';
import '../domain/recipe.dart';
import '../domain/shopping.dart';
import '../../ingredients/ui/ingredient_image.dart';
import 'dish_header.dart';

const maxServings = 20;

class RecipeGone extends StatelessWidget {
  const RecipeGone({super.key});

  @override
  Widget build(BuildContext context) => MessageView(
    icon: Icons.menu_book_outlined,
    message: context.t(
      'Cette recette n’est plus disponible. Sa cuisinière est peut-être en train de la corriger.',
      'This recipe isn’t available anymore. Its cook may be correcting it.',
    ),
    actions: [
      FilledButton(
        onPressed: () => context.goFromHome('/cuisines'),
        child: Text(context.t('Choisir un autre plat', 'Choose another dish')),
      ),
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
  Widget build(BuildContext context) {
    final recipe = ref.watch(recipeProvider(widget.recipeId));
    final list = ref.watch(ingredientsByIdProvider);
    final dish = ref.watch(dishOfRecipeProvider(widget.recipeId));
    if ((recipe.value, list.value) case (final recipe?, final list?)) return Scaffold(body: _content(recipe, list));
    // Known from its cuisine: the photo is there at once, so that it can fly in from the card that was tapped.
    if (dish != null && !recipe.hasError && !list.hasError && (recipe.isLoading || recipe.value != null)) {
      return Scaffold(
        body: CustomScrollView(
          slivers: [
            _header(title: dish.nomIn(context.lang), photo: dish.photo),
            const SliverFillRemaining(hasScrollBody: false, child: LoadingView()),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(),
      body: PageBody(
        child: AsyncView(
          value: recipe,
          onRetry: () => ref.invalidate(recipeProvider(widget.recipeId)),
          builder: (recipe) => recipe == null
              ? const RecipeGone()
              : AsyncView(
                  value: list,
                  onRetry: () => ref.invalidate(ingredientsProvider),
                  builder: (_) => const SizedBox.shrink(),
                ),
        ),
      ),
    );
  }

  Widget _header({required String title, required String? photo, String? cuisineId}) => DishHeader(
    title: title,
    photo: photo,
    steam: ref.watch(servedHotProvider(widget.recipeId)),
    flag: cuisineId == null ? null : ref.watch(cuisineFlagProvider(cuisineId)),
    heroTag: dishHeroTag(widget.recipeId),
    actions: [_FavouriteButton(recipeId: widget.recipeId)],
  );

  Widget _content(Recipe recipe, Map<String, Ingredient> list) {
    final theme = Theme.of(context);
    final food = ref.watch(foodProfileProvider);
    // Start at the household size the person gave, rescaled from the cook's base portions.
    final servings = _servings ?? (food.completed ? food.household : recipe.portionsDeBase);
    // The recipe stays readable when the kitchen cannot be loaded.
    final available = ref.watch(kitchenProvider).value?.available(ref.watch(clockProvider)()) ?? const <String>{};
    final groups = groupIngredients(recipe, list, available, food);
    final contains = {
      for (final i in recipe.ingredients)
        if (!i.optionnel) ...?list[i.ingredientId]?.allergenes,
    };
    // An ingredient missing from the catalogue has no tags: unsafe for anyone with a restriction (fails closed).
    Ingredient known(String id) =>
        list[id] ?? Ingredient(id: id, nom: capitalize(id.replaceAll('_', ' ')), tagged: false);
    final risky = [
      for (final i in recipe.ingredients)
        if (food.known && known(i.ingredientId).unsafeFor(food))
          (ingredient: known(i.ingredientId), optional: i.optionnel),
    ];
    final unsafeIds = {for (final r in risky) r.ingredient.id};
    final factor = servings / recipe.portionsDeBase;
    final toBuy = groups.toBuy;
    final craving = ref.watch(dishOfRecipeProvider(recipe.id))?.envieIn(context.lang) ?? '';
    final images = ref.watch(ingredientImagesProvider);
    final pictured = [
      for (final i in recipe.ingredients)
        if (images.contains(i.ingredientId)) i.ingredientId,
    ];
    final side = math.max(20.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              _header(title: recipe.titre, photo: recipe.photo, cuisineId: recipe.cuisineId),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 18, side, 24),
                sliver: SliverList.list(
                  children: [
                    if (pictured.length >= 3) ...[
                      IngredientParade(ids: pictured, total: recipe.ingredients.length),
                      const SizedBox(height: 18),
                    ],
                    if (craving.isNotEmpty) ...[
                      Text(craving, style: theme.textTheme.headlineSmall?.copyWith(height: 1.3)),
                      const SizedBox(height: 16),
                    ],
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        MetaPill(icon: Icons.schedule, label: formatMinutes(recipe.temps)),
                        MetaPill(icon: Icons.signal_cellular_alt, label: recipe.niveau.labelIn(context.lang)),
                        MetaPill(
                          icon: toBuy == 0 ? Icons.check_circle_outline : Icons.shopping_basket_outlined,
                          // Something missing is mango, never grey (DESIGN.md).
                          tone: toBuy == 0 ? PillTone.good : PillTone.urgent,
                          label: toBuy == 0
                              ? context.t('Tu as tout', 'You have it all')
                              : context.t('$toBuy à acheter', '$toBuy to buy'),
                        ),
                      ],
                    ),
                    if (!food.known)
                      _SafetyBanner(
                        danger: true,
                        text: context.t(
                          'Tes allergies n’ont pas pu être chargées. Vérifie chaque ingrédient toi-même avant de cuisiner.',
                          'Your allergies couldn’t be loaded. Check every ingredient yourself before cooking.',
                        ),
                      ),
                    if (risky.any((r) => !r.optional))
                      _SafetyBanner(
                        danger: true,
                        text: context.t(
                          'Attention : ce plat contient ${_names(risky.where((r) => !r.optional).map((r) => r.ingredient.nomIn(context.lang)))}, que tu ne manges pas.',
                          'Careful: this dish contains ${_names(risky.where((r) => !r.optional).map((r) => r.ingredient.nomIn(context.lang)))}, which you don’t eat.',
                        ),
                      )
                    else if (risky.isNotEmpty)
                      _SafetyBanner(
                        text: context.t(
                          'Fais-le sans ${_names(risky.map((r) => r.ingredient.nomIn(context.lang).toLowerCase()))} : c’est facultatif, et tu n’en manges pas.',
                          'Make it without ${_names(risky.map((r) => r.ingredient.nomIn(context.lang).toLowerCase()))}: it’s optional, and you don’t eat it.',
                        ),
                      ),
                    if (contains.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(context.t('Contient :', 'Contains:'), style: theme.textTheme.labelLarge),
                          for (final a in Allergen.values.where(contains.contains))
                            MetaPill(
                              icon: Icons.warning_amber_rounded,
                              tone: food.allergies.contains(a) ? PillTone.urgent : PillTone.neutral,
                              label: a.labelIn(context.lang),
                            ),
                        ],
                      ),
                    ],
                    if (recipe.valideeParNom == demoSignature) ...[
                      // Honest about demo cards: no cook has checked them yet (dev and emulator only).
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.palette.mangoSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(Icons.science_outlined, color: context.palette.mangoInk),
                            Expanded(
                              child: Text(
                                context.t(
                                  'Fiche de démonstration : une cuisinière doit encore la valider.',
                                  'Demo card: a cook still has to check it.',
                                ),
                                style: theme.textTheme.titleSmall?.copyWith(color: context.palette.mangoInk),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (recipe.valideeParNom != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: context.palette.leafSoft,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          spacing: 12,
                          children: [
                            Icon(Icons.verified, color: context.palette.leaf),
                            Expanded(
                              child: Text(
                                context.t('Validée par ${recipe.valideeParNom}', 'Checked by ${recipe.valideeParNom}'),
                                style: theme.textTheme.titleSmall?.copyWith(color: context.palette.leafDeep),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    // Recipes are the cooks' own words: no machine translation (the AI never writes a recipe).
                    if (context.lang == Lang.en) ...[
                      const SizedBox(height: 12),
                      Row(
                        spacing: 10,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.translate, size: context.iconSize(20), color: context.palette.muted),
                          Expanded(
                            child: Text(
                              'This recipe is in French, in its cook’s own words. '
                              'An English version will come once the cook has checked it.',
                              style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                        child: Row(
                          children: [
                            Icon(Icons.people_outline, color: context.palette.muted),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                context.t(
                                  '$servings portion${servings > 1 ? 's' : ''}',
                                  '$servings serving${servings > 1 ? 's' : ''}',
                                ),
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            IconButton.filledTonal(
                              tooltip: context.t('Moins de portions', 'Fewer servings'),
                              onPressed: servings > 1 ? () => _setServings(servings - 1) : null,
                              icon: const Icon(Icons.remove),
                            ),
                            const SizedBox(width: 8),
                            IconButton.filledTonal(
                              tooltip: context.t('Plus de portions', 'More servings'),
                              onPressed: servings < maxServings ? () => _setServings(servings + 1) : null,
                              icon: const Icon(Icons.add),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (servings != recipe.portionsDeBase)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          context.t(
                            'Les temps de cuisson sont prévus pour la quantité de départ : surveille ton plat.',
                            'Cooking times are for the original amount: keep an eye on your dish.',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    _group(
                      context.t('Tu l’as', 'You have it'),
                      Icons.check_circle,
                      context.palette.leaf,
                      groups.owned,
                      factor,
                      owned: true,
                    ),
                    _group(
                      context.t('Supermarché', 'Supermarket'),
                      Icons.shopping_cart_outlined,
                      context.palette.ink,
                      groups.supermarket,
                      factor,
                    ),
                    _group(
                      context.t('Épicerie spécialisée', 'Specialty grocery'),
                      Icons.storefront_outlined,
                      context.palette.ink,
                      groups.specialty,
                      factor,
                    ),
                    if (toBuy > 0 && food.known)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: _AddToShopping(
                          recipeId: recipe.id,
                          ids: [
                            for (final n in [...groups.supermarket, ...groups.specialty])
                              // Never put on the list something this person must not eat.
                              if (!n.item.optionnel &&
                                  !n.substitutes.any((s) => s.owned) &&
                                  !unsafeIds.contains(n.item.ingredientId))
                                n.item.ingredientId,
                          ],
                        ),
                      ),
                    SectionTitle(context.t('Étapes', 'Steps')),
                    for (final (index, step) in recipe.etapes.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 14,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(color: context.palette.leaf, shape: BoxShape.circle),
                              child: Text(
                                '${index + 1}',
                                style: theme.textTheme.labelLarge?.copyWith(color: context.palette.onLeaf),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [
                                    Text(step.texte, style: theme.textTheme.bodyLarge),
                                    if (step.minuteur case final seconds?)
                                      MetaPill(icon: Icons.timer_outlined, label: formatMinutes((seconds / 60).ceil())),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: ReportButton(recipe: recipe),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        BottomAction(
          child: FilledButton.icon(
            onPressed: () => context.push('/recette/${recipe.id}/cuisiner?portions=$servings'),
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(context.t('Commencer à cuisiner', 'Start cooking')),
          ),
        ),
      ],
    );
  }

  Widget _group(
    String title,
    IconData icon,
    Color color,
    List<NeededIngredient> items,
    double factor, {
    bool owned = false,
  }) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          title,
          trailing: Text('${items.length}', style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted)),
        ),
        Card(
          child: Column(
            children: [
              for (final (index, needed) in items.indexed) ...[
                if (index > 0) const Divider(indent: 48),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: Icon(
                          owned ? Icons.check_circle : Icons.radio_button_unchecked,
                          size: context.iconSize(22),
                          color: owned ? context.palette.leaf : context.palette.control,
                        ),
                      ),
                      IngredientImage(needed.item.ingredientId),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              '${needed.ingredient?.nomIn(context.lang) ?? needed.item.ingredientId}'
                              '${needed.item.optionnel ? context.t(' (optionnel)', ' (optional)') : ''}',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500),
                            ),
                            for (final s in needed.substitutes)
                              Row(
                                spacing: 6,
                                children: [
                                  Icon(
                                    Icons.swap_horiz,
                                    size: 16,
                                    color: s.owned ? context.palette.leaf : context.palette.muted,
                                  ),
                                  Flexible(
                                    child: Text(
                                      '${s.owned ? context.t('Tu as', 'You have') : context.t('Sinon', 'Or')}${context.t(' : ', ': ')}'
                                      '${s.ingredient.nomIn(context.lang).toLowerCase()} (${s.level.labelIn(context.lang)})',
                                      style: s.owned
                                          ? theme.textTheme.bodyMedium?.copyWith(
                                              color: context.palette.leaf,
                                              fontWeight: FontWeight.w600,
                                            )
                                          : theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                                    ),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                      Text(
                        formatQuantity(needed.item.quantite * factor, needed.item.unite, context.lang),
                        style: theme.textTheme.titleMedium?.copyWith(color: color),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

String _names(Iterable<String> names) {
  final list = names.toSet().toList();
  return list.length < 2 ? list.join() : '${list.sublist(0, list.length - 1).join(', ')} et ${list.last}';
}

/// Allergies and diet come before anything else on the card.
class _SafetyBanner extends StatelessWidget {
  const _SafetyBanner({required this.text, this.danger = false});

  final String text;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: danger ? p.chiliSoft : p.leafSoft, borderRadius: BorderRadius.circular(14)),
      child: Row(
        spacing: 12,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(danger ? Icons.report_gmailerrorred : Icons.shield_outlined, color: danger ? p.chili : p.leaf),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: danger ? p.chili : p.leafDeep, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _FavouriteButton extends ConsumerWidget {
  const _FavouriteButton({required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favourites = ref.watch(favouritesProvider);
    final on = favourites.value?.contains(recipeId) ?? false;
    return IconButton(
      // Readable on any photo.
      style: IconButton.styleFrom(backgroundColor: const Color(0x66000000), foregroundColor: Colors.white),
      tooltip: on
          ? context.t('Retirer de mes favoris', 'Remove from favourites')
          : context.t('Ajouter à mes favoris', 'Add to favourites'),
      onPressed: favourites.hasValue
          ? () {
              ref.read(analyticsProvider).log(on ? 'favori_retire' : 'favori_ajoute', {'recette': recipeId});
              ref.read(listsRepositoryProvider).setFavourite(ref.read(currentUidProvider), recipeId, !on);
            }
          : null,
      icon: Icon(on ? Icons.favorite : Icons.favorite_border, color: on ? const Color(0xFFFF8A7A) : null),
    );
  }
}

/// What is missing goes to the shopping list in one tap.
class _AddToShopping extends ConsumerWidget {
  const _AddToShopping({required this.recipeId, required this.ids});

  final String recipeId;
  final List<String> ids;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(shoppingProvider).value ?? const {};
    final pending = ids.where((id) => !list.containsKey(id)).toList();
    if (pending.isEmpty) {
      return OutlinedButton.icon(
        onPressed: () => context.go('/courses'),
        icon: const Icon(Icons.checklist),
        label: Text(context.t('Dans ma liste de courses', 'On my shopping list')),
      );
    }
    return FilledButton.tonalIcon(
      onPressed: () async {
        ref.read(analyticsProvider).log('courses_ajoutees', {'recette': recipeId, 'nb': pending.length});
        await ref
            .read(listsRepositoryProvider)
            .updateShopping(
              ref.read(currentUidProvider),
              set: {for (final id in pending) id: ShoppingItem(recetteId: recipeId)},
            );
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.t(
                '${pending.length} ajouté${pending.length > 1 ? 's' : ''} à ta liste',
                '${pending.length} added to your list',
              ),
            ),
            action: SnackBarAction(label: context.t('Voir', 'View'), onPressed: () => context.go('/courses')),
          ),
        );
      },
      icon: const Icon(Icons.add_shopping_cart),
      label: Text(
        context.t('Ajouter à ma liste de courses (${pending.length})', 'Add to my shopping list (${pending.length})'),
      ),
    );
  }
}

/// The signature of demo cards loaded on dev and the emulator (tool/seed_world.py): never a real cook.
const demoSignature = 'Fiche de démonstration';
