import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../data/admin_repository.dart';
import '../domain/admin_dashboard.dart';
import 'admin_frame.dart';

/// Show or hide a cuisine; give or take the cook role. Every change goes through a function and into the journal.
class CuisinesAdminScreen extends ConsumerWidget {
  const CuisinesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminFrame(
    page: AdminPage.cuisines,
    child: AsyncView(
      value: ref.watch(adminDashboardProvider),
      onRetry: () => ref.invalidate(adminDashboardProvider),
      builder: (board) => board.cuisines.isEmpty
          ? MessageView(
              icon: Icons.public_outlined,
              message: context.t(
                'Aucune cuisine. Une cuisine naît quand tu acceptes une candidature.',
                'No cuisine. A cuisine is born when you accept an application.',
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 40),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 860),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 16,
                      children: [for (final c in board.cuisines) _CuisineCard(c, key: ValueKey(c.id))],
                    ),
                  ),
                ),
              ],
            ),
    ),
  );
}

class _CuisineCard extends ConsumerStatefulWidget {
  const _CuisineCard(this.cuisine, {super.key});

  final CuisineFigures cuisine;

  @override
  ConsumerState<_CuisineCard> createState() => _CuisineCardState();
}

class _CuisineCardState extends ConsumerState<_CuisineCard> {
  bool _busy = false;

  Future<void> _run(String event, Future<void> Function(AdminRepository r) action, String done) async {
    // Read before the call: the card may be gone when it answers.
    final repository = ref.read(adminRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final cuisineId = widget.cuisine.id;
    setState(() => _busy = true);
    try {
      await action(repository);
      analytics.log(event, {'cuisine': cuisineId});
      container.invalidate(adminDashboardProvider);
      if (mounted) showMessage(context, done);
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String yes) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(yes)),
          ],
        ),
      ) ==
      true;

  Future<void> _setVisible(bool visible) async {
    final c = widget.cuisine;
    if (!visible &&
        !await _confirm(
          context.t('Masquer ${c.nom} ?', 'Hide ${c.nom}?'),
          context.t(
            'Elle disparaît des choix de cuisine et des propositions de plats. Les recettes et les cuisinières restent, tu pourras la réafficher.',
            'It disappears from the cuisine choices and the dish suggestions. Recipes and cooks stay; you can show it again.',
          ),
          context.t('Masquer', 'Hide'),
        )) {
      return;
    }
    if (!mounted) return;
    await _run(
      visible ? 'admin_cuisine_affichee' : 'admin_cuisine_masquee',
      (r) => r.setCuisineVisible(c.id, visible: visible),
      visible
          ? context.t('${c.nom} est visible.', '${c.nom} is visible.')
          : context.t('${c.nom} est masquée.', '${c.nom} is hidden.'),
    );
  }

  Future<void> _remove(({String uid, String nom}) cook) async {
    final c = widget.cuisine;
    if (!await _confirm(
      context.t('Retirer ${cook.nom} de ${c.nom} ?', 'Remove ${cook.nom} from ${c.nom}?'),
      context.t(
        'Cette personne ne pourra plus écrire ni valider les recettes de cette cuisine, dès maintenant. Les recettes qu’elle a signées restent.',
        'This person can no longer write or validate this cuisine’s recipes, from now on. Recipes they signed stay.',
      ),
      context.t('Retirer', 'Remove'),
    )) {
      return;
    }
    if (!mounted) return;
    await _run(
      'admin_ressource_retiree',
      (r) => r.removeCook(c.id, cook.uid),
      context.t('${cook.nom} est retirée.', '${cook.nom} was removed.'),
    );
  }

  Future<void> _add() async {
    final email = await showDialog<String>(
      context: context,
      builder: (_) => _AddCookDialog(cuisine: widget.cuisine),
    );
    if (email == null || !mounted) return;
    await _run(
      'admin_ressource_ajoutee',
      (r) => r.addCook(widget.cuisine.id, email),
      context.t(
        'Rôle donné : la personne voit la cuisine dans « Mes recettes ».',
        'Role given: they see the cuisine in « My recipes ».',
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.cuisine;
    final theme = Theme.of(context);
    final palette = context.palette;
    final lastCook = c.actif && c.personnes.length <= 1;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${c.drapeau} ${c.nom}', style: theme.textTheme.titleLarge),
              subtitle: Text(
                c.actif
                    ? context.t('Visible dans l’app', 'Visible in the app')
                    : c.personnes.isEmpty
                    ? context.t('Masquée · ajoute une cuisinière pour l’afficher', 'Hidden · add a cook to show it')
                    : context.t('Masquée', 'Hidden'),
              ),
              value: c.actif,
              onChanged: _busy || (!c.actif && c.personnes.isEmpty) ? null : _setVisible,
            ),
            Text(
              context.t(
                '${c.validees} recettes publiées · ${c.brouillons} brouillons · ${c.signalements} signalements ouverts',
                '${c.validees} published recipes · ${c.brouillons} drafts · ${c.signalements} open reports',
              ),
              style: theme.textTheme.bodyMedium?.copyWith(color: palette.muted),
            ),
            const SizedBox(height: 12),
            Text(context.t('Cuisinières', 'Cooks'), style: theme.textTheme.titleSmall),
            if (c.personnes.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  context.t('Personne pour l’instant.', 'Nobody yet.'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: palette.muted),
                ),
              ),
            for (final cook in c.personnes)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: palette.leafSoft,
                  foregroundColor: palette.leafDeep,
                  child: Text(cook.nom.trim().isEmpty ? '?' : cook.nom.trim()[0].toUpperCase()),
                ),
                title: Text(cook.nom),
                subtitle: lastCook
                    ? Text(
                        context.t(
                          'Seule cuisinière : masque d’abord la cuisine pour la retirer.',
                          'Only cook: hide the cuisine first to remove them.',
                        ),
                      )
                    : null,
                trailing: TextButton(
                  onPressed: _busy || lastCook ? null : () => _remove(cook),
                  child: Text(context.t('Retirer', 'Remove')),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _add,
                icon: const Icon(Icons.person_add_alt),
                label: Text(context.t('Ajouter une cuisinière', 'Add a cook')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The person must already have an account and have opened the app once.
class _AddCookDialog extends StatefulWidget {
  const _AddCookDialog({required this.cuisine});

  final CuisineFigures cuisine;

  @override
  State<_AddCookDialog> createState() => _AddCookDialogState();
}

class _AddCookDialogState extends State<_AddCookDialog> {
  final _email = TextEditingController();

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  bool get _valid => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(_email.text.trim());

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('Ajouter une cuisinière à ${widget.cuisine.nom}', 'Add a cook to ${widget.cuisine.nom}')),
    content: SizedBox(
      width: 420,
      child: TextField(
        controller: _email,
        autofocus: true,
        keyboardType: TextInputType.emailAddress,
        maxLength: 254,
        decoration: InputDecoration(
          labelText: context.t('Courriel de son compte', 'Their account’s email'),
          helperText: context.t(
            'Compte Google ou Apple, ouvert une fois dans l’app. Un compte par courriel et mot de passe passe par une candidature.',
            'A Google or Apple account, opened once in the app. An email-and-password account goes through an application.',
          ),
          helperMaxLines: 2,
          counterText: '',
        ),
        onChanged: (_) => setState(() {}),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
      FilledButton(
        onPressed: _valid ? () => Navigator.pop(context, _email.text.trim()) : null,
        child: Text(context.t('Donner le rôle', 'Give the role')),
      ),
    ],
  );
}
