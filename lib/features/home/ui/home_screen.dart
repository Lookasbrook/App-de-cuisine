import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/firebase/crash_reporter.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';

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
    final roles = session.profile.roles;
    final kitchen = ref.watch(kitchenProvider);
    final empty = kitchen.value?.articles.isEmpty ?? true;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Text('app-cuisine', style: theme.textTheme.titleLarge?.copyWith(color: context.palette.leaf)),
        actions: [
          IconButton(
            tooltip: 'Me déconnecter',
            onPressed: () => _confirmSignOut(context, ref),
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: 8),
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
                _Hero(empty: empty, photo: ref.watch(photoEnabledProvider)),
                if (kitchen.hasValue && kitchen.value!.config == null) ...[
                  const SizedBox(height: 12),
                  _SetupBanner(onTap: () => context.push('/installation')),
                ],
                SectionTitle(
                  'Ma cuisine',
                  trailing: TextButton(onPressed: () => context.push('/ma-cuisine'), child: const Text('Tout voir')),
                ),
                switch (kitchen) {
                  AsyncValue(hasValue: true, :final value!) => _KitchenSummary(kitchen: value),
                  AsyncValue(:final error?) => Card(
                    child: ErrorView(error: error, onRetry: ref.retryKitchen),
                  ),
                  _ => const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
                },
                const SectionTitle('Partager'),
                _LinkGroup(
                  children: [
                    _LinkRow(
                      icon: Icons.public,
                      title: 'Ajoute les recettes de ton pays',
                      subtitle: 'Propose-toi comme cuisinière ou cuisinier',
                      onTap: () => context.push('/contribuer'),
                    ),
                    if (roles.canOpenRessource)
                      _LinkRow(
                        icon: Icons.menu_book_outlined,
                        title: 'Mes recettes à valider',
                        subtitle: 'Écrire, corriger, publier',
                        onTap: () => context.push('/ressource'),
                      ),
                    if (roles.admin)
                      _LinkRow(
                        icon: Icons.admin_panel_settings_outlined,
                        title: 'Tableau de bord',
                        subtitle: 'Candidatures en attente',
                        onTap: () => context.push('/admin'),
                      ),
                  ],
                ),
                if (ref.watch(appConfigProvider).env != AppEnv.prod)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: TextButton(
                      onPressed: ref.read(crashReporterProvider).testCrash,
                      style: TextButton.styleFrom(foregroundColor: context.palette.muted),
                      child: const Text('Plantage de test (dev)'),
                    ),
                  ),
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
            'Qu’est-ce qu’on cuisine ?',
            style: theme.textTheme.headlineMedium?.copyWith(color: context.palette.onHero),
          ),
          const SizedBox(height: 8),
          Text(
            empty
                ? 'Dis-moi ce que tu as. Je te propose 3 plats validés par de vraies cuisinières.'
                : 'Trois plats faisables avec ce que tu as, validés par de vraies cuisinières.',
            style: theme.textTheme.bodyLarge?.copyWith(color: context.palette.heroSub),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: () => context.push(empty ? '/ingredients?suite=cuisines' : '/cuisines'),
            style: FilledButton.styleFrom(
              backgroundColor: context.palette.mango,
              foregroundColor: context.palette.onMango,
            ),
            icon: const Icon(Icons.restaurant_menu),
            label: const Text('Trouver un plat'),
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
              label: const Text('Photographier ce que j’ai'),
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
                  Text('Installer ma cuisine avec l’assistant', style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    'Tes appareils et tes rangements, en 1 minute.',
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
        onTap: () => context.push('/ma-cuisine'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                count == 0 ? 'Ta cuisine est vide. Dis-moi ce que tu as.' : '$count ingrédient${count > 1 ? 's' : ''}',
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
                Text('À utiliser vite', style: theme.textTheme.labelMedium?.copyWith(color: context.palette.mangoInk)),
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
                          label: '${names[key]?.nom ?? capitalize(key.replaceAll('_', ' '))} · périmé',
                        )
                      else
                        MetaPill(
                          icon: Icons.schedule,
                          tone: PillTone.urgent,
                          label:
                              '${names[key]?.nom ?? capitalize(key.replaceAll('_', ' '))} · ${_when(value.daysLeft(today)!)}',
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

  String _when(int days) => switch (days) {
    0 => 'aujourd’hui',
    1 => 'demain',
    _ => 'dans $days j',
  };
}

class _ZoneCount extends StatelessWidget {
  const _ZoneCount({required this.zone, required this.count});

  final Zone zone;
  final int count;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '${zone.label} : $count',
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
          Text(zone.label, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: zone.inkOf(context))),
        ],
      ),
    ),
  );
}

/// Secondary links, grouped in one block instead of one card each.
class _LinkGroup extends StatelessWidget {
  const _LinkGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (index, child) in children.indexed) ...[if (index > 0) const Divider(indent: 72), child],
      ],
    ),
  );
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
    leading: IconBadge(icon: icon, background: context.palette.leafSoft, foreground: context.palette.leaf, size: 40),
    title: Text(title),
    subtitle: Text(subtitle),
    trailing: Icon(Icons.chevron_right, color: context.palette.muted),
    onTap: onTap,
  );
}

/// Signing out by accident costs a password: ask first.
Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
  final yes = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Te déconnecter ?'),
      content: const Text('Ta cuisine reste enregistrée. Tu pourras te reconnecter quand tu veux.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
        TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Me déconnecter')),
      ],
    ),
  );
  if (yes == true) await ref.read(authRepositoryProvider).signOut();
}
