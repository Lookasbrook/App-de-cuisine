import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/domain/ingredient.dart';
import '../data/kitchen_repository.dart';
import '../domain/kitchen.dart';

class KitchenScreen extends ConsumerStatefulWidget {
  const KitchenScreen({super.key});

  @override
  ConsumerState<KitchenScreen> createState() => _KitchenScreenState();
}

class _KitchenScreenState extends ConsumerState<KitchenScreen> {
  bool _logged = false;

  Future<void> _write(Future<void> Function(KitchenRepository repository, String uid) action) async {
    try {
      await action(ref.read(kitchenRepositoryProvider), ref.read(currentUidProvider));
    } catch (error) {
      if (mounted) showMessage(context, Failure.from(error).message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ma cuisine')),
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
              padding: const EdgeInsets.all(16),
              children: [
                FilledButton.icon(
                  onPressed: () => context.push('/ingredients'),
                  icon: const Icon(Icons.checklist),
                  label: const Text('Cocher ce que j’ai'),
                ),
                for (final zone in Zone.values.where(kitchen.zones.contains)) _zone(kitchen, zone, names),
                const SizedBox(height: 24),
                Text('Mes appareils', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 8),
                _equipment(kitchen),
                const SizedBox(height: 16),
                OutlinedButton.icon(
                  onPressed: () => context.push('/installation'),
                  icon: const Icon(Icons.chat_bubble_outline),
                  label: Text(kitchen.config == null ? 'Installer avec l’assistant' : 'Refaire l’installation'),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _zone(Kitchen kitchen, Zone zone, Map<String, Ingredient> names) {
    final items = kitchen.inZone(zone).entries.toList()
      ..sort((a, b) => (names[a.key]?.nom ?? a.key).compareTo(names[b.key]?.nom ?? b.key));
    final today = ref.watch(clockProvider)();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 24, bottom: 8),
          child: Row(
            children: [
              Expanded(child: Text(zone.label, style: Theme.of(context).textTheme.titleLarge)),
              IconButton(
                tooltip: 'Remplir : ${zone.label}',
                onPressed: () => context.push('/ingredients?zone=${zone.id}'),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
        ),
        if (items.isEmpty) const Text('Rien ici.'),
        for (final MapEntry(key: id, value: item) in items)
          Card(
            margin: const EdgeInsets.only(bottom: 6),
            child: ListTile(
              title: Text(names[id]?.nom ?? id),
              subtitle: switch ([?item.quantite, if (item.peremption != null) _expiry(item, today)].join(', ')) {
                '' => null,
                final details => Text(
                  details,
                  style: item.isExpired(today) ? TextStyle(color: Theme.of(context).colorScheme.error) : null,
                ),
              },
              trailing: IconButton(
                tooltip: 'Retirer ${names[id]?.nom ?? id}',
                icon: const Icon(Icons.close),
                onPressed: () {
                  ref.read(analyticsProvider).log('article_retire');
                  _write((repository, uid) => repository.updateArticles(uid, remove: [id]));
                },
              ),
              onTap: () => _edit(id, names[id]?.nom ?? id, item, kitchen.zones),
            ),
          ),
      ],
    );
  }

  String _expiry(PantryItem item, DateTime today) =>
      item.isExpired(today) ? 'périmé depuis le ${item.peremption}' : 'à utiliser avant le ${item.peremption}';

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
              label: Text(appliance.nom),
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
          decoration: const InputDecoration(labelText: 'Quantité (facultatif)'),
        ),
        Row(
          children: [
            Expanded(child: Text(_expiry == null ? 'Pas de date' : 'À utiliser avant le $_expiry')),
            if (_expiry != null)
              TextButton(onPressed: () => setState(() => _expiry = null), child: const Text('Effacer')),
            TextButton(onPressed: _pickDate, child: const Text('Choisir une date')),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            for (final zone in Zone.values.where(widget.zones.contains))
              ChoiceChip(
                label: Text(zone.label),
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
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
}
