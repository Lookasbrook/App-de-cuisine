import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/ui.dart';
import '../../../core/widgets/async_view.dart';
import '../../contribute/data/application_repository.dart';
import '../../contribute/domain/application.dart';
import '../../cuisine_choice/data/cuisine_repository.dart';
import '../../cuisine_choice/domain/cuisine.dart';
import '../../../app/l10n/lang.dart';
import '../data/contribution_repository.dart';
import '../data/cook_role_repository.dart';
import 'approvals_tab.dart';

class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key, this.toApprove = false});

  /// Opens on what the cooks sent.
  final bool toApprove;

  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
    length: 3,
    initialIndex: toApprove ? 2 : 0,
    child: Scaffold(
      appBar: AppBar(
        title: Text(context.t('Administration', 'Admin')),
        bottom: TabBar(
          // Each tab as wide as its words: three do not share a phone's width with a large text size.
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            Tab(text: context.t('Candidatures', 'Applications')),
            Tab(text: context.t('Cuisinières', 'Cooks')),
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  Text(context.t('À approuver', 'To approve')),
                  if (ref.watch(pendingContributionsProvider).value?.length case final count? when count > 0)
                    _CountPill(count),
                ],
              ),
            ),
          ],
        ),
      ),
      body: PageBody(
        maxWidth: 800,
        child: TabBarView(
          children: [
            AsyncView(
              value: ref.watch(pendingApplicationsProvider),
              onRetry: () => ref.invalidate(pendingApplicationsProvider),
              builder: (pending) => pending.isEmpty
                  ? MessageView(
                      icon: Icons.inbox_outlined,
                      message: context.t('Aucune candidature en attente.', 'No pending applications.'),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                          child: Text(
                            context.t(
                              '${pending.length} candidature${pending.length > 1 ? 's' : ''} en attente',
                              '${pending.length} pending application${pending.length > 1 ? 's' : ''}',
                            ),
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.muted),
                          ),
                        ),
                        for (final a in pending) _ApplicationCard(a, key: ValueKey(a.uid)),
                      ],
                    ),
            ),
            const _CooksTab(),
            const ApprovalsTab(),
          ],
        ),
      ),
    ),
  );
}

/// How many contributions wait, next to the name of the tab.
class _CountPill extends StatelessWidget {
  const _CountPill(this.count);

  final int count;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.palette.mangoSoft, borderRadius: BorderRadius.circular(10)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      child: Text('$count', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: context.palette.mangoInk)),
    ),
  );
}

class _CooksTab extends ConsumerStatefulWidget {
  const _CooksTab();

  @override
  ConsumerState<_CooksTab> createState() => _CooksTabState();
}

class _CooksTabState extends ConsumerState<_CooksTab> {
  Future<void> _grantNew() async {
    final cuisines = ref.read(cuisinesProvider).value ?? const <Cuisine>[];
    final result = await showDialog<({String email, List<String> cuisines})>(
      context: context,
      builder: (_) => _GrantCookDialog(cuisines: cuisines),
    );
    if (result == null || !mounted) return;
    await _run(() => ref.read(cookRoleRepositoryProvider).setCuisines(email: result.email, cuisines: result.cuisines));
  }

  Future<void> _editCook(CookAccount cook, List<CookAccount> all) async {
    final cuisines = ref.read(cuisinesProvider).value ?? const <Cuisine>[];
    final selected = await showDialog<List<String>>(
      context: context,
      builder: (_) => _EditCookDialog(cook: cook, cuisines: cuisines, allCooks: all),
    );
    if (selected == null || !mounted) return;
    await _run(() => ref.read(cookRoleRepositoryProvider).setCuisines(uid: cook.uid, cuisines: selected));
  }

  Future<void> _run(Future<CookAccount> Function() action) async {
    try {
      await action();
      ref.read(analyticsProvider).log('role_cuisiniere_modifie');
      ref.invalidate(cookAccountsProvider);
      if (mounted) showMessage(context, context.t('Rôle mis à jour.', 'Role updated.'));
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cuisines = {for (final c in ref.watch(cuisinesProvider).value ?? const <Cuisine>[]) c.id: c};
    return AsyncView(
      value: ref.watch(cookAccountsProvider),
      onRetry: () => ref.invalidate(cookAccountsProvider),
      builder: (cooks) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          FilledButton.icon(
            onPressed: _grantNew,
            icon: const Icon(Icons.person_add_outlined),
            label: Text(context.t('Attribuer le rôle cuisinière', 'Assign cook role')),
          ),
          const SizedBox(height: 16),
          if (cooks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Text(
                context.t(
                  'Aucune cuisinière configurée. Ajoute un compte par courriel ci-dessus.',
                  'No cooks assigned yet. Add an account by email above.',
                ),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: context.palette.muted),
              ),
            )
          else
            for (final cook in cooks)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  title: Text(cook.nom.isEmpty ? cook.email : cook.nom),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      if (cook.nom.isNotEmpty && cook.email.isNotEmpty) Text(cook.email),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final id in cook.cuisines)
                            MetaPill(
                              icon: Icons.restaurant_menu,
                              tone: PillTone.good,
                              label: cuisines[id] == null
                                  ? id
                                  : '${cuisines[id]!.drapeau} ${cuisines[id]!.nomIn(context.lang)}',
                            ),
                        ],
                      ),
                    ],
                  ),
                  trailing: TextButton(
                    onPressed: () => _editCook(cook, cooks),
                    child: Text(context.t('Modifier', 'Edit')),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

/// The cuisines given to a cook: all of Africa in one tap, or country by country.
class _CuisinePicker extends StatelessWidget {
  const _CuisinePicker({required this.cuisines, required this.selected, required this.onChanged});

  final List<Cuisine> cuisines;

  /// Changed in place, then [onChanged] is called.
  final Set<String> selected;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final african = [
      for (final c in cuisines)
        if (c.isAfrican) c.id,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (african.isNotEmpty)
          OutlinedButton(
            // Only ever adds: a cuisine is taken back one by one, on purpose.
            onPressed: selected.containsAll(african)
                ? null
                : () {
                    selected.addAll(african);
                    onChanged();
                  },
            child: Text(context.t('Tous les pays d’Afrique', 'All African countries'), textAlign: TextAlign.center),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final c in cuisines)
              FilterChip(
                label: Text('${c.drapeau} ${c.nomIn(context.lang)}'),
                selected: selected.contains(c.id),
                onSelected: (on) {
                  on ? selected.add(c.id) : selected.remove(c.id);
                  onChanged();
                },
              ),
          ],
        ),
      ],
    );
  }
}

class _GrantCookDialog extends StatefulWidget {
  const _GrantCookDialog({required this.cuisines});

  final List<Cuisine> cuisines;

  @override
  State<_GrantCookDialog> createState() => _GrantCookDialogState();
}

class _GrantCookDialogState extends State<_GrantCookDialog> {
  final _email = TextEditingController();
  final _selected = <String>{};

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final valid = _email.text.trim().contains('@') && _selected.isNotEmpty;
    return AlertDialog(
      title: Text(context.t('Nouvelle cuisinière', 'Assign cook role')),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: context.t('Courriel du compte', 'Account email'),
                helperText: context.t(
                  'Le compte doit déjà exister et être vérifié.',
                  'Account must exist and be verified.',
                ),
                helperMaxLines: 3,
              ),
            ),
            Text(context.t('Cuisines confiées', 'Assigned cuisines'), style: Theme.of(context).textTheme.labelLarge),
            _CuisinePicker(cuisines: widget.cuisines, selected: _selected, onChanged: () => setState(() {})),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
        TextButton(
          onPressed: valid
              ? () => Navigator.pop(context, (email: _email.text.trim(), cuisines: _selected.toList()))
              : null,
          child: Text(context.t('Donner le rôle', 'Assign role')),
        ),
      ],
    );
  }
}

class _EditCookDialog extends StatefulWidget {
  const _EditCookDialog({required this.cook, required this.cuisines, required this.allCooks});

  final CookAccount cook;
  final List<Cuisine> cuisines;
  final List<CookAccount> allCooks;

  @override
  State<_EditCookDialog> createState() => _EditCookDialogState();
}

class _EditCookDialogState extends State<_EditCookDialog> {
  late final Set<String> _selected = {...widget.cook.cuisines};

  List<String> _orphaned() {
    final removed = widget.cook.cuisines.where((id) => !_selected.contains(id));
    return [
      for (final id in removed)
        if (!widget.allCooks.any((c) => c.uid != widget.cook.uid && c.cuisines.contains(id))) id,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final orphaned = _orphaned();
    return AlertDialog(
      title: Text(widget.cook.nom.isEmpty ? widget.cook.email : widget.cook.nom),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            _CuisinePicker(cuisines: widget.cuisines, selected: _selected, onChanged: () => setState(() {})),
            if (orphaned.isNotEmpty)
              Text(
                context.t(
                  'Attention : aucune autre cuisinière n’est assignée à ${orphaned.map((id) => widget.cuisines.where((c) => c.id == id).firstOrNull?.nom ?? id).join(', ')}.',
                  'Warning: no other cook is assigned to ${orphaned.map((id) => widget.cuisines.where((c) => c.id == id).firstOrNull?.nomIn(Lang.en) ?? id).join(', ')}.',
                ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.mangoInk),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
        TextButton(
          onPressed: () => Navigator.pop(context, _selected.toList()),
          child: Text(
            _selected.isEmpty ? context.t('Retirer le rôle', 'Revoke role') : context.t('Enregistrer', 'Save'),
          ),
        ),
      ],
    );
  }
}

class _ApplicationCard extends ConsumerStatefulWidget {
  const _ApplicationCard(this.application, {super.key});

  final Application application;

  @override
  ConsumerState<_ApplicationCard> createState() => _ApplicationCardState();
}

class _ApplicationCardState extends ConsumerState<_ApplicationCard> {
  bool _busy = false;

  Future<void> _decide(String decision, Future<void> Function(ApplicationRepository repository) action) async {
    setState(() => _busy = true);
    try {
      await action(ref.read(applicationRepositoryProvider));
      ref.read(analyticsProvider).log('candidature_traitee', {'decision': decision});
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _accept() async {
    final target = await showDialog<CuisineTarget>(
      context: context,
      builder: (_) =>
          _TargetDialog(application: widget.application, cuisines: ref.read(cuisinesProvider).value ?? const []),
    );
    if (target != null) await _decide('accepter', (r) => r.accept(widget.application.uid, target));
  }

  Future<void> _refuse() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.t('Refuser ${widget.application.nom} ?', 'Turn down ${widget.application.nom}?')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Annuler', 'Cancel'))),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.t('Confirmer le refus', 'Turn down')),
          ),
        ],
      ),
    );
    if (sure == true) await _decide('refuser', (r) => r.refuse(widget.application.uid));
  }

  @override
  Widget build(BuildContext context) {
    // Keeps the list of cuisines ready for the dialog.
    ref.watch(cuisinesProvider);
    final a = widget.application;
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              spacing: 12,
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: context.palette.leafSoft,
                  foregroundColor: context.palette.leafDeep,
                  child: Text(
                    a.nom.trim().isEmpty ? '?' : a.nom.trim()[0].toUpperCase(),
                    style: theme.textTheme.titleLarge?.copyWith(color: context.palette.leafDeep),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(a.nom, style: theme.textTheme.titleLarge),
                      Text(a.pays, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: MetaPill(icon: Icons.restaurant_menu, label: a.cuisine),
            ),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: context.palette.ground, borderRadius: BorderRadius.circular(12)),
              child: Text(a.exempleDePlat, style: theme.textTheme.bodyLarge),
            ),
            Row(
              spacing: 10,
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _busy ? null : _refuse,
                    child: Text(context.t('Refuser', 'Turn down')),
                  ),
                ),
                Expanded(
                  child: FilledButton(onPressed: _busy ? null : _accept, child: Text(context.t('Accepter', 'Accept'))),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// The founder chooses the cuisine: what the applicant typed is only a suggestion.
class _TargetDialog extends StatefulWidget {
  const _TargetDialog({required this.application, required this.cuisines});

  final Application application;
  final List<Cuisine> cuisines;

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  String? _existing;
  late final _name = TextEditingController(text: widget.application.cuisine);
  late final _country = TextEditingController(text: widget.application.pays);
  final _flag = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _country.dispose();
    _flag.dispose();
    super.dispose();
  }

  bool get _complete => _existing != null || [_name, _country, _flag].every((c) => c.text.trim().isNotEmpty);

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      context.t('Quelle cuisine pour ${widget.application.nom} ?', 'Which cuisine for ${widget.application.nom}?'),
    ),
    content: SizedBox(
      width: 420,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final c in widget.cuisines)
                  ChoiceChip(
                    label: Text('${c.drapeau} ${c.nomIn(context.lang)}'),
                    selected: _existing == c.id,
                    onSelected: (_) => setState(() => _existing = c.id),
                  ),
                ChoiceChip(
                  label: Text(context.t('Nouvelle cuisine', 'New cuisine')),
                  selected: _existing == null,
                  onSelected: (_) => setState(() => _existing = null),
                ),
              ],
            ),
            if (_existing == null)
              for (final (controller, label, max) in [
                (_name, context.t('Nom affiché', 'Display name'), 80),
                (_country, context.t('Pays', 'Country'), 80),
                (_flag, context.t('Drapeau (emoji, obligatoire)', 'Flag (emoji, required)'), 16),
              ])
                TextField(
                  controller: controller,
                  maxLength: max,
                  decoration: InputDecoration(labelText: label, counterText: ''),
                  onChanged: (_) => setState(() {}),
                ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
      TextButton(
        onPressed: !_complete
            ? null
            : () => Navigator.pop(
                context,
                _existing != null
                    ? ExistingCuisine(_existing!)
                    : NewCuisine(nom: _name.text.trim(), pays: _country.text.trim(), drapeau: _flag.text.trim()),
              ),
        child: Text(context.t('Donner le rôle', 'Give the role')),
      ),
    ],
  );
}
