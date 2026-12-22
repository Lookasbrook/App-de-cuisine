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
import '../../../core/widgets/living_photo.dart';
import '../../onboarding/ui/widgets/cook_scene.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../suggestions/data/suggestion_repository.dart';
import '../../suggestions/domain/suggestion.dart';
import '../../recipe/domain/recipe.dart';
import '../../profile/profile_providers.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../cuisine_choice/ui/cuisine_photo_card.dart';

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
      appBar: AppBar(
        titleSpacing: 20,
        title: const BrandMark(size: 32),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: IconButton(
              tooltip: context.t('Mon profil', 'My profile'),
              onPressed: () => context.push('/profil'),
              icon: CircleAvatar(
                radius: 17,
                backgroundColor: context.palette.mangoSoft,
                child: session.profile.nom.isEmpty
                    ? Icon(Icons.person_outline, size: 20, color: context.palette.mangoInk)
                    : Text(
                        session.profile.nom.characters.first.toUpperCase(),
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(color: context.palette.mangoInk),
                      ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                _Hero(
                  empty: empty,
                  photo: ref.watch(photoEnabledProvider),
                  title: _question(context, session.profile.nom),
                ),
                if (!empty) ...[
                  SectionTitle(context.t('Avec ce que tu as chez toi', 'With what you have at home')),
                  const _TodayDishes(),
                ],
                if (kitchen.hasValue && kitchen.value!.config == null) ...[
                  const SizedBox(height: 12),
                  _SetupBanner(onTap: () => context.push('/installation')),
                ],
                SectionTitle(
                  context.t('Cuisines du monde', 'World cuisines'),
                  trailing: SectionLink(
                    label: context.t('Tout voir', 'See all'),
                    onPressed: () => context.go('/explorer'),
                  ),
                ),
                const _CuisineStrip(),
                // Nothing to sum up while it is empty: the button above already says what to do.
                if (!(kitchen.value?.articles.isEmpty ?? false))
                  SectionTitle(
                    context.t('Ma cuisine', 'My kitchen'),
                    trailing: SectionLink(
                      label: context.t('Ouvrir', 'Open'),
                      onPressed: () => context.go('/ma-cuisine'),
                    ),
                  ),
                switch (kitchen) {
                  AsyncValue(hasValue: true, :final value!) =>
                    value.articles.isEmpty ? const SizedBox.shrink() : _KitchenSummary(kitchen: value),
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

/// The one thing to do here: find a dish. The cook of the first screens is at work above the button.
class _Hero extends StatelessWidget {
  const _Hero({required this.empty, required this.photo, required this.title});

  final bool empty;
  final bool photo;
  final String title;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      // The worktop runs from one side of the card to the other.
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.displaySmall?.copyWith(color: p.onHero)),
          if (empty) ...[
            const SizedBox(height: 8),
            Text(
              context.t('Montre ce que tu as, on te propose 3 plats.', 'Show what you have, get 3 dishes to make.'),
              style: theme.textTheme.bodyLarge?.copyWith(color: p.heroSub),
            ),
          ],
          const SizedBox(height: 216, child: CookScene(act: CookAct.toss, loops: 3)),
          const SizedBox(height: 20),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => context.push(empty ? '/ingredients?suite=cuisines' : '/cuisines'),
                  style: FilledButton.styleFrom(backgroundColor: p.onHero, foregroundColor: p.hero),
                  child: Text(context.t('Trouver un plat', 'Find a dish')),
                ),
              ),
              if (photo)
                IconButton(
                  onPressed: () => context.push('/photo'),
                  tooltip: context.t('Photographier ce que j’ai', 'Take a photo of what I have'),
                  style: IconButton.styleFrom(
                    minimumSize: const Size(54, 54),
                    backgroundColor: p.onHero.withValues(alpha: 0.12),
                    foregroundColor: p.onHero,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: const Icon(Icons.photo_camera_outlined),
                ),
            ],
          ),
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
    color: context.palette.card,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 16, 12),
        child: Row(
          spacing: 14,
          children: [
            // The room they are about to furnish.
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/kitchen/f0.webp',
                width: 84,
                height: 64,
                cacheWidth: 340,
                fit: BoxFit.cover,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    context.t('Installer ma cuisine', 'Set up my kitchen'),
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    context.t('Appareils et rangements', 'Appliances and storage'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right, color: context.palette.muted),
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
                context.t('$count ingrédient${count > 1 ? 's' : ''}', '$count ingredient${count > 1 ? 's' : ''}'),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                [
                  for (final zone in Zone.values.where(kitchen.zones.contains))
                    if (kitchen.inZone(zone).length case final n when n > 0) '${zone.labelIn(context.lang)} $n',
                ].join('  ·  '),
                style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
              ),
              // Wait for the names: never show a technical id such as "poulet_cuisses".
              if (soon.isNotEmpty && names.isNotEmpty) ...[
                const Divider(height: 28),
                for (final MapEntry(:key, :value) in soon.take(4))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: Text(
                            names[key]?.nomIn(context.lang) ?? capitalize(key.replaceAll('_', ' ')),
                            style: theme.textTheme.bodyLarge,
                          ),
                        ),
                        Text(
                          value.daysLeft(today)! < 0
                              ? context.t('périmé', 'expired')
                              : context.t(
                                  'à utiliser ${_when(context, value.daysLeft(today)!)}',
                                  'use ${_when(context, value.daysLeft(today)!)}',
                                ),
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: value.daysLeft(today)! < 0 ? context.palette.chili : context.palette.mangoInk,
                          ),
                        ),
                      ],
                    ),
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

String _question(BuildContext context, String name) => name.isEmpty
    ? context.t('On mange quoi\u00A0?', 'What’s cooking?')
    : context.t('On mange quoi, ${capitalize(name)}\u00A0?', 'What’s cooking, ${capitalize(name)}?');

/// Every cuisine by its most famous dish, one tap to its table: the world in one row.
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
                  child: SizedBox(
                    width: 150 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5),
                    height: 172 * MediaQuery.textScalerOf(context).scale(1).clamp(1, 1.5),
                    child: CuisinePhotoCard(
                      cuisine: c,
                      favourite: favourites.contains(c.id),
                      onTap: () {
                        ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': c.id, 'depuis': 'accueil'});
                        context.push('/cuisine/${c.id}');
                      },
                    ),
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

/// Today's best dishes across every cuisine, straight from the kitchen.
class _TodayDishes extends ConsumerWidget {
  const _TodayDishes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final today = ref.watch(suggestionsProvider(null));
    Widget note(String text) => Padding(
      padding: EdgeInsets.zero,
      child: Text(text, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.muted)),
    );
    return switch (today) {
      AsyncValue(hasValue: true, :final value!) when value.plats.isNotEmpty => Padding(
        padding: EdgeInsets.zero,
        child: Row(
          spacing: 10,
          children: [
            for (final (index, dish) in value.plats.take(2).indexed)
              Expanded(
                child: _TodayDish(dish: dish, rank: index + 1),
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
              Positioned(
                left: 12,
                right: 12,
                bottom: 11,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      dish.titre,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                    ),
                    Text(
                      '${formatMinutes(dish.temps)} · ${missing == 0 ? context.t('tu as tout', 'you have it all') : context.t('$missing à acheter', '$missing to buy')}',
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
