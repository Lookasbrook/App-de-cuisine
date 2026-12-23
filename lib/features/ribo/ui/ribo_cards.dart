import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/ui.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/ui/ingredient_image.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../profile/domain/food_profile.dart';
import '../../profile/profile_providers.dart';
import '../../recipe/domain/recipe.dart';
import '../../suggestions/domain/suggestion.dart';
import '../domain/ribo_message.dart';
import '../ribo_chat.dart';
import 'ribo_screen.dart';

/// Validated dishes, big enough to make you hungry, swiped sideways.
class RiboDishes extends ConsumerWidget {
  const RiboDishes({super.key, required this.dishes});

  final List<DishSuggestion> dishes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: SizedBox(
        height: 200 * scale,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          itemCount: dishes.length,
          separatorBuilder: (_, _) => const SizedBox(width: 12),
          itemBuilder: (context, index) {
            final dish = dishes[index];
            final missing = dish.manquants.length;
            return SizedBox(
              width: 230 * scale,
              child: Material(
                borderRadius: BorderRadius.circular(12),
                clipBehavior: Clip.antiAlias,
                color: context.palette.sunken,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    LivingPhoto(
                      photo: dish.photo,
                      aspectRatio: 230 / 200,
                      steam: ref.watch(servedHotProvider(dish.recetteId)),
                      shade: true,
                      delay: Duration(milliseconds: 200 * index),
                    ),
                    Positioned(
                      left: 14,
                      right: 14,
                      bottom: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dish.titreIn(context.lang),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${formatMinutes(dish.temps)} · ${missing == 0 ? context.t('tu as tout', 'you have it all') : context.t('$missing à acheter', '$missing to buy')}',
                            style: theme.textTheme.labelMedium?.copyWith(color: const Color(0xE6FFFFFF)),
                          ),
                        ],
                      ),
                    ),
                    Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        onTap: () {
                          ref.read(analyticsProvider).log('plat_choisi', {
                            'recette': dish.recetteId,
                            'rang': index + 1,
                            'depuis': 'ribo',
                          });
                          context.push('/recette/${dish.recetteId}');
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// What Ribo proposes to do. Nothing happens until the button is tapped, and the list can be corrected first.
class RiboActionCard extends ConsumerStatefulWidget {
  const RiboActionCard({super.key, required this.action});

  final RiboAction action;

  @override
  ConsumerState<RiboActionCard> createState() => _RiboActionCardState();
}

class _RiboActionCardState extends ConsumerState<RiboActionCard> with AutomaticKeepAliveClientMixin {
  late final Set<String> _kept = widget.action.ids.toSet().difference(widget.action.unsure);
  bool _busy = false;
  bool _done = false;

  // Scrolled out of view, the card must still remember that it was confirmed.
  @override
  bool get wantKeepAlive => true;

  Future<void> _confirm() async {
    final action = widget.action;
    if (action.kind == RiboActionKind.open) {
      ref.read(analyticsProvider).log('ribo_action', {'type': action.kind.id, 'nb': 0});
      return openRibo(context, action.value);
    }
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    try {
      await ref.read(riboChatProvider.notifier).apply(action, [
        for (final id in action.ids)
          if (_kept.contains(id)) id,
      ]);
      unawaited(HapticFeedback.lightImpact());
      if (mounted) setState(() => _done = true);
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(Failure.from(error).messageIn(lang))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final p = context.palette;
    final action = widget.action;
    final lang = context.lang;
    if (action.kind == RiboActionKind.open && riboRoute(action.value) == null) return const SizedBox.shrink();
    if (action.kind == RiboActionKind.swap) return _Swaps(action);
    final country = action.value.startsWith('pays:')
        ? (ref.watch(cuisinesProvider).value ?? const []).where((c) => c.id == action.value.substring(5)).firstOrNull
        : null;
    final (icon, title, button, done) = switch (action.kind) {
      RiboActionKind.buy => (
        Icons.shopping_basket_outlined,
        context.t('À mettre dans tes courses', 'For your shopping list'),
        context.t('Ajouter à mes courses', 'Add to my list'),
        context.t('C’est dans tes courses', 'On your list'),
      ),
      RiboActionKind.stock => (
        Icons.kitchen_outlined,
        context.t('À ranger dans ta cuisine', 'For your kitchen'),
        context.t('Ranger dans ma cuisine', 'Put in my kitchen'),
        context.t('Rangé dans ta cuisine', 'In your kitchen'),
      ),
      RiboActionKind.finish => (
        Icons.remove_circle_outline,
        context.t('Terminé dans ta cuisine', 'Finished in your kitchen'),
        context.t('Retirer de ma cuisine', 'Take out of my kitchen'),
        context.t('Retiré de ta cuisine', 'Taken out'),
      ),
      RiboActionKind.exclude => (
        Icons.block,
        context.t('Tu n’en manges pas', 'You don’t eat it'),
        context.t('Ne plus m’en proposer', 'Stop suggesting it'),
        context.t('Ces plats seront écartés', 'These dishes will be left out'),
      ),
      RiboActionKind.allergy => (
        Icons.health_and_safety_outlined,
        context.t('Tes allergies', 'Your allergies'),
        context.t('Ajouter à mes allergies', 'Add to my allergies'),
        context.t('Ajouté à tes allergies', 'Added to your allergies'),
      ),
      RiboActionKind.diet => (
        Diet.fromId(action.value).icon,
        Diet.fromId(action.value).labelIn(lang),
        context.t('En faire mon alimentation', 'Make it my diet'),
        context.t('C’est ton alimentation', 'It’s your diet now'),
      ),
      RiboActionKind.goal => (
        Icons.fitness_center,
        Goal.fromId(action.value).labelIn(lang),
        context.t('En faire mon objectif', 'Make it my goal'),
        context.t('C’est ton objectif', 'It’s your goal now'),
      ),
      // Shown by its own card, above.
      RiboActionKind.swap => (Icons.swap_horiz, '', '', ''),
      RiboActionKind.open => (
        Icons.arrow_forward,
        '',
        switch (action.value) {
          'photo' => context.t('Prendre une photo', 'Take a photo'),
          'cuisine' => context.t('Ouvrir ma cuisine', 'Open my kitchen'),
          'courses' => context.t('Voir mes courses', 'See my shopping list'),
          'profil' => context.t('Ouvrir mon profil', 'Open my profile'),
          'explorer' => context.t('Explorer les cuisines', 'Explore cuisines'),
          final v when v.startsWith('cuisiner:') => context.t('Ouvrir la recette', 'Open the recipe'),
          _ => context.t(
            'Voir les plats · ${country?.nomIn(lang) ?? ''}',
            'See the dishes · ${country?.nomIn(lang) ?? ''}',
          ),
        },
        '',
      ),
    };
    if (action.kind == RiboActionKind.open) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: OutlinedButton.icon(onPressed: _confirm, icon: Icon(icon), label: Text(button)),
      );
    }
    final names = ref.watch(ingredientsByIdProvider).value ?? const {};
    String name(String id) =>
        action.kind == RiboActionKind.allergy ? Allergen.fromId(id)?.labelIn(lang) ?? '' : names[id]?.nomIn(lang) ?? '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleMedium),
          if (action.kind.hasIds)
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final id in action.ids)
                  // A name not loaded yet is never shown as a technical id.
                  if (name(id).isNotEmpty)
                    FilterChip(
                      label: _ChipLabel(
                        name(id),
                        image: action.kind != RiboActionKind.allergy && ref.watch(ingredientImagesProvider).contains(id)
                            ? id
                            : null,
                        kept: _kept.contains(id),
                      ),
                      // 44 pt tall with or without a picture.
                      padding: const EdgeInsets.all(6),
                      selected: _kept.contains(id),
                      // The label carries its own sign: the built-in one would cover the picture.
                      showCheckmark: false,
                      selectedColor: p.leafSoft,
                      side: BorderSide.none,
                      onSelected: _done || _busy ? null : (on) => setState(() => on ? _kept.add(id) : _kept.remove(id)),
                    ),
              ],
            ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: _done
                ? Row(
                    key: const ValueKey('done'),
                    mainAxisAlignment: MainAxisAlignment.center,
                    spacing: 8,
                    children: [
                      Icon(Icons.check_circle, color: p.leaf),
                      Flexible(
                        child: Text(done, style: Theme.of(context).textTheme.titleSmall?.copyWith(color: p.leafDeep)),
                      ),
                    ],
                  )
                : SizedBox(
                    key: const ValueKey('ask'),
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _busy || (action.kind.hasIds && _kept.isEmpty) ? null : _confirm,
                      child: Text(button),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// An ingredient to keep or leave out: its picture in full, its name, and whether it is kept.
class _ChipLabel extends StatelessWidget {
  const _ChipLabel(this.name, {required this.image, required this.kept});

  final String name;

  /// The id of its picture; null without one.
  final String? image;
  final bool kept;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: 32),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (image case final id?) IngredientImage(id, size: 32),
        // Two lines rather than cut off, with a large text size.
        Flexible(child: Text(name, softWrap: true, maxLines: 2, overflow: TextOverflow.ellipsis)),
        Icon(
          kept ? Icons.check_circle : Icons.circle_outlined,
          size: context.iconSize(18),
          color: kept ? context.palette.leaf : context.palette.control,
        ),
      ],
    ),
  );
}

/// What can stand in for an ingredient, from the checked list, with what the person already has first.
class _Swaps extends ConsumerWidget {
  const _Swaps(this.action);

  final RiboAction action;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final lang = context.lang;
    final theme = Theme.of(context);
    final names = ref.watch(ingredientsByIdProvider).value ?? const {};
    final wanted = names[action.value];
    if (wanted == null) return const SizedBox.shrink();
    final owned = ref.watch(kitchenProvider).value?.articles.keys.toSet() ?? const <String>{};
    final food = ref.watch(foodProfileProvider);
    final options = [
      for (final o in action.options)
        // Checked again here: the profile may have changed since the answer.
        if (names[o.ingredientId] case final ingredient? when !ingredient.unsafeFor(food))
          (ingredient, o.level, owned.contains(o.ingredientId)),
    ];
    if (options.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Text(
            context.t(
              'À la place de\u00A0: ${wanted.nomIn(lang).toLowerCase()}',
              'Instead of ${wanted.nomIn(lang).toLowerCase()}',
            ),
            style: theme.textTheme.titleMedium,
          ),
          for (final (ingredient, level, has) in [...options.where((o) => o.$3), ...options.where((o) => !o.$3)])
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                spacing: 12,
                children: [
                  IngredientImage(ingredient.id, size: 44),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(ingredient.nomIn(lang), style: theme.textTheme.bodyLarge),
                        // On its own line: a large text size never squeezes the name.
                        if (has)
                          Text(
                            context.t('Tu l’as', 'You have it'),
                            style: theme.textTheme.labelLarge?.copyWith(color: p.leaf),
                          ),
                        Text(
                          capitalize(level.labelIn(lang)),
                          style: theme.textTheme.bodySmall?.copyWith(color: p.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
