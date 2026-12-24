import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../cook_mode/cooking.dart';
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
import '../../../core/widgets/coach_tip.dart';
import '../../../core/widgets/ui.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../onboarding/data/tips_store.dart';
import '../../report/ui/report_sheet.dart';
import '../data/recipe_repository.dart';
import '../domain/recipe.dart';
import '../domain/shopping.dart';
import '../../ingredients/ui/ingredient_image.dart';
import 'dish_header.dart';
import 'rating.dart';
import 'spice_sources.dart';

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

  Widget _header({required String title, required String? photo}) => DishHeader(
    title: title,
    photo: photo,
    steam: ref.watch(servedHotProvider(widget.recipeId)),
    heroTag: dishHeroTag(widget.recipeId),
    actions: [_FavouriteButton(recipeId: widget.recipeId)],
  );

  Widget _content(Recipe recipe, Map<String, Ingredient> list) {
    final theme = Theme.of(context);
    final food = ref.watch(foodProfileProvider);
    // Start at the household size the person gave, rescaled from the cook's base portions.
    // A dish already on the stove goes on, with the amounts it was started with.
    final cooking = ref.watch(cookingProvider.select((s) => s.progress));
    final resumed = cooking?.recipeId == recipe.id ? cooking : null;
    final resumeAt = (resumed?.step ?? 0) > 0 ? resumed!.step : null;
    final servings = _servings ?? resumed?.servings ?? (food.completed ? food.household : recipe.portionsDeBase);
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
    final side = math.max(16.0, (MediaQuery.sizeOf(context).width - 600) / 2);
    return Column(
      children: [
        Expanded(
          child: CustomScrollView(
            slivers: [
              _header(title: typeset(recipe.titreIn(context.lang)), photo: recipe.photo),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(side, 18, side, 24),
                sliver: SliverList.list(
                  children: [
                    if (craving.isNotEmpty) ...[
                      Text(craving, style: theme.textTheme.headlineSmall?.copyWith(height: 1.3)),
                      const SizedBox(height: 16),
                    ],
                    if (recipe.descriptionIn(context.lang) case final description?) ...[
                      Text(typeset(description), style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 16),
                    ],
                    Text.rich(
                      TextSpan(
                        text: '${formatMinutes(recipe.temps)}  ·  ${recipe.niveau.labelIn(context.lang)}  ·  ',
                        children: [
                          TextSpan(
                            text: toBuy == 0
                                ? context.t('tu as tout', 'you have it all')
                                : context.t('$toBuy à acheter', '$toBuy to buy'),
                            // Something missing is mango, never red (DESIGN.md).
                            style: TextStyle(color: toBuy == 0 ? context.palette.leaf : context.palette.mangoInk),
                          ),
                        ],
                      ),
                      style: theme.textTheme.titleMedium,
                    ),
                    if (recipe.validee) RatingLine(recipeId: recipe.id),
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
                          'Attention : ce plat contient ${_names(risky.where((r) => !r.optional).map((r) => r.ingredient.nomIn(context.lang)), context.lang)}, que tu ne manges pas.',
                          'Careful: this dish contains ${_names(risky.where((r) => !r.optional).map((r) => r.ingredient.nomIn(context.lang)), context.lang)}, which you don’t eat.',
                        ),
                      )
                    else if (risky.isNotEmpty)
                      _SafetyBanner(
                        text: context.t(
                          'Fais-le sans ${_names(risky.map((r) => r.ingredient.nomIn(context.lang).toLowerCase()), context.lang)} : c’est facultatif, et tu n’en manges pas.',
                          'Make it without ${_names(risky.map((r) => r.ingredient.nomIn(context.lang).toLowerCase()), context.lang)}: it’s optional, and you don’t eat it.',
                        ),
                      ),
                    if (contains.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text.rich(
                        TextSpan(
                          text: context.t('Contient\u00A0: ', 'Contains: '),
                          children: [
                            for (final (i, a) in Allergen.values.where(contains.contains).indexed) ...[
                              if (i > 0) const TextSpan(text: ', '),
                              TextSpan(
                                text: a.labelIn(context.lang).toLowerCase(),
                                // This person's own allergy must jump out of the line.
                                style: food.allergies.contains(a)
                                    ? TextStyle(color: context.palette.chili, fontWeight: FontWeight.w700)
                                    : null,
                              ),
                            ],
                          ],
                        ),
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                    if (recipe.valideeParNom case final cook?) ...[
                      const SizedBox(height: 8),
                      // Honest about demo cards: no cook has checked them yet (dev and emulator only).
                      Text(
                        cook == demoSignature
                            ? context.t(
                                'Fiche de démonstration\u00A0: une cuisinière doit encore la valider.',
                                'Demo card: a cook still has to check it.',
                              )
                            : context.t('Validée par $cook', 'Checked by $cook'),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cook == demoSignature ? context.palette.muted : context.palette.leaf,
                          fontWeight: cook == demoSignature ? null : FontWeight.w600,
                        ),
                      ),
                    ],
                    // Recipes are the cooks' own words: said when a recipe has no English version yet.
                    if (context.lang == Lang.en && !recipe.inEnglish) ...[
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
                    // Under the allergy warnings, which always come first, and right above the servings it talks about.
                    const CoachTip(Tip.recipe, padding: EdgeInsets.only(top: 16)),
                    const SizedBox(height: 12),
                    Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            context.t(
                              'Pour $servings personne${servings > 1 ? 's' : ''}',
                              'For $servings ${servings > 1 ? 'people' : 'person'}',
                            ),
                            style: theme.textTheme.titleLarge,
                          ),
                        ),
                        IconButton.outlined(
                          tooltip: context.t('Moins de portions', 'Fewer servings'),
                          onPressed: servings > 1 ? () => _setServings(servings - 1) : null,
                          icon: const Icon(Icons.remove),
                        ),
                        IconButton.outlined(
                          tooltip: context.t('Plus de portions', 'More servings'),
                          onPressed: servings < maxServings ? () => _setServings(servings + 1) : null,
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                    if (servings != recipe.portionsDeBase && recipe.cooked)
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
                    SectionTitle(
                      context.t('Ingrédients', 'Ingredients'),
                      padding: const EdgeInsets.fromLTRB(0, 24, 0, 0),
                    ),
                    _group(context.t('Tu l’as', 'You have it'), groups.owned, factor),
                    _group(context.t('Supermarché', 'Supermarket'), groups.supermarket, factor),
                    _group(context.t('Épicerie spécialisée', 'Specialty grocery'), groups.specialty, factor),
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
                    if (toBuy > 0)
                      TextButton.icon(
                        onPressed: () => context.push(
                          '/ou-acheter?articles=${[
                            for (final n in [...groups.specialty, ...groups.supermarket])
                              if (!unsafeIds.contains(n.item.ingredientId)) n.item.ingredientId,
                          ].join(',')}',
                        ),
                        icon: const Icon(Icons.place_outlined),
                        label: Text(
                          toBuy > 1
                              ? context.t('Où les acheter', 'Where to buy them')
                              : context.t('Où l’acheter', 'Where to buy it'),
                        ),
                      ),
                    SpiceSourcesButton(
                      recipeId: recipe.id,
                      ingredients: [
                        for (final i in recipe.ingredients)
                          if (!unsafeIds.contains(i.ingredientId)) ?list[i.ingredientId],
                      ],
                    ),
                    SectionTitle(context.t('Étapes', 'Steps')),
                    for (final (index, step) in recipe.etapes.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 14,
                          children: [
                            SizedBox(
                              width: 24 * MediaQuery.textScalerOf(context).scale(1),
                              child: Text(
                                '${index + 1}',
                                style: theme.textTheme.titleLarge?.copyWith(color: context.palette.leaf, height: 1.2),
                              ),
                            ),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 6,
                                  children: [
                                    Text(typeset(step.textIn(context.lang, factor)), style: theme.textTheme.bodyLarge),
                                    if (step.minuteur case final seconds?)
                                      Text(
                                        context.t(
                                          'Minuteur de ${formatTimer(seconds)}',
                                          '${formatTimer(seconds)} timer',
                                        ),
                                        style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (recipe.astuceIn(context.lang) case final tip?) ...[
                      SectionTitle(context.t('Bon à savoir', 'Good to know')),
                      Text(typeset(tip), style: theme.textTheme.bodyLarge),
                      const SizedBox(height: 12),
                    ],
                    // The rules only take ratings on a published recipe.
                    if (recipe.validee) ...[
                      const SizedBox(height: 16),
                      RateRecipe(recipeId: recipe.id),
                      const SizedBox(height: 12),
                    ],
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
          child: FilledButton(
            onPressed: () => context.push('/recette/${recipe.id}/cuisiner?portions=$servings'),
            child: Text(
              resumeAt == null
                  ? context.t('Commencer à cuisiner', 'Start cooking')
                  : context.t('Reprendre à l’étape ${resumeAt + 1}', 'Resume at step ${resumeAt + 1}'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _group(String title, List<NeededIngredient> items, double factor) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 12, 0, 4),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted)),
                ),
              ),
              Text('${items.length}', style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted)),
            ],
          ),
        ),
        for (final (index, needed) in items.indexed) ...[
          if (index > 0) const Divider(),
          InkWell(
            onTap: needed.substitutes.isEmpty ? null : () => _showSubstitutes(needed),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Row(
                  spacing: 12,
                  children: [
                    IngredientImage(needed.item.ingredientId),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 1,
                        children: [
                          Text(
                            '${needed.ingredient?.nomIn(context.lang) ?? capitalize(needed.item.ingredientId.replaceAll('_', ' '))}'
                            '${needed.item.optionnel ? context.t(' (optionnel)', ' (optional)') : ''}',
                            style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w500),
                          ),
                          if (needed.substitutes.isNotEmpty) _substituteLine(needed),
                        ],
                      ),
                    ),
                    Text(
                      formatQuantity(needed.item.quantite * factor, needed.item.unite, context.lang),
                      style: theme.textTheme.titleMedium,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  /// One line only: what the person already has, or else the closest thing. The rest is one tap away.
  Widget _substituteLine(NeededIngredient needed) {
    final best = needed.substitutes.where((s) => s.owned).firstOrNull ?? needed.substitutes.first;
    final more = needed.substitutes.length - 1;
    final name = best.ingredient.nomIn(context.lang).toLowerCase();
    return Text(
      '${best.owned ? context.t('tu as $name', 'you have $name') : context.t('ou $name', 'or $name')}'
      '${more > 0 ? '  +\u00A0$more' : ''}',
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: best.owned ? context.palette.leaf : context.palette.muted,
        fontWeight: best.owned ? FontWeight.w600 : null,
      ),
    );
  }

  void _showSubstitutes(NeededIngredient needed) {
    ref.read(analyticsProvider).log('remplacements_vus');
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                context.t(
                  'À la place de\u00A0: ${needed.ingredient?.nomIn(context.lang).toLowerCase() ?? ''}',
                  'Instead of ${needed.ingredient?.nomIn(context.lang).toLowerCase() ?? ''}',
                ),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              for (final s in needed.substitutes)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(s.ingredient.nomIn(context.lang)),
                  subtitle: Text(capitalize(s.level.labelIn(context.lang))),
                  trailing: s.owned
                      ? Text(
                          context.t('tu l’as', 'you have it'),
                          style: Theme.of(context).textTheme.labelLarge?.copyWith(color: context.palette.leaf),
                        )
                      : null,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

String _names(Iterable<String> names, Lang lang) {
  final list = names.toSet().toList();
  return list.length < 2
      ? list.join()
      : '${list.sublist(0, list.length - 1).join(', ')} ${lang.t('et', 'and')} ${list.last}';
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
