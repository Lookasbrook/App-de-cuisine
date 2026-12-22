import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/ui/ingredient_image.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../data/lists_repository.dart';
import '../domain/shopping_item.dart';

/// What to buy, by aisle. Bought items go into the kitchen only when the person says so.
class ShoppingScreen extends ConsumerStatefulWidget {
  const ShoppingScreen({super.key});

  @override
  ConsumerState<ShoppingScreen> createState() => _ShoppingScreenState();
}

class _ShoppingScreenState extends ConsumerState<ShoppingScreen> {
  var _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('courses_vues');
    // A « added to your list » message from the recipe must not cover the « put away » button.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();
    });
  }

  Future<void> _toggle(String id, ShoppingItem item) => ref
      .read(listsRepositoryProvider)
      .updateShopping(
        ref.read(currentUidProvider),
        set: {id: ShoppingItem(done: !item.done, recetteId: item.recetteId)},
      );

  Future<void> _storeBought(Map<String, ShoppingItem> list, Map<String, Ingredient> names) async {
    // Only catalogue ingredients can go in the kitchen; the others stay on the list, ticked.
    final bought = [
      for (final MapEntry(:key, :value) in list.entries)
        if (value.done && names.containsKey(key)) key,
    ];
    if (bought.isEmpty) return;
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    final kitchen = ref.read(kitchenProvider).value;
    final zones = kitchen?.zones ?? const KitchenConfig().zones;
    final stocked = kitchen?.articles ?? const <String, PantryItem>{};
    setState(() => _busy = true);
    try {
      final uid = ref.read(currentUidProvider);
      // An ingredient already in the kitchen keeps its zone, quantity and expiry date, unless it had expired:
      // then the one just bought replaces it.
      final today = ref.read(clockProvider)();
      final fresh = {
        for (final id in bought)
          if (stocked[id] case final old when old == null || old.isExpired(today))
            id: PantryItem(zone: old?.zone ?? names[id]!.zone.within(zones)),
      };
      if (fresh.isNotEmpty) await ref.read(kitchenRepositoryProvider).updateArticles(uid, set: fresh);
      await ref.read(listsRepositoryProvider).updateShopping(uid, remove: bought);
      ref.read(analyticsProvider).log('courses_rangees', {'nb': bought.length});
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            lang.t(
              '${bought.length} ingrédient${bought.length > 1 ? 's' : ''} rangé${bought.length > 1 ? 's' : ''} dans ta cuisine',
              '${bought.length} ingredient${bought.length > 1 ? 's' : ''} put away in your kitchen',
            ),
          ),
        ),
      );
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(Failure.from(error).messageIn(lang))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(titleSpacing: 16, title: Text(context.t('Courses', 'Shopping'))),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: AsyncView(
            value: ref.watch(shoppingProvider),
            onRetry: () => ref.invalidate(shoppingProvider),
            builder: (list) => AsyncView(
              value: ref.watch(ingredientsByIdProvider),
              onRetry: () => ref.invalidate(ingredientsProvider),
              builder: (names) => list.isEmpty ? _empty(context) : _list(context, list, names),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _empty(BuildContext context) {
    final p = context.palette;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        // What a full basket looks like, faded: they are not on the list.
        Opacity(
          opacity: 0.38,
          child: Row(
            spacing: 8,
            children: [
              for (final id in ['tomate', 'oignon', 'citron', 'riz_long'])
                Expanded(child: FittedBox(child: IngredientImage(id, size: 80))),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(context.t('Ta liste est vide', 'Your list is empty'), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 6),
        Text(
          context.t(
            'Ouvre une recette et ajoute d’un geste ce qui te manque.',
            'Open a recipe and add what you’re missing in one tap.',
          ),
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.muted),
        ),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => context.push('/cuisines'),
          child: Text(context.t('Trouver un plat', 'Find a dish')),
        ),
        const RestockSuggestions(),
      ],
    );
  }

  Widget _list(BuildContext context, Map<String, ShoppingItem> list, Map<String, Ingredient> names) {
    final lang = context.lang;
    final p = context.palette;
    String name(String id) => names[id]?.nomIn(lang) ?? capitalize(id.replaceAll('_', ' '));
    final byAisle = <Aisle, List<String>>{};
    for (final id in list.keys) {
      (byAisle[names[id]?.rayon ?? Aisle.supermarket] ??= []).add(id);
    }
    for (final ids in byAisle.values) {
      ids.sort((a, b) {
        final done = (list[a]!.done ? 1 : 0) - (list[b]!.done ? 1 : 0);
        return done != 0 ? done : name(a).compareTo(name(b));
      });
    }
    final bought = [
      for (final MapEntry(:key, :value) in list.entries)
        if (value.done && names.containsKey(key)) key,
    ].length;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Text(
                context.t(
                  '${list.length - bought} à acheter${bought > 0 ? ' · $bought dans le panier' : ''}',
                  '${list.length - bought} to buy${bought > 0 ? ' · $bought in the basket' : ''}',
                ),
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: p.muted),
              ),
              if (list.values.any((i) => !i.done))
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(padding: const EdgeInsets.only(right: 12)),
                    onPressed: () => context.push(
                      '/ou-acheter?articles=${[for (final MapEntry(:key, :value) in list.entries)
                        if (!value.done) key].join(',')}',
                    ),
                    icon: const Icon(Icons.place_outlined),
                    label: Text(context.t('Où l’acheter', 'Where to buy')),
                  ),
                ),
              for (final aisle in Aisle.values)
                if (byAisle[aisle] case final ids?) ...[
                  SectionTitle(
                    aisle == Aisle.specialty
                        ? context.t('Épicerie spécialisée', 'Specialty grocery')
                        : context.t('Supermarché', 'Supermarket'),
                  ),
                  Card(
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (final (index, id) in ids.indexed) ...[
                          if (index > 0) const Divider(indent: 56, height: 1),
                          CheckboxListTile(
                            controlAffinity: ListTileControlAffinity.leading,
                            value: list[id]!.done,
                            onChanged: _busy ? null : (_) => _toggle(id, list[id]!),
                            title: Text(
                              name(id),
                              style: list[id]!.done
                                  ? TextStyle(decoration: TextDecoration.lineThrough, color: p.muted)
                                  : null,
                            ),
                            secondary: IconButton(
                              tooltip: context.t('Retirer ${name(id)}', 'Remove ${name(id)}'),
                              icon: Icon(Icons.close, color: p.muted),
                              onPressed: _busy
                                  ? null
                                  : () => ref
                                        .read(listsRepositoryProvider)
                                        .updateShopping(ref.read(currentUidProvider), remove: [id]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              const RestockSuggestions(),
            ],
          ),
        ),
        if (bought > 0)
          BottomAction(
            child: FilledButton.icon(
              onPressed: _busy ? null : () => _storeBought(list, names),
              icon: _busy
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.kitchen_outlined),
              label: Text(
                bought == 1
                    ? context.t('Ranger l’article acheté dans ma cuisine', 'Put the bought item in my kitchen')
                    : context.t(
                        'Ranger les $bought achetés dans ma cuisine',
                        'Put the $bought bought items in my kitchen',
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

/// What will soon run out of time in the kitchen: buy it again before it is missed. Nothing is added alone.
class RestockSuggestions extends ConsumerWidget {
  const RestockSuggestions({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(shoppingProvider).value ?? const <String, ShoppingItem>{};
    final names = ref.watch(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    final today = ref.watch(clockProvider)();
    final soon = [
      for (final entry in ref.watch(kitchenProvider).value?.useSoon(today) ?? const <MapEntry<String, PantryItem>>[])
        if (!list.containsKey(entry.key) && names.containsKey(entry.key)) entry,
    ];
    if (soon.isEmpty) return const SizedBox.shrink();
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(context.t('À racheter bientôt', 'Buy again soon')),
        for (final (index, MapEntry(:key, :value)) in soon.take(5).indexed) ...[
          if (index > 0) const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: IngredientImage(key),
            title: Text(names[key]!.nomIn(context.lang)),
            subtitle: Text(switch (value.daysLeft(today)!) {
              < 0 => context.t('Périmé dans ta cuisine', 'Expired in your kitchen'),
              0 => context.t('Se perd aujourd’hui', 'Goes off today'),
              1 => context.t('Se perd demain', 'Goes off tomorrow'),
              final days => context.t('Se perd dans $days jours', 'Goes off in $days days'),
            }, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.mangoInk)),
            trailing: TextButton(
              onPressed: () async {
                ref.read(analyticsProvider).log('rachat_ajoute');
                try {
                  await ref
                      .read(listsRepositoryProvider)
                      .updateShopping(ref.read(currentUidProvider), set: {key: const ShoppingItem()});
                } catch (error) {
                  if (context.mounted) showMessage(context, failureText(context, error));
                }
              },
              child: Text(
                context.t('Ajouter', 'Add'),
                semanticsLabel: context.t(
                  'Ajouter ${names[key]!.nomIn(context.lang)}',
                  'Add ${names[key]!.nomIn(context.lang)}',
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
