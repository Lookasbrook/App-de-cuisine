import 'package:flutter/material.dart';

import '../domain/ingredient.dart';

/// Picks one ingredient of the closed list. There is no way to type a new one.
Future<Ingredient?> pickIngredient(BuildContext context, List<Ingredient> all, {Set<String> exclude = const {}}) =>
    showModalBottomSheet<Ingredient>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _IngredientPicker([
        for (final i in all)
          if (!exclude.contains(i.id)) i,
      ]),
    );

class _IngredientPicker extends StatefulWidget {
  const _IngredientPicker(this.ingredients);

  final List<Ingredient> ingredients;

  @override
  State<_IngredientPicker> createState() => _IngredientPickerState();
}

class _IngredientPickerState extends State<_IngredientPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final results = widget.ingredients.where((i) => i.matches(_query)).toList();
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.6,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Chercher un ingrédient', prefixIcon: Icon(Icons.search)),
                onChanged: (value) => setState(() => _query = value),
              ),
            ),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('Cet ingrédient n’est pas dans la liste.'))
                  : ListView.builder(
                      itemCount: results.length,
                      itemBuilder: (context, index) => ListTile(
                        title: Text(results[index].nom),
                        onTap: () => Navigator.pop(context, results[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
