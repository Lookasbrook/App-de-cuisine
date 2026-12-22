import '../../../app/brand.dart';

import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../suggestions/data/suggestion_repository.dart';
import '../../recipe/domain/recipe.dart';
import '../../profile/profile_providers.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';

class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('accueil_vu');
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(sessionProvider);
    if (session is! SignedIn) return const Scaffold();
    final kitchen = ref.watch(kitchenProvider);
    final empty = kitchen.value?.articles.isEmpty ?? true;
    return Scaffold(
      appBar: AppBar(titleSpacing: 20, title: const BrandMark(size: 32)),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 12),
                  child: Text(
                    _greeting(context, ref.watch(clockProvider)(), session.profile.nom),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.muted),
                  ),
                ),
                _Hero(empty: empty, photo: ref.watch(photoEnabledProvider)),
                if (kitchen.hasValue && kitchen.value!.config == null) ...[
                  const SizedBox(height: 12),
                  _SetupBanner(onTap: () => context.push('/installation')),
                ],
                SectionTitle(
                  context.t('Cuisines du monde', 'World cuisines'),
                  trailing: TextButton(
                    onPressed: () => context.go('/explorer'),
                    child: Text(context.t('Explorer', 'Explore')),
                  ),
                ),
                const _CuisineStrip(),
                SectionTitle(
                  context.t('Ma cuisine', 'My kitchen'),
                  trailing: TextButton(
                    onPressed: () => context.go('/ma-cuisine'),
                    child: Text(context.t('Tout voir', 'See all')),
                  ),
                ),
                switch (kitchen) {
                  AsyncValue(hasValue: true, :final value!) => _KitchenSummary(kitchen: value),
                  AsyncValue(:final error?) => Card(
                    child: ErrorView(error: error, onRetry: ref.retryKitchen),
                  ),
                  _ => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
                },
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The one thing to do here: find a dish.
class _Hero extends StatelessWidget {
  const _Hero({required this.empty, required this.photo});

  final bool empty;
  final bool photo;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(color: context.palette.hero, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.t('Qu’est-ce qu’on mange aujourd’hui ?', 'What are we eating today?'),
            style: theme.textTheme.headlineMedium?.copyWith(color: context.palette.onHero),
          ),
          const SizedBox(height: 8),
          Text(
            empty
                ? context.t(
                    'Dis-moi ce que tu as. Je te propose 3 plats validés par de vraies cuisinières.',
                    'Tell me what you have. I’ll suggest 3 dishes checked by real home cooks.',
                  )
                : context.t(
                    'Avec ce qui reste dans ton frigo, voici ce que tu pourrais manger :',
                    'With what’s left in your fridge, here’s what you could eat:',
                  ),
            style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.heroSub),
          ),
          if (!empty) const _TodayDishes(),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.push(empty ? '/ingredients?suite=cuisines' : '/cuisines'),
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.mango,
              foregroundColor: context.palette.onMango,
            ),
            icon: const Icon(Icons.restaurant_menu),
            label: Text(context.t('Trouver un plat', 'Find a dish')),
          ),
          if (photo) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => context.push('/photo'),
              style: OutlinedButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: context.palette.onHero,
                side: const BorderSide(color: Color(0x66FFFFFF), width: 1.5),
              ),
              icon: const Icon(Icons.photo_camera_outlined),
              label: Text(context.t('Photographier ce que j’ai', 'Take a photo of what I have')),
            ),
          ],
        ],
      ),
    );
  }
}

class _SetupBanner extends StatelessWidget {
  const _SetupBanner({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.mangoSoft,
    borderRadius: BorderRadius.circular(16),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          spacing: 14,
          children: [
            IconBadge(
              icon: Icons.chat_bubble_outline,
              background: context.palette.mango,
              foreground: context.palette.onMango,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    context.t('Installer ma cuisine avec l’assistant', 'Set up my kitchen with the assistant'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    context.t(
                      'Tes appareils et tes rangements, en 1 minute.',
                      'Your appliances and storage, in 1 minute.',
                    ),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.palette.mangoInk),
          ],
        ),
      ),
    ),
  );
}

class _KitchenSummary extends ConsumerWidget {
  const _KitchenSummary({required this.kitchen});

  final Kitchen kitchen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final names = ref.watch(ingredientsByIdProvider).value ?? const <String, Ingredient>{};
    final today = ref.watch(clockProvider)();
    final soon = kitchen.useSoon(today);
    final count = kitchen.articles.length;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/ma-cuisine'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count == 0
                    ? context.t(
                        'Ta cuisine est vide. Dis-moi ce que tu as.',
                        'Your kitchen is empty. Tell me what you have.',
                      )
                    : context.t('$count ingrédient${count > 1 ? 's' : ''}', '$count ingredient${count > 1 ? 's' : ''}'),
                style: count == 0 ? theme.textTheme.bodyLarge : theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 14),
              if (kitchen.articles.isNotEmpty)
                LayoutBuilder(
                  builder: (context, constraints) {
                    // Two columns normally; one when text is very large, so labels grow instead of shrinking.
                    final columns = MediaQuery.textScalerOf(context).scale(1) > 1.5 ? 1 : 2;
                    final width = (constraints.maxWidth - 8 * (columns - 1)) / columns;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final zone in Zone.values.where(kitchen.zones.contains))
                          SizedBox(
                            width: width,
                            child: _ZoneCount(zone: zone, count: kitchen.inZone(zone).length),
                          ),
                      ],
                    );
                  },
                ),
              // Wait for the names: never show a technical id such as "poulet_cuisses".
              if (soon.isNotEmpty && names.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  context.t('À utiliser vite', 'Use soon'),
                  style: theme.textTheme.labelMedium?.copyWith(color: context.palette.mangoInk),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final MapEntry(:key, :value) in soon.take(6))
                      if (value.daysLeft(today)! < 0)
                        MetaPill(
                          icon: Icons.delete_outline,
                          tone: PillTone.alert,
                          label:
                              '${names[key]?.nomIn(context.lang) ?? capitalize(key.replaceAll('_', ' '))} · ${context.t('périmé', 'expired')}',
                        )
                      else
                        MetaPill(
                          icon: Icons.schedule,
                          tone: PillTone.urgent,
                          label:
                              '${names[key]?.nomIn(context.lang) ?? capitalize(key.replaceAll('_', ' '))} · ${_when(context, value.daysLeft(today)!)}',
                        ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _when(BuildContext context, int days) => switch (days) {
    0 => context.t('aujourd’hui', 'today'),
    1 => context.t('demain', 'tomorrow'),
    _ => context.t('dans $days j', 'in $days days'),
  };
}

class _ZoneCount extends StatelessWidget {
  const _ZoneCount({required this.zone, required this.count});

  final Zone zone;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${zone.labelIn(context.lang)} : $count',
    excludeSemantics: true,
    child: Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      decoration: BoxDecoration(color: zone.tintOf(context), borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            children: [
              Icon(zone.icon, size: context.iconSize(20), color: zone.inkOf(context)),
              const Spacer(),
              Text(
                '$count',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: zone.inkOf(context), height: 1),
              ),
            ],
          ),
          Text(
            zone.labelIn(context.lang),
            style: Theme.of(context).textTheme.labelLarge?.copyWith(color: zone.inkOf(context)),
          ),
        ],
      ),
    ),
  );
}

String _greeting(BuildContext context, DateTime now, String name) {
  final who = name.isEmpty ? '' : ' $name';
  return switch (now.hour) {
    < 5 || >= 18 => context.t('Bonsoir$who', 'Good evening$who'),
    < 12 => context.t('Bonjour$who', 'Good morning$who'),
    _ => context.t('Bon après-midi$who', 'Good afternoon$who'),
  };
}

/// Flags of every cuisine, one tap to its dishes: the world in one row.
class _CuisineStrip extends ConsumerWidget {
  const _CuisineStrip();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cuisines = ref.watch(cuisinesProvider);
    final favourites = ref.watch(foodProfileProvider).cuisines;
    return switch (cuisines) {
      // Tiles take their natural height, so the names stay whole at any text size.
      AsyncValue(hasValue: true, :final value!) when value.any((c) => c.actif) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final c in [
                ...value.where((c) => c.actif && favourites.contains(c.id)),
                ...value.where((c) => c.actif && !favourites.contains(c.id)),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _CuisineTile(
                    flag: c.drapeau,
                    name: c.nomIn(context.lang),
                    favourite: favourites.contains(c.id),
                    onTap: () {
                      ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': c.id, 'depuis': 'accueil'});
                      context.push('/plats?cuisine=${c.id}');
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
      AsyncValue(hasValue: true) => Text(
        context.t('Les cuisines arrivent bientôt.', 'Cuisines are coming soon.'),
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
      ),
      AsyncValue(:final error?) => Card(
        child: ErrorView(error: error, onRetry: () => ref.invalidate(cuisinesProvider)),
      ),
      _ => const SizedBox(height: 104, child: Center(child: CircularProgressIndicator())),
    };
  }
}

class _CuisineTile extends StatelessWidget {
  const _CuisineTile({required this.flag, required this.name, required this.onTap, this.favourite = false});

  final String flag;
  final String name;
  final bool favourite;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Material(
      color: favourite ? p.mangoSoft : p.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: favourite ? p.mango : p.line),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 92 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 6,
              children: [
                Text(flag.isEmpty ? '🍽️' : flag, style: const TextStyle(fontSize: 32, height: 1)),
                Text(
                  name,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(height: 1.15),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Today's best dishes across every cuisine, straight from the kitchen.
class _TodayDishes extends ConsumerWidget {
  const _TodayDishes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = ref.watch(suggestionsProvider(null));
    Widget note(String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.heroSub)),
    );
    return switch (today) {
      AsyncValue(hasValue: true, :final value!) when value.plats.isNotEmpty => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: Column(
          spacing: 8,
          children: [
            for (final (index, dish) in value.plats.take(2).indexed)
              Material(
                color: const Color(0x1AFFFFFF),
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () {
                    ref.read(analyticsProvider).log('plat_du_jour_choisi', {
                      'recette': dish.recetteId,
                      'rang': index + 1,
                    });
                    context.push('/recette/${dish.recetteId}');
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Row(
                      spacing: 12,
                      children: [
                        SizedBox.square(
                          dimension: 52,
                          child: DishPhoto(
                            photo: dish.photo,
                            aspectRatio: 1,
                            radius: 12,
                            flag: ref.watch(cuisineFlagProvider(dish.cuisineId)),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 2,
                            children: [
                              Text(
                                dish.titre,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(color: p.onHero),
                              ),
                              Text(
                                dish.manquants.isEmpty
                                    ? '${formatMinutes(dish.temps)} · ${context.t('tu as tout', 'you have it all')}'
                                    : '${formatMinutes(dish.temps)} · ${context.t('il manque ${dish.manquants.length}', '${dish.manquants.length} missing')}',
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.heroSub),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right, color: p.heroSub),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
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
      _ => const Padding(
        padding: EdgeInsets.only(top: 16),
        child: LinearProgressIndicator(minHeight: 2, color: Color(0xCCFFFFFF), backgroundColor: Color(0x33FFFFFF)),
      ),
    };
  }
}
