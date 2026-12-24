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
import '../../../core/widgets/coach_tip.dart';
import '../../onboarding/data/tips_store.dart';
import '../../onboarding/ui/widgets/cook_scene.dart';
import '../../../core/widgets/ui.dart';
import '../../admin/data/contribution_repository.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../../suggestions/ui/today_dishes.dart';
import '../../profile/profile_providers.dart';
import '../../cook_mode/ui/cooking_card.dart';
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
          IconButton(
            tooltip: context.t('Historique de préparation', 'Cooking history'),
            onPressed: () => context.push('/historique'),
            icon: const Icon(Icons.history),
          ),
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
                if (session.profile.roles.admin) const _ApprovalBanner(),
                const CookingCard(),
                const CoachTip(Tip.home, padding: EdgeInsets.only(bottom: 12)),
                _Hero(
                  empty: empty,
                  photo: ref.watch(photoEnabledProvider),
                  title: _question(context, session.profile.nom),
                ),
                SectionTitle(
                  empty
                      ? context.t('Des idées pour ce soir', 'Ideas for tonight')
                      : context.t('Avec ce que tu as chez toi', 'With what you have at home'),
                  trailing: SectionLink(
                    label: context.t('Voir plus', 'See more'),
                    onPressed: () => context.push('/plats'),
                  ),
                ),
                const TodayDishes(),
                if (kitchen.hasValue && kitchen.value!.config == null) ...[
                  const SizedBox(height: 20),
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

/// Admin only: cooks are waiting for an answer. Nothing pending, or not known yet: nothing shown.
class _ApprovalBanner extends ConsumerWidget {
  const _ApprovalBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(pendingContributionsProvider).value?.length ?? 0;
    if (count == 0) return const SizedBox.shrink();
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: p.mangoSoft,
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => context.push('/admin?onglet=approuver'),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(
                    context.t(
                      '$count contribution${count > 1 ? 's' : ''} à approuver',
                      '$count contribution${count > 1 ? 's' : ''} to approve',
                    ),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: p.mangoInk),
                  ),
                ),
                Icon(Icons.chevron_right, color: p.mangoInk),
              ],
            ),
          ),
        ),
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
                    context.t('Pour des plats faisables', 'For dishes you can make'),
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
