import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../ingredients/ui/ingredient_image.dart';
import '../../profile/domain/food_profile.dart';
import '../../profile/profile_providers.dart';
import '../../recipe/domain/recipe.dart';
import '../cooking.dart';
import '../domain/step_ingredients.dart';

/// Why to be careful with this one. The recipe names it, so it is never hidden without a word.
class _Warning extends StatelessWidget {
  const _Warning(this.text);

  final String text;

  /// Null when this person can eat it.
  static _Warning? of(BuildContext context, FoodProfile food, Ingredient? ingredient, {required bool optional}) {
    if (!food.known || ingredient == null || !ingredient.unsafeFor(food)) return null;
    return _Warning(
      optional
          ? context.t('Tu l’évites : n’en mets pas', 'You avoid this: leave it out')
          : context.t('Contient ce que tu évites', 'Contains what you avoid'),
    );
  }

  static _Warning unchecked(BuildContext context) =>
      _Warning(context.t('Allergies à vérifier', 'Allergies not checked'));

  @override
  Widget build(BuildContext context) => Row(
    spacing: 6,
    children: [
      Icon(Icons.shield_outlined, size: context.iconSize(18), color: context.palette.chili),
      Expanded(
        child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.chili)),
      ),
    ],
  );
}

/// What to have at hand for this step, seen at a glance with busy hands.
class StepIngredients extends ConsumerWidget {
  const StepIngredients({super.key, required this.recipe, required this.step, required this.factor});

  final Recipe recipe;
  final int step;
  final double factor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(ingredientsByIdProvider).value;
    if (names == null) return const SizedBox.shrink();
    final uses = stepIngredients(recipe, names);
    final food = ref.watch(foodProfileProvider);
    final here = uses[step];
    if (here.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Column(
      children: [
        if (!food.known) _Warning.unchecked(context),
        for (final (index, item) in here.indexed) ...[
          if (index > 0) const Divider(indent: 60),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              spacing: 14,
              children: [
                IngredientImage(item.ingredientId, size: 46),
                Expanded(
                  // The quantity goes under the name when the text is large.
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(names[item.ingredientId]!.nomIn(context.lang), style: theme.textTheme.titleMedium),
                      Text(quantityHere(uses, item, factor, context.lang), style: theme.textTheme.titleMedium),
                      ?_Warning.of(context, food, names[item.ingredientId], optional: item.optionnel),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

/// « 300 g », or « 300 g en tout » when other steps use it too: this one may only want a part.
String quantityHere(List<List<RecipeIngredient>> uses, RecipeIngredient item, double factor, Lang lang) {
  final amount = formatQuantity(item.quantite * factor, item.unite, lang);
  final shared = uses.where((s) => s.contains(item)).length > 1;
  return shared ? lang.t('$amount en tout', '$amount in all') : amount;
}

/// Everything to take out, ticked as it lands on the worktop, without leaving the step.
void showCookIngredients(BuildContext context, Recipe recipe, {required int servings}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => _IngredientsSheet(recipe, servings: servings),
);

class _IngredientsSheet extends ConsumerWidget {
  const _IngredientsSheet(this.recipe, {required this.servings});

  final Recipe recipe;
  final int servings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    final food = ref.watch(foodProfileProvider);
    final ready = ref.watch(cookingProvider.select((s) => s.progress?.ready)) ?? const <String>{};
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted);
    final factor = servings / recipe.portionsDeBase;
    final tools = [for (final f in recipe.fonctionsRequises) CookingFunction.labelOf(f, context.lang)];
    final tip = recipe.astuceIn(context.lang);
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Text(context.t('Ingrédients', 'Ingredients'), style: theme.textTheme.titleLarge),
          Text(
            context.t(
              'Pour $servings portion${servings > 1 ? 's' : ''}',
              'For $servings serving${servings > 1 ? 's' : ''}',
            ),
            style: muted,
          ),
          if (!food.known) Padding(padding: const EdgeInsets.only(top: 8), child: _Warning.unchecked(context)),
          const SizedBox(height: 8),
          for (final item in recipe.ingredients)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: ready.contains(item.ingredientId),
              onChanged: (_) => ref.read(cookingProvider.notifier).toggleReady(item.ingredientId),
              secondary: IngredientImage(item.ingredientId, size: 46),
              title: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                children: [
                  Text(
                    '${capitalize(names[item.ingredientId]?.nomIn(context.lang) ?? item.ingredientId.replaceAll('_', ' '))}'
                    '${item.optionnel ? context.t(' (optionnel)', ' (optional)') : ''}',
                    style: theme.textTheme.bodyLarge,
                  ),
                  Text(
                    formatQuantity(item.quantite * factor, item.unite, context.lang),
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: context.palette.leaf,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              subtitle: _Warning.of(context, food, names[item.ingredientId], optional: item.optionnel),
            ),
          if (tools.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(context.t('Il te faut aussi', 'You also need'), style: theme.textTheme.titleMedium),
            Text(capitalize(tools.join(', ')), style: theme.textTheme.bodyLarge),
          ],
          if (servings != recipe.portionsDeBase && recipe.cooked) ...[
            const SizedBox(height: 12),
            Text(
              context.t(
                'Les temps de cuisson sont prévus pour la quantité de départ : surveille ton plat.',
                'Cooking times are for the original amount: keep an eye on your dish.',
              ),
              style: muted,
            ),
          ],
          if (tip != null && tip.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(context.t('Bon à savoir', 'Good to know'), style: theme.textTheme.titleMedium),
            Text(typeset(tip), style: theme.textTheme.bodyLarge),
          ],
        ],
      ),
    );
  }
}
