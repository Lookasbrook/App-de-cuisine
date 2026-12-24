import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/analytics/analytics.dart';
import '../../../../core/failure.dart';
import '../../../../core/widgets/ui.dart';
import '../../../../core/widgets/async_view.dart';
import '../../../../core/widgets/recording.dart';
import '../../../admin/data/contribution_repository.dart';
import '../../../auth/auth_providers.dart';
import '../../../auth/domain/session.dart';
import '../../../ingredients/data/ingredient_repository.dart';
import '../../../ingredients/domain/ingredient.dart';
import '../../../ingredients/ui/ingredient_picker.dart';
import '../../../recipe/data/recipe_repository.dart';
import '../../../recipe/domain/recipe.dart';
import '../domain/recipe_checks.dart';
import '../../sent.dart';
import '../structuring.dart';
import '../../../../core/screen_awake.dart';
import '../../../../core/voice.dart';
import '../../../../core/voice_recorder.dart';
import '../../../../app/l10n/lang.dart';

/// Loads the recipe once: the form must not change under the cook's fingers.
final _initialRecipeProvider = FutureProvider.autoDispose.family<Recipe?, String>(
  (ref, id) => ref.watch(recipeRepositoryProvider).watch(id).first,
);

class RecipeEditorScreen extends ConsumerWidget {
  const RecipeEditorScreen({super.key, this.recipeId, this.cuisineId, this.startByVoice = false});

  /// Null to create a recipe in [cuisineId].
  final String? recipeId;
  final String? cuisineId;

  /// Opens on the microphone, when there is nothing written yet.
  final bool startByVoice;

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
            startByVoice: startByVoice,
          ),
        ),
      );
    }
    return _Shell(
      child: AsyncView(
        value: ref.watch(_initialRecipeProvider(id)),
        onRetry: () => ref.invalidate(_initialRecipeProvider(id)),
        builder: (recipe) => recipe == null
            ? MessageView(icon: Icons.search_off, message: context.t('Recette introuvable.', 'Recipe not found.'))
            : AsyncView(
                value: ingredients,
                onRetry: () => ref.invalidate(ingredientsProvider),
                builder: (all) => _EditorForm(initial: recipe, all: all, startByVoice: startByVoice),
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
    appBar: AppBar(title: Text(context.t('Ma recette', 'My recipe'))),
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
  _StepRow({String text = '', int? seconds, this.english})
    : original = text.trim(),
      text = TextEditingController(text: text),
      minutes = TextEditingController(text: seconds == null ? '' : formatDecimal(seconds / 60));

  /// The English version goes with this exact French text: once a cook rewrites the step, it no longer counts.
  final String original;
  final String? english;
  final TextEditingController text;
  final TextEditingController minutes;
}

/// What the cook does with the form. Submitting saves a draft, then asks the admin to publish it.
enum _SaveAs { draft, submit, publish }

class _EditorForm extends ConsumerStatefulWidget {
  const _EditorForm({required this.initial, required this.all, required this.startByVoice});

  final Recipe initial;
  final List<Ingredient> all;
  final bool startByVoice;

  @override
  ConsumerState<_EditorForm> createState() => _EditorFormState();
}

class _EditorFormState extends ConsumerState<_EditorForm> {
  late Recipe _saved = widget.initial;
  final _title = TextEditingController();
  final _servings = TextEditingController();
  final _time = TextEditingController();
  final _name = TextEditingController();
  final _tip = TextEditingController();
  final _ingredients = <_IngredientRow>[];
  final _steps = <_StepRow>[];
  final _functions = <String>{};
  Difficulty _level = Difficulty.easy;
  bool _dirty = false;
  bool _busy = false;
  List<String> _problems = const [];
  List<String> _advised = const [];

  /// Kept if the network fails: nobody tells a recipe twice.
  String _told = '';

  /// What the AI could not fill in: shown at the top, where the cook starts reading.
  List<String> _notices = const [];

  @override
  void initState() {
    super.initState();
    final session = ref.read(sessionProvider);
    if (session is SignedIn) _name.text = session.profile.nom;
    _fill(widget.initial);
    if (widget.startByVoice && _untold) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _structure();
      });
    }
  }

  /// Only on an empty form: an explanation must never replace what the cook already wrote.
  bool get _untold => _ingredients.isEmpty && _steps.isEmpty;

  void _fill(Recipe recipe) {
    _title.text = recipe.titre;
    _servings.text = '${recipe.portionsDeBase}';
    _time.text = '${recipe.temps}';
    _level = recipe.niveau;
    _tip.text = recipe.astuce ?? '';
    _functions
      ..clear()
      ..addAll(recipe.fonctionsRequises);
    _ingredients.addAll([
      for (final i in recipe.ingredients)
        _IngredientRow(i.ingredientId, quantity: i.quantite, unit: i.unite, optional: i.optionnel),
    ]);
    _steps.addAll([for (final e in recipe.etapes) _StepRow(text: e.texte, seconds: e.minuteur, english: e.texteEn)]);
  }

  @override
  void dispose() {
    for (final c in [_title, _servings, _time, _name, _tip]) {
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
    // The editor rewrites the whole document: what it does not show must be carried over.
    photo: _saved.photo,
    description: _saved.description,
    descriptionEn: _saved.descriptionEn,
    titreEn: _title.text.trim() == _saved.titre.trim() ? _saved.titreEn : null,
    astuce: _tip.text.trim().isEmpty ? null : _tip.text.trim(),
    astuceEn: _tip.text.trim() == (_saved.astuce ?? '').trim() ? _saved.astuceEn : null,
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
          texteEn: row.text.text.trim() == row.original ? row.english : null,
          minuteur: switch (parseDecimal(row.minutes.text)) {
            final minutes? when minutes > 0 => (minutes * 60).round(),
            _ => null,
          },
        ),
    ],
  );

  Future<void> _save(_SaveAs action) async {
    final publish = action == _SaveAs.publish;
    final submit = action == _SaveAs.submit;
    final recipe = _read();
    final name = _name.text.trim();
    final problems = action == _SaveAs.draft
        ? draftProblems(recipe, context.lang)
        : publishProblems(
            recipe,
            // A submitted recipe is signed by the admin who approves it: the cook's name is not asked for.
            nom: submit ? 'admin' : name,
            knownIngredients: {for (final i in widget.all) i.id},
            lang: context.lang,
          );
    final doubts = action != _SaveAs.draft && problems.isEmpty ? publishAdvice(recipe, context.lang) : const <String>[];
    // Said once: the cook knows better, and the second press publishes.
    if (doubts.isNotEmpty && !listEquals(doubts, _advised)) {
      return setState(() {
        _advised = doubts;
        _problems = [
          ...doubts,
          submit
              ? context.t('Corrige, ou touche encore « Envoyer ma recette ».', 'Fix it, or tap “Send my recipe” again.')
              : context.t(
                  'Corrige, ou touche encore « Valider et publier ».',
                  'Fix it, or tap “Check and publish” again.',
                ),
        ];
      });
    }
    setState(() => _problems = problems);
    if (problems.isNotEmpty) return;

    setState(() => _busy = true);
    // Read before the first wait: the cook may leave the screen meanwhile.
    final uid = ref.read(currentUidProvider);
    final session = ref.read(sessionProvider);
    final recipes = ref.read(recipeRepositoryProvider);
    final accounts = ref.read(authRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final contributions = ref.read(contributionRepositoryProvider);
    // Already saved as it is: another version would only discard the notes written for this one.
    final asSaved = submit && !_dirty && _saved.id.isNotEmpty && !_saved.validee;
    try {
      // The security rules compare the signature with the profile.
      if (publish && session is SignedIn && session.profile.nom != name) {
        await accounts.updateName(uid, name);
      }
      var saved = _saved;
      if (!asSaved) {
        saved = await recipes.save(recipe, signature: publish ? (uid: uid, nom: name) : null);
        analytics.log(publish ? 'recette_validee' : 'recette_enregistree');
        // Before the request below: if that one fails, the draft is saved all the same.
        if (mounted) {
          setState(() {
            _saved = saved;
            _dirty = false;
          });
        }
      }
      if (submit) {
        await contributions.submitRecipe(saved.id);
        analytics.log('recette_soumise');
      }
      if (!mounted) return;
      if (submit) {
        setState(() => _busy = false);
        await showSentDialog(context);
        // The recipe now waits at the top of the Studio.
        if (mounted) context.go('/ressource');
        return;
      }
      showMessage(
        context,
        publish
            ? context.t('Publiée. Elle est visible dans l’app.', 'Published. It now shows in the app.')
            : context.t('C’est gardé. Tu peux continuer plus tard.', 'Saved. You can carry on later.'),
      );
    } catch (error) {
      if (mounted) setState(() => _problems = [failureText(context, error)]);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _structure() async {
    final text = await showDialog<String>(
      context: context,
      // A tap beside the dialog must not throw away fifteen minutes of voice.
      barrierDismissible: false,
      builder: (_) => _ExplanationDialog(initial: _told),
    );
    if (text == null || !mounted) return;
    setState(() {
      _told = text;
      _busy = true;
      _notices = const [];
    });
    try {
      final result = await ref.read(structureRecipeProvider)(_saved.cuisineId, text);
      if (!mounted) return;
      _change(() {
        // What the cook already typed wins over what the AI understood.
        final (title, tip) = (_title.text, _tip.text);
        _fill(result.recipe);
        if (title.trim().isNotEmpty) _title.text = title;
        if (tip.trim().isNotEmpty) _tip.text = tip;
        if (result.toComplete.contains('portionsDeBase')) _servings.clear();
        if (result.toComplete.contains('temps')) _time.clear();
        _notices = result.notices(context.lang);
      });
    } catch (error) {
      if (mounted) setState(() => _notices = [failureText(context, error)]);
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
        title: Text(context.t('Quitter sans enregistrer ?', 'Leave without saving?')),
        content: Text(context.t('Tes derniers changements seront perdus.', 'Your latest changes will be lost.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(context.t('Rester', 'Stay'))),
          TextButton(onPressed: () => Navigator.pop(context, true), child: Text(context.t('Quitter', 'Leave'))),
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
    final names = {for (final i in widget.all) i.id: i.nomIn(context.lang)};
    final headline = Theme.of(context).textTheme.titleLarge;
    final session = ref.watch(sessionProvider);
    final admin = session is SignedIn && session.profile.roles.admin;
    final publishLabel = Text(context.t('Valider et publier', 'Check and publish'));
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
                  label: _saved.validee
                      ? context.t('Visible dans l’app', 'Shown in the app')
                      : context.t('Pas encore visible dans l’app', 'Not shown in the app yet'),
                ),
              ),
              if (_untold)
                FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 64)),
                  onPressed: _busy ? null : _structure,
                  icon: const Icon(Icons.mic),
                  label: Text(context.t('Raconter ma recette (à la voix)', 'Tell my recipe (by voice)')),
                ),
              if (_busy) LinearProgressIndicator(semanticsLabel: context.t('Chargement', 'Loading')),
              if (_notices.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(_notices.join('\n'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              TextField(
                controller: _title,
                maxLength: 120,
                decoration: InputDecoration(labelText: context.t('Titre', 'Title')),
                onChanged: _markDirty,
              ),
              Row(
                spacing: 12,
                children: [
                  Expanded(child: _number(_servings, context.t('Portions', 'Servings'))),
                  Expanded(child: _number(_time, context.t('Temps (min)', 'Time (min)'))),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  for (final level in Difficulty.values)
                    ChoiceChip(
                      label: Text(level.labelIn(context.lang)),
                      selected: _level == level,
                      onSelected: (_) => _change(() => _level = level),
                    ),
                ],
              ),
              Text(context.t('Équipement nécessaire', 'Equipment needed'), style: headline),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (final f in CookingFunction.values)
                    FilterChip(
                      label: Text(capitalize(context.t(f.label, f.labelEn))),
                      selected: _functions.contains(f.id),
                      onSelected: (on) => _change(() => on ? _functions.add(f.id) : _functions.remove(f.id)),
                    ),
                ],
              ),
              Text(context.t('Ingrédients', 'Ingredients'), style: headline),
              if (_ingredients.isEmpty) Text(context.t('Aucun ingrédient.', 'No ingredients.')),
              for (final row in _ingredients) _ingredientCard(row, names[row.ingredientId]),
              OutlinedButton.icon(
                onPressed: _addIngredient,
                icon: const Icon(Icons.add),
                label: Text(context.t('Ajouter un ingrédient', 'Add an ingredient')),
              ),
              Text(context.t('Étapes', 'Steps'), style: headline),
              if (_steps.isEmpty) Text(context.t('Aucune étape.', 'No steps.')),
              for (final (index, row) in _steps.indexed) _stepCard(index, row),
              OutlinedButton.icon(
                onPressed: () => _change(() => _steps.add(_StepRow())),
                icon: const Icon(Icons.add),
                label: Text(context.t('Ajouter une étape', 'Add a step')),
              ),
              TextField(
                controller: _tip,
                maxLength: 400,
                minLines: 2,
                maxLines: 5,
                decoration: InputDecoration(
                  labelText: context.t('Bon à savoir (facultatif)', 'Good to know (optional)'),
                  helperText: context.t(
                    'Ce qui se prépare à l’avance, combien de temps ça se garde.',
                    'What can be made ahead, how long it keeps.',
                  ),
                  helperMaxLines: 2,
                ),
                onChanged: _markDirty,
              ),
              Text(context.t('Ta signature', 'Your signature'), style: headline),
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: context.t('Ton nom, affiché sur la fiche', 'Your name, shown on the recipe'),
                ),
              ),
              if (_problems.isNotEmpty)
                Semantics(
                  liveRegion: true,
                  child: Text(_problems.join('\n'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ),
              if (admin)
                FilledButton(onPressed: _busy ? null : () => _save(_SaveAs.publish), child: publishLabel)
              else ...[
                FilledButton.icon(
                  onPressed: _busy ? null : () => _save(_SaveAs.submit),
                  icon: const Icon(Icons.send_outlined),
                  label: Text(
                    _saved.validee
                        ? context.t(
                            'Envoyer ma recette (elle quitte l’app le temps de la vérifier)',
                            'Send my recipe (it leaves the app while we check it)',
                          )
                        : context.t('Envoyer ma recette', 'Send my recipe'),
                    textAlign: TextAlign.center,
                  ),
                ),
                OutlinedButton(onPressed: _busy ? null : () => _save(_SaveAs.publish), child: publishLabel),
              ],
              OutlinedButton(
                onPressed: _busy ? null : () => _save(_SaveAs.draft),
                child: Text(
                  _saved.validee
                      ? context.t(
                          'Garder pour plus tard (retire la recette de l’app)',
                          'Keep for later (removes the recipe from the app)',
                        )
                      : context.t('Garder pour plus tard', 'Keep for later'),
                  textAlign: TextAlign.center,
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
              Expanded(
                child: Text(
                  name ??
                      context.t(
                        'Ingrédient retiré de la liste (${row.ingredientId})',
                        'Ingredient no longer on the list (${row.ingredientId})',
                      ),
                ),
              ),
              IconButton(
                tooltip: context.t('Retirer ${name ?? row.ingredientId}', 'Remove ${name ?? row.ingredientId}'),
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
                  decoration: InputDecoration(labelText: context.t('Quantité', 'Quantity')),
                  onChanged: _markDirty,
                ),
              ),
              DropdownButton<Unit>(
                value: row.unit,
                items: [
                  for (final unit in Unit.values)
                    DropdownMenuItem(value: unit, child: Text(unit.labelIn(context.lang))),
                ],
                onChanged: (unit) => _change(() => row.unit = unit!),
              ),
              Flexible(
                child: FilterChip(
                  label: Text(context.t('Optionnel', 'Optional')),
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
              Expanded(child: Text(context.t('Étape ${index + 1}', 'Step ${index + 1}'))),
              IconButton(
                tooltip: context.t('Monter l’étape ${index + 1}', 'Move step ${index + 1} up'),
                onPressed: index == 0 ? null : () => _change(() => _steps.insert(index - 1, _steps.removeAt(index))),
                icon: const Icon(Icons.arrow_upward),
              ),
              IconButton(
                tooltip: context.t('Retirer l’étape ${index + 1}', 'Remove step ${index + 1}'),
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
              decoration: InputDecoration(labelText: context.t('Quoi faire', 'What to do')),
              onChanged: _markDirty,
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: 200,
            child: TextField(
              controller: row.minutes,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(labelText: context.t('Minuteur (min)', 'Timer (min)')),
              onChanged: _markDirty,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ExplanationDialog extends ConsumerStatefulWidget {
  const _ExplanationDialog({required this.initial});

  final String initial;

  @override
  ConsumerState<_ExplanationDialog> createState() => _ExplanationDialogState();
}

class _ExplanationDialogState extends ConsumerState<_ExplanationDialog> {
  /// What `structurerRecette` accepts: about fifteen minutes of speech.
  static const _maxText = 15000;

  late final _text = TextEditingController(text: widget.initial);
  late final VoiceRecorder _recorder;
  String? _micError;

  @override
  void initState() {
    super.initState();
    _recorder = VoiceRecorder(
      dictation: ref.read(dictationProvider),
      awake: ref.read(screenAwakeProvider),
      text: _text,
      maxLength: _maxText,
    );
  }

  @override
  void dispose() {
    _recorder.dispose();
    _text.dispose();
    super.dispose();
  }

  Future<void> _dictate() async {
    if (_recorder.recording) return _recorder.stop();
    setState(() => _micError = null);
    ref.read(analyticsProvider).log('recette_dictee');
    final started = await _recorder.start(context.lang);
    if (!started && mounted) {
      setState(
        () => _micError = context.t(
          'Le micro n’est pas disponible. Autorise-le dans les réglages, ou écris ton explication.',
          'The microphone isn’t available. Allow it in Settings, or type your explanation.',
        ),
      );
    }
  }

  Future<void> _send() async {
    // The last words arrive while it stops.
    await _recorder.stop();
    if (mounted) Navigator.pop(context, _text.text.trim());
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([_text, _recorder]),
    builder: (context, _) {
      final recording = _recorder.recording;
      return AlertDialog(
        // Large text and the keyboard leave little room.
        scrollable: true,
        title: Text(context.t('Raconte ta recette', 'Tell your recipe')),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                context.t(
                  'Comme à une amie : ce que tu mets, ce que tu fais, dans l’ordre. Prends ton temps, tu as 15 minutes. Tu pourras tout corriger après.',
                  'As you would tell a friend: what goes in, what you do, in order. Take your time, you have 15 minutes. You can correct everything afterwards.',
                ),
                style: Theme.of(context).textTheme.bodyLarge,
              ),
              BigMicButton(recording: recording, onPressed: _dictate),
              if (recording) Center(child: RecordingTimer(elapsed: _recorder.elapsed)),
              if (_recorder.notice case final notice?) RecordingNoticeText(notice),
              if (_micError case final error?)
                Text(error, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              // No keyboard until asked for: the voice comes first.
              TextField(
                controller: _text,
                // While the voice writes, typing would be overwritten by the next words.
                readOnly: recording,
                minLines: 3,
                maxLines: 10,
                maxLength: _maxText,
                decoration: InputDecoration(
                  hintText: context.t('Tu peux aussi l’écrire ici.', 'You can also type it here.'),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.t('Annuler', 'Cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
            onPressed: _text.text.trim().length < 20 ? null : _send,
            child: Text(context.t('Préparer ma recette', 'Prepare my recipe')),
          ),
        ],
      );
    },
  );
}
