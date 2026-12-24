import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/analytics/analytics.dart';
import '../features/lists/data/lists_repository.dart';
import '../features/profile/reminder_planner.dart';
import '../features/subscription/subscription_providers.dart';
import 'l10n/lang.dart';
import 'theme.dart';

/// The five places of the app, one thumb away.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _tabs = ['accueil', 'explorer', 'ribo', 'ma_cuisine', 'courses'];

  /// The tabs seen before this one, each once: « back » walks through them, then leaves the app from the home.
  final _before = <int>[];
  bool _goingBack = false;

  @override
  void didUpdateWidget(AppShell old) {
    super.didUpdateWidget(old);
    final from = old.shell.currentIndex, to = widget.shell.currentIndex;
    if (from == to) return;
    _before.remove(to);
    if (to == 0) {
      _before.clear();
    } else if (!_goingBack) {
      _before
        ..remove(from)
        ..add(from);
    }
    _goingBack = false;
  }

  void _back() {
    _goingBack = true;
    widget.shell.goBranch(_before.isEmpty ? 0 : _before.removeLast());
  }

  @override
  Widget build(BuildContext context) {
    final shell = widget.shell;
    ref.watch(reminderSyncProvider);
    // The store delivers here what happened while the app was closed: a renewal, a payment a parent approved.
    ref.listen(subscriptionStateProvider, (_, _) {});
    final toBuy = ref.watch(shoppingProvider).value?.values.where((i) => !i.done).length ?? 0;
    final p = context.palette;
    return PopScope(
      canPop: shell.currentIndex == 0,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          backgroundColor: p.card,
          onDestinationSelected: (index) {
            ref.read(analyticsProvider).log('onglet_ouvert', {'onglet': _tabs[index]});
            // A message about the previous tab must not cover the next one's buttons.
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
            // Tapping the open tab again brings it back to its start.
            shell.goBranch(index, initialLocation: index == shell.currentIndex);
          },
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: Icon(Icons.home, color: p.leaf),
              label: context.t('Accueil', 'Home'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.public_outlined),
              selectedIcon: Icon(Icons.public, color: p.leaf),
              label: context.t('Explorer', 'Explore'),
            ),
            // In the middle, always coloured: from an ingredient or a craving to a dish.
            NavigationDestination(
              icon: const _CookIcon(),
              label: context.t('Cuisiner', 'Cook'),
              tooltip: context.t('Trouver quoi cuisiner', 'Find what to cook'),
            ),
            NavigationDestination(
              icon: const Icon(Icons.kitchen_outlined),
              selectedIcon: Icon(Icons.kitchen, color: p.leaf),
              label: context.t('Ma cuisine', 'Kitchen'),
            ),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: toBuy > 0,
                label: Text('$toBuy'),
                child: const Icon(Icons.shopping_basket_outlined),
              ),
              selectedIcon: Badge(
                isLabelVisible: toBuy > 0,
                label: Text('$toBuy'),
                child: Icon(Icons.shopping_basket, color: p.leaf),
              ),
              label: context.t('Courses', 'Shopping'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CookIcon extends StatelessWidget {
  const _CookIcon();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(color: p.mango, shape: BoxShape.circle),
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Icon(Icons.soup_kitchen_outlined, size: 20, color: p.onMango),
      ),
    );
  }
}
