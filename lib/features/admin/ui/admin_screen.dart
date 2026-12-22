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

class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Candidatures')),
    body: PageBody(
      maxWidth: 800,
      child: AsyncView(
        value: ref.watch(pendingApplicationsProvider),
        onRetry: () => ref.invalidate(pendingApplicationsProvider),
        builder: (pending) => pending.isEmpty
            ? const MessageView(icon: Icons.inbox_outlined, message: 'Aucune candidature en attente.')
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                    child: Text(
                      '${pending.length} candidature${pending.length > 1 ? 's' : ''} en attente',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.muted),
                    ),
                  ),
                  for (final a in pending) _ApplicationCard(a, key: ValueKey(a.uid)),
                ],
              ),
      ),
    ),
  );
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
      if (mounted) showMessage(context, Failure.from(error).message);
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
        title: Text('Refuser ${widget.application.nom} ?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Annuler')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Confirmer le refus')),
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
                  child: OutlinedButton(onPressed: _busy ? null : _refuse, child: const Text('Refuser')),
                ),
                Expanded(
                  child: FilledButton(onPressed: _busy ? null : _accept, child: const Text('Accepter')),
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
    title: Text('Quelle cuisine pour ${widget.application.nom} ?'),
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
                    label: Text('${c.drapeau} ${c.nom}'),
                    selected: _existing == c.id,
                    onSelected: (_) => setState(() => _existing = c.id),
                  ),
                ChoiceChip(
                  label: const Text('Nouvelle cuisine'),
                  selected: _existing == null,
                  onSelected: (_) => setState(() => _existing = null),
                ),
              ],
            ),
            if (_existing == null)
              for (final (controller, label, max) in [
                (_name, 'Nom affiché', 80),
                (_country, 'Pays', 80),
                (_flag, 'Drapeau (emoji)', 16),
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
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      TextButton(
        onPressed: !_complete
            ? null
            : () => Navigator.pop(
                context,
                _existing != null
                    ? ExistingCuisine(_existing!)
                    : NewCuisine(nom: _name.text.trim(), pays: _country.text.trim(), drapeau: _flag.text.trim()),
              ),
        child: const Text('Donner le rôle'),
      ),
    ],
  );
}
