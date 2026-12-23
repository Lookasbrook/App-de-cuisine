import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/pressable.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../data/suggestion_repository.dart';
import '../domain/suggestion.dart';

/// Today's best dishes across every cuisine, straight from the kitchen.
class TodayDishes extends ConsumerWidget {
  const TodayDishes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = ref.watch(suggestionsProvider(null));
    Widget note(String text) => Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.muted));
    return switch (today) {
      AsyncValue(hasValue: true, :final value!) when value.plats.isNotEmpty => Row(
        spacing: 10,
        children: [
          for (final (index, dish) in value.plats.take(2).indexed)
            Expanded(
              child: _TodayDish(dish: dish, rank: index + 1),
            ),
        ],
      ),
      AsyncValue(hasValue: true) => note(
        context.t('Ajoute quelques ingrédients pour des idées.', 'Add a few ingredients for ideas.'),
      ),
      AsyncValue(hasError: true) => note(
        context.t(
          'Les idées du jour ne sont pas disponibles pour l’instant.',
          'Today’s ideas aren’t available right now.',
        ),
      ),
      _ => const Padding(padding: EdgeInsets.only(top: 16), child: LinearProgressIndicator(minHeight: 2)),
    };
  }
}

/// A plate worth stopping for: the photo first, the words on it.
class _TodayDish extends ConsumerWidget {
  const _TodayDish({required this.dish, required this.rank});

  final DishSuggestion dish;
  final int rank;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final missing = dish.manquants.length;
    final bare = ref.watch(kitchenProvider.select((k) => k.value?.articles.isEmpty ?? true));
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return SizedBox(
      height: 190 * scale,
      child: Pressable(
        child: Material(
          color: context.palette.sunken,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            fit: StackFit.expand,
            children: [
              LayoutBuilder(
                builder: (context, box) => LivingPhoto(
                  photo: dish.photo,
                  aspectRatio: box.maxWidth / box.maxHeight,
                  steam: ref.watch(servedHotProvider(dish.recetteId)),
                  shade: true,
                  delay: Duration(milliseconds: 250 * (rank - 1)),
                ),
              ),
              if (!bare && dish.aUtiliserVite.isNotEmpty)
                Positioned(
                  top: 10,
                  left: 10,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.palette.mango,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      child: Text(
                        context.t('À finir vite', 'Use soon'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: context.palette.onMango,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 11,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      dish.titreIn(context.lang),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                    ),
                    Text(
                      // Nothing listed at home yet: « 10 to buy » would only discourage.
                      bare
                          ? formatMinutes(dish.temps)
                          : '${formatMinutes(dish.temps)} · ${missing == 0 ? context.t('tu as tout', 'you have it all') : context.t('$missing à acheter', '$missing to buy')}',
                      maxLines: 2,
                      style: theme.textTheme.labelMedium?.copyWith(color: const Color(0xE6FFFFFF)),
                    ),
                  ],
                ),
              ),
              Material(
                type: MaterialType.transparency,
                child: InkWell(
                  onTap: () {
                    ref.read(analyticsProvider).log('plat_du_jour_choisi', {'recette': dish.recetteId, 'rang': rank});
                    context.push('/recette/${dish.recetteId}');
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
