import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../ingredients/domain/ingredient.dart';

/// Opens the list of the recipe's spices, each with the shop that sells it. Takes no room when there is nothing to say.
class SpiceSourcesButton extends ConsumerWidget {
  const SpiceSourcesButton({super.key, required this.recipeId, required this.ingredients});

  final String recipeId;

  /// The recipe's ingredients this person may eat.
  final List<Ingredient> ingredients;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = [
      // What the supermarket doesn't have comes first: it is the reason to open this list.
      for (final aisle in [Aisle.specialty, Aisle.supermarket])
        for (final i in ingredients)
          if (i.rayon == aisle && i.ouTrouver != null) i,
    ];
    if (items.isEmpty) return const SizedBox.shrink();
    // Ginger, fresh chili and lemongrass live in the fridge. Anything else (palm nut concentrate, tuna) is not a spice.
    final onlySpices = items.every((i) => i.zone == Zone.spices || i.zone == Zone.fridge);
    final title = onlySpices
        ? context.t('Où trouver ces épices', 'Where to find these spices')
        : context.t('Où trouver ces épices et produits', 'Where to find these spices and products');
    return Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: () {
          ref.read(analyticsProvider).log('epices_vues', {'recette': recipeId, 'nb': items.length});
          _show(context, title, items);
        },
        icon: const Icon(Icons.spa_outlined),
        label: Text(title),
      ),
    );
  }

  void _show(BuildContext page, String title, List<Ingredient> items) => showModalBottomSheet<void>(
    context: page,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(title, style: theme.textTheme.titleLarge)),
              const SizedBox(height: 8),
              for (final (index, i) in items.indexed) ...[
                if (index > 0) const Divider(),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        i.nomIn(context.lang),
                        style: theme.textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        typeset(i.ouTrouverIn(context.lang) ?? ''),
                        style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: () {
                  Navigator.of(context).pop();
                  page.push('/ou-acheter?articles=${items.map((i) => i.id).join(',')}');
                },
                icon: const Icon(Icons.place_outlined),
                label: Text(context.t('Voir les magasins près de moi', 'See shops near me')),
              ),
            ],
          ),
        ),
      );
    },
  );
}
