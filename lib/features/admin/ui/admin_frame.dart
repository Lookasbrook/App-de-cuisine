import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';

/// The pages of the admin space, in the order of the menu.
enum AdminPage {
  dashboard('/admin', Icons.space_dashboard_outlined),
  applications('/admin/candidatures', Icons.how_to_reg_outlined),
  approvals('/admin/approbations', Icons.fact_check_outlined),
  cuisines('/admin/cuisines', Icons.public_outlined),
  appliances('/admin/appareils', Icons.blender_outlined),
  ai('/admin/ia', Icons.bolt_outlined),
  usage('/admin/temps', Icons.timer_outlined),
  recipes('/ressource', Icons.menu_book_outlined),
  reports('/ressource/signalements', Icons.flag_outlined);

  const AdminPage(this.path, this.icon);

  final String path;
  final IconData icon;

  String label(BuildContext context) => switch (this) {
    dashboard => context.t('Tableau de bord', 'Dashboard'),
    applications => context.t('Candidatures', 'Applications'),
    approvals => context.t('À approuver', 'To approve'),
    cuisines => context.t('Cuisines et cuisinières', 'Cuisines and cooks'),
    appliances => context.t('Appareils', 'Appliances'),
    ai => context.t('Intelligence artificielle', 'Artificial intelligence'),
    usage => context.t('Temps par section', 'Time per section'),
    recipes => context.t('Recettes', 'Recipes'),
    reports => context.t('Signalements', 'Reports'),
  };

  /// Recipes and reports open the cooks' desk, where the admin sees every cuisine.
  bool get leavesAdmin => !path.startsWith('/admin');
}

/// Wide web window: a menu on the left. Phone: the same menu in a drawer.
class AdminFrame extends ConsumerStatefulWidget {
  const AdminFrame({super.key, required this.page, required this.child, this.actions = const []});

  static const wideFrom = 900.0;

  final AdminPage page;
  final Widget child;
  final List<Widget> actions;

  @override
  ConsumerState<AdminFrame> createState() => _AdminFrameState();
}

class _AdminFrameState extends ConsumerState<AdminFrame> {
  @override
  void initState() {
    super.initState();
    // A child route also builds the dashboard below it: only the page on top counts.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        ref.read(analyticsProvider).log('admin_page_ouverte', {'page': widget.page.name});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page;
    final frame = LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= AdminFrame.wideFrom;
        final menu = _Menu(current: page, inDrawer: !wide);
        return Scaffold(
          appBar: AppBar(
            title: Text(page.label(context)),
            automaticallyImplyLeading: !wide,
            // No menu button on a wide screen: the title lines up with the menu below it.
            titleSpacing: wide ? 24 : null,
            actions: [...widget.actions, const SizedBox(width: 8)],
          ),
          drawer: wide ? null : Drawer(child: SafeArea(child: menu)),
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 248, child: menu),
                    VerticalDivider(width: 1, color: context.palette.line),
                    Expanded(child: widget.child),
                  ],
                )
              : widget.child,
        );
      },
    );
    // The menu replaces the pages with `go`: from the dashboard, « back » returns to the profile, never out of the app.
    if (page != AdminPage.dashboard) return frame;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.canPop() ? context.pop() : context.go('/profil');
      },
      child: frame,
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({required this.current, required this.inDrawer});

  final AdminPage current;
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
          child: Text(
            context.t('Espace admin', 'Admin space'),
            style: theme.textTheme.labelLarge?.copyWith(color: context.palette.muted),
          ),
        ),
        for (final p in AdminPage.values) ...[
          if (p == AdminPage.recipes)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 20, 12, 8),
              child: Text(
                context.t('Contenu des cuisinières', 'Cooks’ content'),
                style: theme.textTheme.labelLarge?.copyWith(color: context.palette.muted),
              ),
            ),
          ListTile(
            leading: Icon(p.icon),
            title: Text(p.label(context)),
            selected: p == current,
            selectedTileColor: context.palette.leafSoft,
            selectedColor: context.palette.leafDeep,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onTap: () {
              if (inDrawer) Navigator.of(context).pop();
              if (p == current) return;
              // The cooks' desk opens on top, so « back » returns to the admin space.
              p.leavesAdmin ? context.push(p.path) : context.go(p.path);
            },
          ),
        ],
        const SizedBox(height: 20),
        ListTile(
          leading: const Icon(Icons.arrow_back),
          title: Text(context.t('Retour à l’app', 'Back to the app')),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          onTap: () => context.go('/profil'),
        ),
      ],
    );
  }
}
