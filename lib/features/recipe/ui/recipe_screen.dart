import 'package:flutter/material.dart';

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
    final toBuy = groups.toBuy;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: [
              if (recipe.photo != null) ...[
                DishPhoto(photo: recipe.photo, aspectRatio: 16 / 10, radius: 20),
                const SizedBox(height: 16),
              ],
              Text(recipe.titre, style: theme.textTheme.headlineMedium),
              const SizedBox(height: 12),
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
              if (recipe.valideeParNom != null) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: context.palette.leafSoft, borderRadius: BorderRadius.circular(14)),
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
