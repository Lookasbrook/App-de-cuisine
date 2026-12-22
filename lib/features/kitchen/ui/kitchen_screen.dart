import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../app/theme.dart';
import '../../../core/firebase/feature_flags.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../data/kitchen_repository.dart';
import '../domain/kitchen.dart';
import 'kitchen_scene.dart';
import '../../ingredients/ui/ingredient_image.dart';

class KitchenScreen extends ConsumerStatefulWidget {
  const KitchenScreen({super.key});

  @override
  ConsumerState<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends ConsumerState<KitchenScreen> {
  bool _logged = false;

  /// The room in perspective first; the plain list stays one tap away.
  bool _scene = true;

  void _setScene(bool scene) {
    setState(() => _scene = scene);
    ref.read(analyticsProvider).log('ma_cuisine_mode', {'mode': scene ? '3d' : 'liste'});
  }

  void _openZone(Zone zone) {
    ref.read(analyticsProvider).log('ma_cuisine_meuble', {'zone': zone.id});
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final kitchen = ref.watch(kitchenProvider).value;
          final names = ref.watch(ingredientsByIdProvider).value;
          if (kitchen == null || names == null) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: _zone(kitchen, zone, names, inSheet: true),
            ),
          );
        },
      ),
    );
  }

  Widget _zoneChip(SceneZone z) {
    final ink = z.zone.inkOf(context);
    return Material(
      color: z.zone.tintOf(context),
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openZone(z.zone),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Icon(z.zone.icon, size: context.iconSize(18), color: ink),
                Text(
                  '${z.zone.labelIn(context.lang)} ${z.count}',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w700),
                ),
                if (z.urgent > 0)
                  Container(
                    width: 9,
                    height: 9,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: z.expired > 0 ? context.palette.chili : context.palette.mango,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sceneCard(Kitchen kitchen) {
    final today = ref.read(clockProvider)();
    final zones = [
      for (final zone in Zone.values.where(kitchen.zones.contains))
        SceneZone(
          zone: zone,
          count: kitchen.inZone(zone).length,
          expired: kitchen.inZone(zone).values.where((i) => i.isExpired(today)).length,
          soon: kitchen.inZone(zone).values.where((i) {
            final days = i.daysLeft(today);
            return days != null && days >= 0 && days <= useSoonDays;
          }).length,
        ),
    ];
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 8, 8, 14),
          child: Column(
            children: [
              if (kitchen.articles.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
                  child: Text(
                    context.t(
                      'Tes meubles sont vides. Coche ce que tu as : chaque ingrédient va à sa place.',
                      'Your cupboards are empty. Check what you have: each ingredient goes in its place.',
                    ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyLarge,
                  ),
                ),
              KitchenScene(zones: zones, onOpen: _openZone, appliances: kitchen.config?.equipement ?? const []),
              // The same zones as chips: a sure target for anyone who does not think of touching the furniture.
              ExcludeSemantics(
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [for (final z in zones) _zoneChip(z)],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                context.t(
                  'Glisse pour tourner la pièce. Touche un meuble pour l’ouvrir.',
                  'Swipe to turn the room. Tap a cupboard to open it.',
                ),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Runs a write; on failure says why and returns false.
  Future<bool> _write(Future<void> Function(KitchenRepository repository, String uid) action) async {
    try {
      await action(ref.read(kitchenRepositoryProvider), ref.read(currentUidProvider));
      return true;
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(titleSpacing: 16, title: Text(context.t('Ma cuisine', 'My kitchen'))),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(kitchenProvider),
        onRetry: ref.retryKitchen,
        builder: (kitchen) {
          if (!_logged) {
            _logged = true;
            ref.read(analyticsProvider).log('ma_cuisine_vue', {'articles': kitchen.articles.length});
          }
          return AsyncView(
            value: ref.watch(ingredientsByIdProvider),
            onRetry: () => ref.invalidate(ingredientsProvider),
            builder: (names) => ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
              children: [
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => context.push('/ingredients'),
                        icon: const Icon(Icons.checklist),
                        label: Text(context.t('Cocher ce que j’ai', 'Check what I have')),
                      ),
                    ),
                    if (ref.watch(photoEnabledProvider))
                      IconButton.outlined(
                        tooltip: context.t('Photographier ce que j’ai', 'Take a photo of what I have'),
                        style: IconButton.styleFrom(
                          minimumSize: const Size(54, 54),
                          side: BorderSide(color: context.palette.line, width: 1.5),
                          backgroundColor: context.palette.card,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => context.push('/photo'),
                        icon: Icon(Icons.photo_camera_outlined, color: context.palette.leaf),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: SegmentedButton<bool>(
                    style: SegmentedButton.styleFrom(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      side: BorderSide(color: context.palette.line, width: 1.5),
                      backgroundColor: context.palette.card,
                      selectedBackgroundColor: context.palette.leafSoft,
                      selectedForegroundColor: context.palette.leafDeep,
                      foregroundColor: context.palette.muted,
                      minimumSize: const Size(0, 48),
                    ),
                    segments: [
                      ButtonSegment(
                        value: true,
                        icon: const Icon(Icons.view_in_ar_outlined),
                        label: Text(context.t('Vue 3D', '3D view')),
                      ),
                      ButtonSegment(
                        value: false,
                        icon: const Icon(Icons.view_list_outlined),
                        label: Text(context.t('Liste', 'List')),
                      ),
                    ],
                    selected: {_scene},
                    showSelectedIcon: false,
                    onSelectionChanged: (value) => _setScene(value.first),
                  ),
                ),
                if (_scene)
                  _sceneCard(kitchen)
                else
                  for (final zone in Zone.values.where(kitchen.zones.contains)) _zone(kitchen, zone, names),
                SectionTitle(context.t('Mes appareils', 'My appliances')),
                _equipment(kitchen),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => context.push('/installation'),
                    icon: const Icon(Icons.chat_bubble_outline),
                    label: Text(
                      kitchen.config == null
                          ? context.t('Installer avec l’assistant', 'Set up with the assistant')
                          : context.t('Refaire l’installation', 'Redo the setup'),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _zone(Kitchen kitchen, Zone zone, Map<String, Ingredient> names, {bool inSheet = false}) {
    // What spoils first comes first (expired at the top), then the rest by name.
    final items = kitchen.inZone(zone).entries.toList()
      ..sort((a, b) {
        final da = a.value.peremption, db = b.value.peremption;
        if (da != db) {
          if (da == null) return 1;
          if (db == null) return -1;
          return da.compareTo(db);
        }
        return (names[a.key]?.nomIn(context.lang) ?? a.key).compareTo(names[b.key]?.nomIn(context.lang) ?? b.key);
      });
    final today = ref.read(clockProvider)();
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.only(top: inSheet ? 0 : 16),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
              child: Row(
                spacing: 12,
                children: [
                  IconBadge(
                    icon: zone.icon,
                    background: zone.tintOf(context),
                    foreground: zone.inkOf(context),
                    size: 40,
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      child: Text(zone.labelIn(context.lang), style: theme.textTheme.titleLarge),
                    ),
                  ),
                  if (items.isNotEmpty)
                    Text('${items.length}', style: theme.textTheme.titleMedium?.copyWith(color: context.palette.muted)),
                  IconButton(
                    tooltip: context.t(
                      'Remplir : ${zone.labelIn(context.lang)}',
                      'Fill: ${zone.labelIn(context.lang)}',
                    ),
                    onPressed: () => context.push('/ingredients?zone=${zone.id}'),
                    icon: Icon(Icons.add_circle_outline, color: context.palette.leaf),
                  ),
                ],
              ),
            ),
            if (items.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(68, 0, 16, 16),
                child: Text(
                  context.t('Rien ici.', 'Nothing here.'),
                  style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
                ),
              ),
            for (final MapEntry(key: id, value: item) in items) ...[
              const Divider(indent: 16),
              _itemRow(id, names[id]?.nomIn(context.lang) ?? id, item, kitchen.zones, today),
            ],
          ],
        ),
      ),
    );
  }

  Widget _itemRow(String id, String name, PantryItem item, Set<Zone> zones, DateTime today) {
    final theme = Theme.of(context);
    final days = item.daysLeft(today);
    final expiry = describeExpiry(item, today, context.lang);
    final details = [?item.quantite, if (expiry.isNotEmpty) expiry].join(' · ');
    final color = switch (days) {
      final d? when d < 0 => context.palette.chili,
      final d? when d <= useSoonDays => context.palette.mangoInk,
      _ => context.palette.muted,
    };
    return InkWell(
      onTap: () => _edit(id, name, item, zones),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 4, 10),
        child: Row(
          spacing: 12,
          children: [
            IngredientImage(id),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(name, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w500)),
                  if (details.isNotEmpty)
                    Text(
                      details,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: color,
                        fontWeight: days != null && days <= useSoonDays ? FontWeight.w600 : null,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: context.t('Retirer $name', 'Remove $name'),
              icon: Icon(Icons.close, size: context.iconSize(20), color: context.palette.muted),
              onPressed: () async {
                ref.read(analyticsProvider).log('article_retire');
                // A wet finger or a scroll can hit the cross: removing is undoable for a few seconds.
                final messenger = ScaffoldMessenger.of(context);
                final (removed, undo) = (
                  context.t('$name retiré de ta cuisine', '$name removed from your kitchen'),
                  context.t('Annuler', 'Undo'),
                );
                if (!await _write((repository, uid) => repository.updateArticles(uid, remove: [id]))) return;
                messenger
                  ..hideCurrentSnackBar()
                  ..showSnackBar(
                    SnackBar(
                      content: Text(removed),
                      action: SnackBarAction(
                        label: undo,
                        onPressed: () {
                          ref.read(analyticsProvider).log('article_retire_annule');
                          _write((repository, uid) => repository.updateArticles(uid, set: {id: item}));
                        },
                      ),
                    ),
                  );
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _edit(String id, String name, PantryItem item, Set<Zone> zones) async {
    final edited = await showModalBottomSheet<PantryItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(name: name, item: item, zones: zones, today: ref.read(clockProvider)()),
    );
    if (edited != null) await _write((repository, uid) => repository.updateArticles(uid, set: {id: edited}));
  }

  Widget _equipment(Kitchen kitchen) => AsyncView(
    value: ref.watch(applianceCatalogueProvider),
    onRetry: () => ref.invalidate(applianceCatalogueProvider),
    builder: (catalogue) {
      final config = kitchen.config ?? const KitchenConfig();
      return Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final appliance in [...catalogue, ...config.appareilsPerso])
            FilterChip(
              label: Text(appliance.nomIn(context.lang)),
              selected: config.equipement.contains(appliance.id),
              onSelected: (on) {
                ref.read(analyticsProvider).log('equipement_modifie');
                final owned = [...config.equipement.where((id) => id != appliance.id), if (on) appliance.id];
                _write((repository, uid) => repository.saveConfig(uid, config.withEquipment(owned)));
              },
            ),
        ],
      );
    },
  );
}

class _ItemSheet extends StatefulWidget {
  const _ItemSheet({required this.name, required this.item, required this.zones, required this.today});

  final String name;
  final PantryItem item;
  final Set<Zone> zones;
  final DateTime today;

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late final _quantity = TextEditingController(text: widget.item.quantite);
  late Zone _zone = widget.item.zone.within(widget.zones);
  late String? _expiry = widget.item.peremption;

  @override
  void dispose() {
    _quantity.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateTime(widget.today.year, widget.today.month, widget.today.day);
    final current = DateTime.tryParse(_expiry ?? '');
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null || current.isBefore(today) ? today : current,
      firstDate: today,
      lastDate: DateTime(today.year + 5),
    );
    if (picked != null && mounted) setState(() => _expiry = formatDay(picked));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Text(widget.name, style: Theme.of(context).textTheme.titleLarge),
        TextField(
          controller: _quantity,
          maxLength: 40,
          decoration: InputDecoration(labelText: context.t('Quantité (facultatif)', 'Quantity (optional)')),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                _expiry == null
                    ? context.t('Pas de date', 'No date')
                    : context.t(
                        'À utiliser avant le ${formatShortDay(_expiry!, widget.today)}',
                        'Use by ${formatShortDay(_expiry!, widget.today, Lang.en)}',
                      ),
              ),
            ),
            if (_expiry != null)
              TextButton(onPressed: () => setState(() => _expiry = null), child: Text(context.t('Effacer', 'Clear'))),
            TextButton(onPressed: _pickDate, child: Text(context.t('Choisir une date', 'Choose a date'))),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final zone in Zone.values.where(widget.zones.contains))
              ChoiceChip(
                label: Text(zone.labelIn(context.lang)),
                selected: _zone == zone,
                onSelected: (_) => setState(() => _zone = zone),
              ),
          ],
        ),
        FilledButton(
          onPressed: () {
            final quantity = _quantity.text.trim();
            Navigator.pop(
              context,
              PantryItem(zone: _zone, quantite: quantity.isEmpty ? null : quantity, peremption: _expiry),
            );
          },
          child: Text(context.t('Enregistrer', 'Save')),
        ),
      ],
    ),
  );
}
