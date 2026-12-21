import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../auth/auth_providers.dart';
import '../../../auth/domain/session.dart';
import '../../../ingredients/data/ingredient_repository.dart';
import '../../../ingredients/domain/ingredient.dart';
import '../../../ingredients/ui/ingredient_picker.dart';
import '../../../recipe/data/recipe_repository.dart';
import '../../../recipe/domain/recipe.dart';
import '../domain/recipe_checks.dart';
import '../structuring.dart';

/// Loads the recipe once: the form must not change under the cook's fingers.
final _initialRecipeProvider = FutureProvider.autoDispose.family<Recipe?, String>(
  (ref, id) => ref.watch(recipeRepositoryProvider).watch(id).first,
);

class RecipeEditorScreen extends ConsumerWidget {
  const RecipeEditorScreen({super.key, this.recipeId, this.cuisineId});

  /// Null to create a recipe in [cuisineId].
  final String? recipeId;
  final String? cuisineId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = recipeId;
    final ingredients = ref.watch(ingredientsProvider);
    if (id == null) {
      return _Shell(
        child: AsyncView(
          value: ingredients,
          onRetry: () => ref.invalidate(ingredientsProvider),
          builder: (all) => _EditorForm(
            initial: Recipe(id: '', titre: '', cuisineId: cuisineId ?? ''),
            all: all,
          ),
        ),
      );
    }
    return _Shell(
      child: AsyncView(
        value: ref.watch(_initialRecipeProvider(id)),
        onRetry: () => ref.invalidate(_initialRecipeProvider(id)),
        builder: (recipe) => recipe == null
            ? const MessageView(icon: Icons.search_off, message: 'Recette introuvable.')
            : AsyncView(
                value: ingredients,
                onRetry: () => ref.invalidate(ingredientsProvider),
                builder: (all) => _EditorForm(initial: recipe, all: all),
              ),
      ),
    );
  }
}

class _Shell extends StatelessWidget {
  const _Shell({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Fiche recette')),
    body: PageBody(maxWidth: 800, child: child),
  );
}

class _IngredientRow {
  _IngredientRow(this.ingredientId, {double? quantity, this.unit = Unit.gram, this.optional = false})
    : quantity = TextEditingController(text: quantity == null || quantity == 0 ? '' : formatDecimal(quantity));

  final String ingredientId;
  final TextEditingController quantity;
  Unit unit;
  bool optional;
}

class _StepRow {
  _StepRow({String text = '', int? seconds})
    : text = TextEditingController(text: text),
      minutes = TextEditingController(text: seconds == null ? '' : formatDecimal(seconds / 60));

  final TextEditingController text;
  final TextEditingController minutes;
}

class _EditorForm extends ConsumerStatefulWidget {
  const _EditorForm({required this.initial, required this.all});

  final Recipe initial;
  final List<Ingredient> all;

  @override
  ConsumerState<_EditorForm> createState() => _EditorFormState();
}

class _EditorFormState extends ConsumerState<_EditorForm> {
  late Recipe _saved = widget.initial;
  final _title = TextEditingController();
  final _servings = TextEditingController();
  final _time = TextEditingController();
  final _name = TextEditingController();
  final _ingredients = <_IngredientRow>[];
  final _steps = <_StepRow>[];
  final _functions = <String>{};
  Difficulty _level = Difficulty.easy;
  bool _dirty = false;
  bool _busy = false;
  List<String> _problems = const [];

  /// What the AI could not fill in: shown at the top, where the cook starts reading.
  List<String> _notices = const [];

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    if (session is SignedIn) _name.text = session.profile.nom;
    _fill(widget.initial);
  }

  void _fill(Recipe recipe) {
    _title.text = recipe.titre;
    _servings.text = '${recipe.portionsDeBase}';
    _time.text = '${recipe.temps}';
    _level = recipe.niveau;
    _functions
      ..clear()
      ..addAll(recipe.fonctionsRequises);
    _ingredients.addAll([
      for (final i in recipe.ingredients)
        _IngredientRow(i.ingredientId, quantity: i.quantite, unit: i.unite, optional: i.optionnel),
    ]);
    _steps.addAll([for (final e in recipe.etapes) _StepRow(text: e.texte, seconds: e.minuteur)]);
  }

  @override
  void dispose() {
    for (final c in [_title, _servings, _time, _name]) {
      c.dispose();
    }
    for (final row in _ingredients) {
      row.quantity.dispose();
    }
    for (final row in _steps) {
      row.text.dispose();
      row.minutes.dispose();
    }
    super.dispose();
  }

  void _change(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  void _markDirty(String _) {
    if (!_dirty) setState(() => _dirty = true);
  }

  Recipe _read() => Recipe(
    id: _saved.id,
    version: _saved.version,
    cuisineId: _saved.cuisineId,
    titre: _title.text.trim(),
    portionsDeBase: int.tryParse(_servings.text.trim()) ?? 0,
    temps: int.tryParse(_time.text.trim()) ?? 0,
    niveau: _level,
    fonctionsRequises: [
      for (final f in CookingFunction.values)
        if (_functions.contains(f.id)) f.id,
    ],
    ingredients: [
      for (final row in _ingredients)
        RecipeIngredient(
          ingredientId: row.ingredientId,
          quantite: parseDecimal(row.quantity.text) ?? 0,
          unite: row.unit,
          optionnel: row.optional,
        ),
    ],
    etapes: [
      for (final row in _steps)
        RecipeStep(
          row.text.text.trim(),
          minuteur: switch (parseDecimal(row.minutes.text)) {
            final minutes? when minutes > 0 => (minutes * 60).round(),
            _ => null,
          },
        ),
    ],
  );

  Future<void> _save({required bool publish}) async {
    final recipe = _read();
    final name = _name.text.trim();
    final problems = publish
        ? publishProblems(recipe, nom: name, knownIngredients: {for (final i in widget.all) i.id})
        : draftProblems(recipe);
    setState(() => _problems = problems);
    if (problems.isNotEmpty) return;

    setState(() => _busy = true);
    try {
      final uid = ref.read(currentUidProvider);
      final session = ref.read(sessionProvider);
      // The security rules compare the signature with the profile.
      if (publish && session is SignedIn && session.profile.nom != name) {
        await ref.read(authRepositoryProvider).updateName(uid, name);
      }
      final saved = await ref
          .read(recipeRepositoryProvider)
          .save(recipe, signature: publish ? (uid: uid, nom: name) : null);
      ref.read(analyticsProvider).log(publish ? 'recette_validee' : 'recette_enregistree');
      if (!mounted) return;
      setState(() {
        _saved = saved;
        _dirty = false;
      });
      showMessage(context, publish ? 'Publiée. Elle est visible dans l’app.' : 'Brouillon enregistré.');
    } catch (error) {
      if (mounted) setState(() => _problems = [Failure.from(error).message]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _structure() async {
    final text = await showDialog<String>(context: context, builder: (_) => const _ExplanationDialog());
    if (text == null || !mounted) return;
    setState(() {
      _busy = true;
      _notices = const [];
    });
    try {
      final result = await ref.read(structureRecipeProvider)(_saved.cuisineId, text);
      if (!mounted) return;
      _change(() {
        _fill(result.recipe);
        if (result.toComplete.contains('portionsDeBase')) _servings.clear();
        if (result.toComplete.contains('temps')) _time.clear();
        _notices = result.notices;
      });
    } catch (error) {
      if (mounted) setState(() => _notices = [Failure.from(error).message]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addIngredient() async {
    final picked = await pickIngredient(
      context,
      widget.all,
      exclude: {for (final row in _ingredients) row.ingredientId},
    );
    if (picked != null && mounted) _change(() => _ingredients.add(_IngredientRow(picked.id)));
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Quitter sans enregistrer ?'),
        content: const Text('Tes derniers changements seront perdus.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Rester')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Quitter')),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    setState(() => _dirty = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.canPop() ? context.pop() : context.go('/ressource');
    });
  }

  @override
  Widget build(BuildContext context) {
    final names = {for (final i in widget.all) i.id: i.nom};
    final headline = Theme.of(context).textTheme.titleLarge;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: AbsorbPointer(
        absorbing: _busy,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: MetaPill(
                  icon: _saved.validee ? Icons.verified_outlined : Icons.edit_note,
                  tone: _saved.validee ? PillTone.good : PillTone.urgent,
                  label: _saved.validee ? 'Validée : visible dans l’app' : 'Brouillon : invisible dans l’app',
                ),
              ),
              // Only on an empty form: it must never replace what the cook already wrote.
              if (_ingredients.isEmpty && _steps.isEmpty)
                OutlinedButton.icon(
                  onPressed: _busy ? null : _structure,
                  icon: const Icon(Icons.notes),
                  label: const Text('Coller mon explication'),
                ),
              if (_busy) const LinearProgressIndicator(semanticsLabel: 'Chargement'),
              if (_notices.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(_notices.join('\n'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: const InputDecoration(labelText: 'Titre'),
                onChanged: _markDirty,
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(child: _number(_servings, 'Portions')),
                  Expanded(child: _number(_time, 'Temps (min)')),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final level in Difficulty.values)
                    ChoiceChip(
                      label: Text(level.label),
                      selected: _level == level,
                      onSelected: (_) => _change(() => _level = level),
                    ),
                ],
              ),
              Text('Équipement nécessaire', style: headline),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final f in CookingFunction.values)
                    FilterChip(
                      label: Text(capitalize(f.label)),
                      selected: _functions.contains(f.id),
                      onSelected: (on) => _change(() => on ? _functions.add(f.id) : _functions.remove(f.id)),
                    ),
                ],
              ),
              Text('Ingrédients', style: headline),
              if (_ingredients.isEmpty) const Text('Aucun ingrédient.'),
              for (final row in _ingredients) _ingredientCard(row, names[row.ingredientId]),
              OutlinedButton.icon(
                onPressed: _addIngredient,
                icon: const Icon(Icons.add),
                label: const Text('Ajouter un ingrédient'),
              ),
              Text('Étapes', style: headline),
              if (_steps.isEmpty) const Text('Aucune étape.'),
              for (final (index, row) in _steps.indexed) _stepCard(index, row),
              OutlinedButton.icon(
                onPressed: () => _change(() => _steps.add(_StepRow())),
                icon: const Icon(Icons.add),
                label: const Text('Ajouter une étape'),
              ),
              Text('Ta signature', style: headline),
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Ton nom, affiché sur la fiche'),
              ),
              if (_problems.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(_problems.join('\n'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              FilledButton(
                onPressed: _busy ? null : () => _save(publish: true),
                child: const Text('Valider et publier'),
              ),
              OutlinedButton(
                onPressed: _busy ? null : () => _save(publish: false),
                child: Text(
                  _saved.validee ? 'Enregistrer en brouillon (retire la recette de l’app)' : 'Enregistrer le brouillon',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _number(TextEditingController controller, String label) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    onChanged: _markDirty,
  );

  Widget _ingredientCard(_IngredientRow row, String? name) => Card(
    key: ObjectKey(row),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(name ?? 'Ingrédient retiré de la liste (${row.ingredientId})')),
              IconButton(
                tooltip: 'Retirer ${name ?? row.ingredientId}',
                onPressed: () => _change(() => _ingredients.remove(row)),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Row(
            spacing: 8,
            children: [
              SizedBox(
                width: 110,
                child: TextField(
                  controller: row.quantity,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Quantité'),
                  onChanged: _markDirty,
                ),
              ),
              DropdownButton<Unit>(
                value: row.unit,
                items: [for (final unit in Unit.values) DropdownMenuItem(value: unit, child: Text(unit.label))],
                onChanged: (unit) => _change(() => row.unit = unit!),
              ),
              Flexible(
                child: FilterChip(
                  label: const Text('Optionnel'),
                  selected: row.optional,
                  onSelected: (on) => _change(() => row.optional = on),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );

  Widget _stepCard(int index, _StepRow row) => Card(
    key: ObjectKey(row),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Étape ${index + 1}')),
              IconButton(
                tooltip: 'Monter l’étape ${index + 1}',
                onPressed: index == 0 ? null : () => _change(() => _steps.insert(index - 1, _steps.removeAt(index))),
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: 'Retirer l’étape ${index + 1}',
                onPressed: () => _change(() => _steps.removeAt(index)),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: TextField(
              controller: row.text,
              minLines: 2,
              maxLines: 6,
              decoration: const InputDecoration(labelText: 'Quoi faire'),
              onChanged: _markDirty,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 200,
            child: TextField(
              controller: row.minutes,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Minuteur (min)'),
              onChanged: _markDirty,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ExplanationDialog extends StatefulWidget {
  const _ExplanationDialog();

  @override
  State<_ExplanationDialog> createState() => _ExplanationDialogState();
}

class _ExplanationDialogState extends State<_ExplanationDialog> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Explique ta recette'),
    content: SizedBox(
      width: 480,
      child: TextField(
        controller: _text,
        autofocus: true,
        minLines: 6,
        maxLines: 12,
        maxLength: 8000,
        decoration: const InputDecoration(hintText: 'Comme tu la dirais à une amie. Je la mets en fiche, tu corriges.'),
        onChanged: (_) => setState(() {}),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Annuler')),
      TextButton(
        onPressed: _text.text.trim().length < 20 ? null : () => Navigator.pop(context, _text.text.trim()),
        child: const Text('Mettre en fiche'),
      ),
    ],
  );
}
