import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../data/admin_repository.dart';
import '../domain/unknown_appliance.dart';
import 'admin_frame.dart';

/// The cooking functions a catalogue appliance can have, in the words of the admin page.
const _functions = <String, (String, String)>{
  'cuire_four': ('Cuire au four', 'Bake'),
  'cuire_plaque': ('Cuire sur plaque', 'Stovetop'),
  'mijoter': ('Mijoter', 'Simmer'),
  'rechauffer': ('Réchauffer', 'Reheat'),
  'frire_air': ('Frire à l’air', 'Air fry'),
  'cuire_pression': ('Cuire sous pression', 'Pressure cook'),
  'cuire_riz': ('Cuire le riz', 'Cook rice'),
  'mixer': ('Mixer', 'Blend'),
  'hacher': ('Hacher', 'Chop'),
  'griller': ('Griller', 'Toast'),
};

String _functionLabel(BuildContext context, String id) {
  final label = _functions[id];
  return label == null ? id : context.t(label.$1, label.$2);
}

/// `/admin/appareils`: what people own that the catalogue lacks, most frequent first, and adding it to the catalogue.
class AppliancesAdminScreen extends ConsumerWidget {
  const AppliancesAdminScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminFrame(
    page: AdminPage.appliances,
    actions: [
      IconButton(
        tooltip: context.t('Ajouter un appareil', 'Add an appliance'),
        icon: const Icon(Icons.add),
        onPressed: () => _add(context, ref, null),
      ),
    ],
    child: AsyncView(
      value: ref.watch(unknownAppliancesProvider),
      onRetry: () => ref.invalidate(unknownAppliancesProvider),
      builder: (found) => found.appareils.isEmpty
          ? MessageView(
              icon: Icons.blender_outlined,
              message: context.t(
                'Aucun appareil inconnu pour l’instant : le catalogue couvre toutes les cuisines installées.',
                'No unknown appliance for now: the catalogue covers every kitchen set up.',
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
                      spacing: 12,
                      children: [
                        Text(
                          context.t(
                            'Ajoutés à la main par les gens, absents du catalogue. Compté sur ${found.cuisines} cuisines ; personne n’est nommé.',
                            'Added by hand by people, missing from the catalogue. Counted over ${found.cuisines} kitchens; nobody is named.',
                          ),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                        ),
                        for (final a in found.appareils) _ApplianceCard(a, onAdd: () => _add(context, ref, a)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    ),
  );

  static Future<void> _add(BuildContext context, WidgetRef ref, UnknownAppliance? from) async {
    final appliance = await showDialog<NewAppliance>(context: context, builder: (_) => _AddApplianceDialog(from: from));
    if (appliance == null || !context.mounted) return;
    // Read before the call: the page may be gone when it answers.
    final repository = ref.read(adminRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final container = ProviderScope.containerOf(context, listen: false);
    final done = context.t(
      '${appliance.nom} est au catalogue : les installations le proposent d’ici quelques minutes.',
      '${appliance.nom} is in the catalogue: kitchen setups offer it within a few minutes.',
    );
    try {
      await repository.addAppliance(appliance);
      analytics.log('admin_appareil_ajoute', {'type': appliance.type});
      container
        ..invalidate(unknownAppliancesProvider)
        ..invalidate(adminDashboardProvider);
      if (context.mounted) showMessage(context, done);
    } catch (error) {
      if (context.mounted) showMessage(context, failureText(context, error));
    }
  }
}

class _ApplianceCard extends StatelessWidget {
  const _ApplianceCard(this.appliance, {required this.onAdd});

  final UnknownAppliance appliance;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final a = appliance;
    final theme = Theme.of(context);
    final what = [
      if (a.type == 'preparation') context.t('Préparation', 'Preparation') else context.t('Cuisson', 'Cooking'),
      for (final f in a.fonctions) _functionLabel(context, f),
    ].join(' · ');
    return Card(
      margin: EdgeInsets.zero,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 12, 8),
        title: Text(a.nom, style: theme.textTheme.titleMedium),
        subtitle: Text(
          '${context.t(a.personnes > 1 ? '${a.personnes} personnes' : '1 personne', a.personnes > 1 ? '${a.personnes} people' : '1 person')} · $what',
        ),
        trailing: FilledButton.tonal(onPressed: onAdd, child: Text(context.t('Ajouter', 'Add'))),
      ),
    );
  }
}

/// Name in both languages, type and functions: the functions decide which recipes the appliance unlocks.
class _AddApplianceDialog extends StatefulWidget {
  const _AddApplianceDialog({this.from});

  final UnknownAppliance? from;

  @override
  State<_AddApplianceDialog> createState() => _AddApplianceDialogState();
}

class _AddApplianceDialogState extends State<_AddApplianceDialog> {
  late final _nom = TextEditingController(text: widget.from?.nom ?? '');
  final _nomEn = TextEditingController();
  late String _type = widget.from?.type ?? 'cuisson';
  late final Set<String> _chosen = {...?widget.from?.fonctions};

  @override
  void dispose() {
    _nom.dispose();
    _nomEn.dispose();
    super.dispose();
  }

  bool get _valid =>
      _nom.text.trim().length >= 2 &&
      _nom.text.trim().length <= 60 &&
      RegExp('[A-Za-zÀ-ÿ0-9]').hasMatch(_nom.text) &&
      _nomEn.text.trim().length <= 60 &&
      (_nomEn.text.trim().isEmpty || _nomEn.text.trim().length >= 2) &&
      _chosen.isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.t('Ajouter au catalogue', 'Add to the catalogue')),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            TextField(
              controller: _nom,
              autofocus: widget.from == null,
              maxLength: 60,
              decoration: InputDecoration(labelText: context.t('Nom en français', 'Name in French')),
              onChanged: (_) => setState(() {}),
            ),
            TextField(
              controller: _nomEn,
              maxLength: 60,
              decoration: InputDecoration(
                labelText: context.t('Nom en anglais (facultatif)', 'Name in English (optional)'),
                helperText: context.t('Sinon, le nom français s’affiche en anglais aussi.', 'Otherwise the French name shows in English too.'),
              ),
              onChanged: (_) => setState(() {}),
            ),
            SegmentedButton<String>(
              segments: [
                ButtonSegment(value: 'cuisson', label: Text(context.t('Cuisson', 'Cooking'))),
                ButtonSegment(value: 'preparation', label: Text(context.t('Préparation', 'Preparation'))),
              ],
              selected: {_type},
              onSelectionChanged: (s) => setState(() => _type = s.first),
            ),
            Text(context.t('Ce qu’il permet de faire', 'What it can do'), style: Theme.of(context).textTheme.titleSmall),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final id in _functions.keys)
                  FilterChip(
                    label: Text(_functionLabel(context, id)),
                    selected: _chosen.contains(id),
                    onSelected: (on) => setState(() => on ? _chosen.add(id) : _chosen.remove(id)),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
      FilledButton(
        onPressed: _valid
            ? () => Navigator.pop(
                context,
                NewAppliance(
                  nom: _nom.text.trim(),
                  nomEn: _nomEn.text.trim(),
                  type: _type,
                  fonctions: [for (final id in _functions.keys) if (_chosen.contains(id)) id],
                ),
              )
            : null,
        child: Text(context.t('Ajouter', 'Add')),
      ),
    ],
  );
}
