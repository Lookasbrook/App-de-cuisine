import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/analytics/analytics.dart';
import '../../../core/widgets/async_view.dart';
import '../data/cuisine_repository.dart';

class CuisineChoiceScreen extends ConsumerWidget {
  const CuisineChoiceScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void choose(String? id) {
      ref.read(analyticsProvider).log('cuisine_choisie', {'cuisine': id ?? 'surprise'});
      context.push(id == null ? '/plats' : '/plats?cuisine=$id');
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tu as envie de quoi ?')),
      body: PageBody(
        child: AsyncView(
          value: ref.watch(cuisinesProvider),
          onRetry: () => ref.invalidate(cuisinesProvider),
          builder: (all) {
            final cuisines = all.where((c) => c.actif).toList();
            if (cuisines.isEmpty) {
              return const MessageView(
                icon: Icons.public,
                message: "Aucune cuisine n'est prête pour l'instant. Reviens bientôt.",
              );
            }
            return GridView.extent(
              padding: const EdgeInsets.all(16),
              maxCrossAxisExtent: 240,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
              childAspectRatio: 1.25,
              children: [
                for (final cuisine in cuisines)
                  _Tile(symbol: cuisine.drapeau, label: cuisine.nom, onTap: () => choose(cuisine.id)),
                _Tile(symbol: '🎲', label: 'Surprends-moi', onTap: () => choose(null), highlighted: true),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.symbol, required this.label, required this.onTap, this.highlighted = false});

  final String symbol;
  final String label;
  final VoidCallback onTap;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Card(
    clipBehavior: Clip.antiAlias,
    color: highlighted ? Theme.of(context).colorScheme.secondary : null,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          spacing: 8,
          children: [
            ExcludeSemantics(child: Text(symbol, style: const TextStyle(fontSize: 36))),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    ),
  );
}
