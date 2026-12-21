import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/navigation.dart';
import '../../../core/widgets/async_view.dart';
import '../../auth/auth_providers.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../kitchen/domain/kitchen.dart';
import '../data/ingredient_repository.dart';
import '../domain/detection.dart';
import '../domain/ingredient.dart';

/// One screen for the checklist and for correcting a photo. Nothing is saved before the button is pressed.
class IngredientsScreen extends ConsumerWidget {
  const IngredientsScreen({super.key, this.zone, this.thenChooseCuisine = false});

  final Zone? zone;
  final bool thenChooseCuisine;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('Qu’est-ce que tu as ?')),
    body: PageBody(
      child: AsyncView(
        value: ref.watch(ingredientsProvider),
        onRetry: () => ref.invalidate(ingredientsProvider),
        builder: (all) => AsyncView(
          value: ref.watch(kitchenProvider),
          onRetry: ref.retryKitchen,
          builder: (kitchen) => all.isEmpty
              ? const MessageView(icon: Icons.list_alt, message: 'La liste des ingrédients est vide pour l’instant.')
              : _Checklist(all: all, kitchen: kitchen, zone: zone, thenChooseCuisine: thenChooseCuisine),
        ),
      ),
    ),
  );
}

class _Checklist extends ConsumerStatefulWidget {
  const _Checklist({required this.all, required this.kitchen, required this.zone, required this.thenChooseCuisine});

  final List<Ingredient> all;
  final Kitchen kitchen;
  final Zone? zone;
  final bool thenChooseCuisine;

  @override
  ConsumerState<_Checklist> createState() => _ChecklistState();
}

class _ChecklistState extends ConsumerState<_Checklist> {
  late final Detection? _detection = ref.read(detectionProvider);
  late final Set<String> _initial = widget.kitchen.articles.keys.toSet();
  late final Set<String> _checked = {..._initial, ...?_detection?.ingredientIds};
  late Zone? _zone = widget.zone;
  String _query = '';
  bool _busy = false;
  String? _error;

  Set<String> get _added => _checked.difference(_initial);
  Set<String> get _removed => _initial.difference(_checked);

  String get _buttonLabel {
    final (added, removed) = (_added.length, _removed.length);
    if (added == 0 && removed == 0) return 'Continuer';
    return [
      if (added > 0) 'Ajouter $added',
      if (removed > 0) '${added > 0 ? 'retirer' : 'Retirer'} $removed',
    ].join(' et ');
  }

  Future<void> _confirm() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final byId = {for (final i in widget.all) i.id: i};
    final zones = widget.kitchen.zones;
    try {
      if (_added.isNotEmpty || _removed.isNotEmpty) {
        await ref
            .read(kitchenRepositoryProvider)
            .updateArticles(
              ref.read(currentUidProvider),
              set: {
                for (final id in _added)
                  if (byId[id] case final ingredient?) id: PantryItem(zone: ingredient.zone.within(zones)),
              },
              remove: _removed,
            );
      }
      final seen = _detection?.ingredientIds.toSet();
      ref.read(analyticsProvider).log('ingredients_confirmes', {
        'nb': _checked.length,
        'source': seen == null ? 'liste' : 'photo',
        if (seen != null) 'corriges': seen.difference(_checked).length + _added.difference(seen).length,
      });
      ref.read(detectionProvider.notifier).set(null);
      if (mounted) context.goFromHome(widget.thenChooseCuisine ? '/cuisines' : '/ma-cuisine');
    } catch (error) {
      if (mounted) setState(() => _error = Failure.from(error).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seen = _detection?.ingredientIds.toSet() ?? const <String>{};
    final visible = widget.all.where((i) => i.matches(_query) && (_zone == null || i.zone == _zone)).toList();
    final rows = <Widget>[
      if (_detection != null) _photoSummary(context, seen),
      for (final i in visible)
        if (seen.contains(i.id)) _tile(i, subtitle: 'Vu sur la photo'),
      for (final i in visible)
        if (!seen.contains(i.id)) _tile(i),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            decoration: const InputDecoration(labelText: 'Chercher', prefixIcon: Icon(Icons.search)),
            onChanged: (value) => setState(() => _query = value),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Tout'),
                selected: _zone == null,
                onSelected: (_) => setState(() => _zone = null),
              ),
              for (final zone in Zone.values)
                ChoiceChip(
                  label: Text(zone.label),
                  selected: _zone == zone,
                  onSelected: (_) => setState(() => _zone = zone),
                ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? const MessageView(icon: Icons.search_off, message: 'Aucun ingrédient ne correspond.')
              : ListView.builder(itemCount: rows.length, itemBuilder: (_, index) => rows[index]),
        ),
        if (_error != null)
          Semantics(
            liveRegion: true,
            child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _busy ? null : _confirm, child: Text(_buttonLabel)),
          ),
        ),
      ],
    );
  }

  Widget _photoSummary(BuildContext context, Set<String> seen) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Text(
      seen.isEmpty
          ? 'Je n’ai reconnu aucun aliment sur la photo. Coche ce que tu as.'
          : 'Voici ce que j’ai vu. Décoche ce qui est faux, coche ce qui manque.',
      style: Theme.of(context).textTheme.titleMedium,
    ),
  );

  Widget _tile(Ingredient ingredient, {String? subtitle}) => CheckboxListTile(
    key: ValueKey(ingredient.id),
    value: _checked.contains(ingredient.id),
    title: Text(ingredient.nom),
    subtitle: subtitle == null ? null : Text(subtitle),
    onChanged: (on) => setState(() => on! ? _checked.add(ingredient.id) : _checked.remove(ingredient.id)),
  );
}
