import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/async_view.dart';
import '../data/admin_repository.dart';
import '../domain/admin_dashboard.dart';
import 'admin_frame.dart';

/// The founder's overview: what waits for a decision, the content, the AI bill, and the last actions.
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminFrame(
    page: AdminPage.dashboard,
    actions: [
      IconButton(
        tooltip: context.t('Actualiser', 'Refresh'),
        icon: const Icon(Icons.refresh),
        onPressed: () => ref.invalidate(adminDashboardProvider),
      ),
    ],
    child: AsyncView(
      value: ref.watch(adminDashboardProvider),
      onRetry: () => ref.invalidate(adminDashboardProvider),
      builder: (board) =>
          RefreshIndicator(onRefresh: () => ref.refresh(adminDashboardProvider.future), child: _Board(board)),
    ),
  );
}

class _Board extends StatelessWidget {
  const _Board(this.board);

  final AdminDashboard board;

  @override
  Widget build(BuildContext context) {
    final tiles = [
      _Tile(
        label: context.t('Candidatures en attente', 'Pending applications'),
        value: board.candidatures,
        icon: Icons.how_to_reg_outlined,
        alert: board.candidatures > 0,
        onTap: () => context.go(AdminPage.applications.path),
      ),
      _Tile(
        label: context.t('Contributions à approuver', 'Contributions to approve'),
        value: board.aApprouver,
        icon: Icons.fact_check_outlined,
        alert: board.aApprouver > 0,
        onTap: () => context.go(AdminPage.approvals.path),
      ),
      _Tile(
        label: context.t('Signalements ouverts', 'Open reports'),
        value: board.signalements,
        icon: Icons.flag_outlined,
        alert: board.signalements > 0,
        onTap: () => context.push(AdminPage.reports.path),
      ),
      _Tile(
        label: context.t('Recettes publiées', 'Published recipes'),
        value: board.validees,
        icon: Icons.menu_book_outlined,
        onTap: () => context.push(AdminPage.recipes.path),
      ),
      _Tile(
        label: context.t('Brouillons', 'Drafts'),
        value: board.brouillons,
        icon: Icons.edit_note_outlined,
        onTap: () => context.push(AdminPage.recipes.path),
      ),
      _Tile(label: context.t('Comptes', 'Accounts'), value: board.comptes, icon: Icons.people_outline),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 28,
              children: [
                LayoutBuilder(
                  builder: (context, c) {
                    final columns = c.maxWidth >= 900 ? 5 : (c.maxWidth >= 560 ? 3 : 2);
                    final width = (c.maxWidth - (columns - 1) * 12) / columns;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [for (final t in tiles) SizedBox(width: width, child: t)],
                    );
                  },
                ),
                _AiCard(board.ia),
                _CuisinesCard(board.cuisines),
                _JournalCard(board.journal),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.label, required this.value, required this.icon, this.alert = false, this.onTap});

  final String label;
  final int value;
  final IconData icon;
  final bool alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    return Semantics(
      button: onTap != null,
      label: '$label : $value',
      excludeSemantics: true,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 20, color: alert ? palette.mangoInk : palette.muted),
                    const Spacer(),
                    if (onTap != null) Icon(Icons.chevron_right, size: 20, color: palette.muted),
                  ],
                ),
                Text(
                  '$value',
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: alert ? palette.mangoInk : palette.ink,
                  ),
                ),
                Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: palette.muted), maxLines: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.action});

  final String title;
  final Widget child;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
              ?action,
            ],
          ),
          child,
        ],
      ),
    ),
  );
}

class _AiCard extends StatelessWidget {
  const _AiCard(this.ia);

  final AiState ia;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final theme = Theme.of(context);
    final nearLimit = ia.used >= 0.8;
    return _Section(
      title: context.t('Intelligence artificielle', 'Artificial intelligence'),
      action: TextButton(onPressed: () => context.go(AdminPage.ai.path), child: Text(context.t('Régler', 'Settings'))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(
                ia.agentActif ? Icons.check_circle : Icons.pause_circle,
                size: 20,
                color: ia.agentActif ? palette.leaf : palette.chili,
              ),
              Text(
                ia.agentActif
                    ? context.t('En marche', 'Running')
                    : context.t('Coupée pour tout le monde', 'Turned off for everyone'),
                style: theme.textTheme.titleMedium,
              ),
            ],
          ),
          Text(
            context.t(
              '${ia.aujourdhui} appels aujourd’hui sur ${ia.plafondIaParJour} permis · hier : ${ia.hier}',
              '${ia.aujourdhui} calls today out of ${ia.plafondIaParJour} allowed · yesterday: ${ia.hier}',
            ),
            style: theme.textTheme.bodyMedium,
          ),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ia.used,
              minHeight: 8,
              color: nearLimit ? palette.chili : palette.leaf,
              backgroundColor: palette.sunken,
              semanticsLabel: context.t('Part du plafond utilisée', 'Share of the ceiling used'),
            ),
          ),
          if (nearLimit)
            Text(
              context.t(
                'Plafond presque atteint : l’IA se met en pause pour tous quand il est atteint.',
                'Ceiling almost reached: the AI pauses for everyone once it is reached.',
              ),
              style: theme.textTheme.bodySmall?.copyWith(color: palette.chili),
            ),
        ],
      ),
    );
  }
}

class _CuisinesCard extends StatelessWidget {
  const _CuisinesCard(this.cuisines);

  final List<CuisineFigures> cuisines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final palette = context.palette;
    if (cuisines.isEmpty) {
      return _Section(
        title: context.t('Cuisines', 'Cuisines'),
        child: Text(context.t('Aucune cuisine pour l’instant.', 'No cuisine yet.'), style: theme.textTheme.bodyMedium),
      );
    }
    return _Section(
      title: context.t('Cuisines', 'Cuisines'),
      action: TextButton(
        onPressed: () => context.go(AdminPage.cuisines.path),
        child: Text(context.t('Gérer', 'Manage')),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          if (c.maxWidth < 640) {
            return Column(
              children: [
                for (final cuisine in cuisines)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${cuisine.drapeau} ${cuisine.nom}'),
                    subtitle: Text(
                      context.t(
                        '${cuisine.validees} publiées · ${cuisine.brouillons} brouillons · ${cuisine.signalements} signalements · ${cuisine.ressources} cuisinière(s)',
                        '${cuisine.validees} published · ${cuisine.brouillons} drafts · ${cuisine.signalements} reports · ${cuisine.ressources} cook(s)',
                      ),
                    ),
                    trailing: _Status(cuisine.actif),
                  ),
              ],
            );
          }
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: ConstrainedBox(
              constraints: BoxConstraints(minWidth: c.maxWidth),
              child: DataTable(
                headingTextStyle: theme.textTheme.labelLarge?.copyWith(color: palette.muted),
                horizontalMargin: 0,
                columns: [
                  DataColumn(label: Text(context.t('Cuisine', 'Cuisine'))),
                  DataColumn(label: Text(context.t('État', 'Status'))),
                  DataColumn(label: Text(context.t('Publiées', 'Published')), numeric: true),
                  DataColumn(label: Text(context.t('Brouillons', 'Drafts')), numeric: true),
                  DataColumn(label: Text(context.t('Signalements', 'Reports')), numeric: true),
                  DataColumn(label: Text(context.t('Cuisinières', 'Cooks')), numeric: true),
                ],
                rows: [
                  for (final cuisine in cuisines)
                    DataRow(
                      cells: [
                        DataCell(Text('${cuisine.drapeau} ${cuisine.nom}')),
                        DataCell(_Status(cuisine.actif)),
                        DataCell(Text('${cuisine.validees}')),
                        DataCell(Text('${cuisine.brouillons}')),
                        DataCell(
                          Text(
                            '${cuisine.signalements}',
                            style: cuisine.signalements > 0
                                ? TextStyle(color: palette.mangoInk, fontWeight: FontWeight.w700)
                                : null,
                          ),
                        ),
                        DataCell(
                          Text(
                            '${cuisine.ressources}',
                            style: cuisine.actif && cuisine.ressources == 0
                                ? TextStyle(color: palette.chili, fontWeight: FontWeight.w700)
                                : null,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status(this.active);

  final bool active;

  @override
  Widget build(BuildContext context) => Text(
    active ? context.t('Visible', 'Visible') : context.t('Masquée', 'Hidden'),
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: active ? context.palette.leafDeep : context.palette.muted, fontWeight: FontWeight.w600),
  );
}

class _JournalCard extends StatelessWidget {
  const _JournalCard(this.lines);

  final List<JournalLine> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Section(
      title: context.t('Dernières actions', 'Latest actions'),
      child: lines.isEmpty
          ? Text(
              context.t('Aucune action de l’admin pour l’instant.', 'No admin action yet.'),
              style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
            )
          : Column(
              children: [
                for (final line in lines)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(journalText(context, line)),
                    subtitle: Text([line.auteurNom, if (line.creeLe != null) _when(context, line.creeLe!)].join(' · ')),
                  ),
              ],
            ),
    );
  }

  static String _when(BuildContext context, DateTime at) {
    final l = MaterialLocalizations.of(context);
    return '${l.formatShortMonthDay(at)}, ${l.formatTimeOfDay(TimeOfDay.fromDateTime(at), alwaysUse24HourFormat: true)}';
  }
}

/// A journal line in words. Unknown actions still show, by their code.
String journalText(BuildContext context, JournalLine line) {
  final d = line.details;
  final name = '${d['nom'] ?? line.cible}';
  switch (line.action) {
    case 'accepter_candidature':
      return context.t(
        'Candidature de $name acceptée (${d['cuisineId']})',
        '$name’s application accepted (${d['cuisineId']})',
      );
    case 'refuser_candidature':
      return context.t('Candidature de $name refusée', '$name’s application turned down');
    case 'masquer_cuisine':
      if (d['raison'] == 'derniere_cuisiniere_partie') {
        return context.t(
          'Cuisine $name masquée : sa dernière cuisinière a supprimé son compte',
          'Cuisine $name hidden: its last cook deleted their account',
        );
      }
      return context.t('Cuisine $name masquée', 'Cuisine $name hidden');
    case 'afficher_cuisine':
      return context.t('Cuisine $name affichée', 'Cuisine $name shown');
    case 'ajouter_appareil':
      return context.t('Appareil $name ajouté au catalogue', 'Appliance $name added to the catalogue');
    case 'ajouter_ressource':
      return context.t('$name cuisine maintenant pour ${d['cuisine']}', '$name now cooks for ${d['cuisine']}');
    case 'retirer_ressource':
      return context.t('$name ne cuisine plus pour ${d['cuisine']}', '$name no longer cooks for ${d['cuisine']}');
    case 'regler_agent':
      final after = d['apres'] is Map ? d['apres']! as Map : const {};
      return [
        if (after['agentActif'] == false) context.t('IA coupée', 'AI turned off'),
        if (after['agentActif'] == true) context.t('IA rallumée', 'AI turned on'),
        if (after['plafondIaParJour'] != null)
          context.t(
            'Plafond IA : ${after['plafondIaParJour']} par jour',
            'AI ceiling: ${after['plafondIaParJour']} a day',
          ),
      ].join(' · ');
    default:
      return line.action;
  }
}
