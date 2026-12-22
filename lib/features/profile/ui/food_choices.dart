import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/json.dart';
import '../../../core/widgets/pressable.dart';
import '../../../core/widgets/ui.dart';
import '../../cuisine_choice/domain/cuisine.dart';
import '../../ingredients/data/ingredient_repository.dart';
import '../../ingredients/ui/ingredient_image.dart';
import '../domain/food_profile.dart';

/// Tactile choices shared by the welcome conversation and the profile screen.

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.selected, required this.onTap, this.leading});

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return FilterChip(
      label: Text(label),
      avatar: leading,
      selected: selected,
      showCheckmark: leading == null,
      onSelected: (_) => onTap(),
      selectedColor: p.leafSoft,
      side: BorderSide(color: selected ? p.leaf : p.line),
      labelStyle: TextStyle(
        color: selected ? p.leafDeep : p.ink,
        fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
      ),
      materialTapTargetSize: MaterialTapTargetSize.padded,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    );
  }
}

Set<T> _toggle<T>(Set<T> set, T value) => set.contains(value) ? ({...set}..remove(value)) : {...set, value};

/// A picture to tap, with its name. Selected: ringed in green with a check, or struck out when it means « not this ».
class PictureTile extends StatelessWidget {
  const PictureTile({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.ingredient,
    this.icon = Icons.restaurant,
    this.refused = false,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// Id of an ingredient that ships an image; [icon] stands in without it.
  final String? ingredient;
  final IconData icon;

  /// The choice means « I don’t eat this ».
  final bool refused;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (ring, tint, ink) = refused ? (p.chili, p.chiliSoft, p.chili) : (p.leaf, p.leafSoft, p.leafDeep);
    final duration = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180);
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        child: AnimatedContainer(
          duration: duration,
          decoration: BoxDecoration(
            color: selected ? tint : p.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? ring : p.line, width: selected ? 2 : 1.5),
          ),
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 8,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(color: p.sunken, shape: BoxShape.circle),
                          child: ingredient == null
                              ? Icon(icon, size: 28, color: selected ? ink : p.leaf)
                              : Image.asset(
                                  'assets/ingredients/$ingredient.webp',
                                  fit: BoxFit.cover,
                                  cacheWidth: 190,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) => Icon(icon, size: 28, color: selected ? ink : p.leaf),
                                ),
                        ),
                        PositionedDirectional(
                          top: -4,
                          end: -6,
                          child: AnimatedScale(
                            duration: duration,
                            curve: Curves.easeOutBack,
                            scale: selected ? 1 : 0,
                            child: Container(
                              width: 26,
                              height: 26,
                              decoration: BoxDecoration(
                                color: ring,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.card, width: 2),
                              ),
                              child: Icon(refused ? Icons.close : Icons.check, size: 15, color: Colors.white),
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      label,
                      textAlign: TextAlign.center,
                      maxLines: 3,
                      style: Theme.of(context).textTheme.labelMedium?.copyWith(color: selected ? ink : p.ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tiles of one width, three to a row, two when the text is much larger.
class TileGrid extends StatelessWidget {
  const TileGrid({super.key, required this.children, this.columns = 3});

  final List<Widget> children;
  final int columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = MediaQuery.textScalerOf(context).scale(1) > 1.4 ? math.max(1, columns - 1) : columns;
      final width = (box.maxWidth - 10 * (n - 1)) / n;
      return Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 10,
        children: [
          // One height per row, however long the names.
          for (var i = 0; i < children.length; i += n)
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [for (final c in children.skip(i).take(n)) SizedBox(width: width.floorToDouble(), child: c)],
              ),
            ),
        ],
      );
    },
  );
}

/// One answer among a few, in words: a name, a line, a check.
class AnswerCard extends StatelessWidget {
  const AnswerCard({
    super.key,
    required this.icon,
    required this.title,
    required this.line,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String line;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      child: Pressable(
        child: AnimatedContainer(
          duration: Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 180),
          decoration: BoxDecoration(
            color: selected ? p.leafSoft : p.card,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? p.leaf : p.line, width: selected ? 2 : 1.5),
          ),
          child: Material(
            type: MaterialType.transparency,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                onTap();
              },
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  spacing: 14,
                  children: [
                    IconBadge(
                      icon: icon,
                      background: selected ? p.leaf : p.sunken,
                      foreground: selected ? p.onLeaf : p.leaf,
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(title, style: theme.textTheme.titleMedium),
                          Text(line, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    Icon(selected ? Icons.check_circle : Icons.circle_outlined, color: selected ? p.leaf : p.control),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CuisinePicker extends StatelessWidget {
  const CuisinePicker({super.key, required this.selected, required this.cuisines, required this.onChanged});

  final Set<String> selected;
  final List<Cuisine> cuisines;
  final ValueChanged<Set<String>> onChanged;

  @override
  Widget build(BuildContext context) {
    if (cuisines.isEmpty) return Text(context.t('Les cuisines se chargent…', 'Loading cuisines…'));
    return TileGrid(
      columns: 2,
      children: [
        for (final c in cuisines.where((c) => c.actif))
          _CountryTile(cuisine: c, selected: selected.contains(c.id), onTap: () => onChanged(_toggle(selected, c.id))),
      ],
    );
  }
}

/// A country by its dish, not by its flag alone.
class _CountryTile extends StatelessWidget {
  const _CountryTile({required this.cuisine, required this.selected, required this.onTap});

  final Cuisine cuisine;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final duration = Duration(milliseconds: MediaQuery.disableAnimationsOf(context) ? 0 : 200);
    return Semantics(
      button: true,
      selected: selected,
      child: Pressable(
        child: AnimatedContainer(
          duration: duration,
          height: 118,
          padding: EdgeInsets.all(selected ? 4 : 0),
          decoration: BoxDecoration(color: selected ? p.leaf : p.line, borderRadius: BorderRadius.circular(20)),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(selected ? 16 : 20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                DishPhoto(photo: cuisine.photo, flag: cuisine.drapeau, aspectRatio: 3 / 2, radius: 0),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: [0.3, 1],
                      colors: [Color(0x00000000), Color(0xC7000000)],
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: 12,
                  end: 8,
                  bottom: 10,
                  child: Row(
                    spacing: 7,
                    children: [
                      ExcludeSemantics(child: Text(cuisine.drapeau, style: const TextStyle(fontSize: 18))),
                      Expanded(
                        child: Text(
                          cuisine.nomIn(context.lang),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.1),
                        ),
                      ),
                    ],
                  ),
                ),
                PositionedDirectional(
                  top: 8,
                  end: 8,
                  child: AnimatedScale(
                    scale: selected ? 1 : 0,
                    duration: duration,
                    curve: Curves.easeOutBack,
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: p.leaf,
                      child: Icon(Icons.favorite, size: 14, color: p.onLeaf),
                    ),
                  ),
                ),
                Material(
                  type: MaterialType.transparency,
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      onTap();
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The food each allergen is best recognised by.
const _allergenPicture = {
  Allergen.peanuts: 'arachides',
  Allergen.milk: 'lait',
  Allergen.eggs: 'oeuf',
  Allergen.fish: 'poisson_entier',
  Allergen.shellfish: 'crevettes',
  Allergen.soy: 'boisson_soya',
  Allergen.wheat: 'farine_ble',
};

class AllergyPicker extends StatelessWidget {
  const AllergyPicker({super.key, required this.selected, required this.onChanged});

  final Set<Allergen> selected;
  final ValueChanged<Set<Allergen>> onChanged;

  @override
  Widget build(BuildContext context) => TileGrid(
    children: [
      for (final a in Allergen.values)
        PictureTile(
          label: a.labelIn(context.lang),
          ingredient: _allergenPicture[a],
          icon: switch (a) {
            Allergen.treeNuts => Icons.forest_outlined,
            Allergen.sesame => Icons.grain,
            Allergen.mustard => Icons.local_florist_outlined,
            _ => Icons.wine_bar_outlined,
          },
          refused: true,
          selected: selected.contains(a),
          onTap: () => onChanged(_toggle(selected, a)),
        ),
    ],
  );
}

class DietPicker extends StatelessWidget {
  const DietPicker({super.key, required this.selected, required this.onChanged});

  final Diet selected;
  final ValueChanged<Diet> onChanged;

  @override
  Widget build(BuildContext context) => TileGrid(
    columns: 2,
    children: [
      for (final d in Diet.values)
        PictureTile(label: d.labelIn(context.lang), icon: d.icon, selected: d == selected, onTap: () => onChanged(d)),
    ],
  );
}

class ChoiceRow<T> extends StatelessWidget {
  const ChoiceRow({super.key, required this.options, required this.label, required this.onChosen, this.selected});

  final List<T> options;
  final String Function(T) label;
  final ValueChanged<T> onChosen;
  final T? selected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [for (final o in options) _Choice(label: label(o), selected: o == selected, onTap: () => onChosen(o))],
  );
}

String formatTime(BuildContext context, TimeOfDay time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(time, alwaysUse24HourFormat: context.lang == Lang.fr);

/// Lunch, late afternoon, evening, or a time picked on the clock; null means no reminder.
class ReminderPicker extends StatelessWidget {
  const ReminderPicker({super.key, required this.onChosen});

  final ValueChanged<TimeOfDay?> onChosen;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      for (final (hour, minute, icon, line) in [
        (11, 0, Icons.wb_sunny_outlined, context.t('Pour le repas de midi.', 'For lunch.')),
        (
          16,
          30,
          Icons.shopping_basket_outlined,
          context.t('À temps pour passer au magasin.', 'In time to stop by the store.'),
        ),
        (18, 0, Icons.nightlight_outlined, context.t('Juste avant de cuisiner.', 'Right before cooking.')),
      ])
        AnswerCard(
          icon: icon,
          title: formatTime(context, TimeOfDay(hour: hour, minute: minute)),
          line: line,
          selected: false,
          onTap: () => onChosen(TimeOfDay(hour: hour, minute: minute)),
        ),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          _Choice(
            label: context.t('Autre heure', 'Other time'),
            leading: const Icon(Icons.schedule, size: 18),
            selected: false,
            onTap: () async {
              final picked = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 17, minute: 0));
              if (picked != null) onChosen(picked);
            },
          ),
          _Choice(label: context.t('Non merci', 'No thanks'), selected: false, onTap: () => onChosen(null)),
        ],
      ),
    ],
  );
}

/// Ingredients the person does not eat, whatever the reason: the usual suspects, or any other by name.
class ExclusionPicker extends ConsumerStatefulWidget {
  const ExclusionPicker({super.key, required this.selected, required this.onChanged});

  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  static const usual = [
    'champignon', 'coriandre', 'olives_vertes', 'aubergine', 'gombo', 'piment_frais', 'poisson_seche', //
    'brocoli', 'epinard', 'avocat', 'celeri', 'tofu', 'lait_coco', 'agneau_ragout',
  ];

  @override
  ConsumerState<ExclusionPicker> createState() => _ExclusionPickerState();
}

class _ExclusionPickerState extends ConsumerState<ExclusionPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(ingredientsByIdProvider).value ?? const {};
    final query = fold(_query.trim());
    final ids = query.isEmpty
        ? {...widget.selected, ...ExclusionPicker.usual}.where(all.containsKey)
        : all.values
              .where((i) => [i.nom, i.nomEn ?? '', ...i.synonymes].any((n) => fold(n).contains(query)))
              .map((i) => i.id)
              .take(12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: 12,
      children: [
        TextField(
          onChanged: (text) => setState(() => _query = text),
          textInputAction: TextInputAction.search,
          autofillHints: null,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            hintText: context.t('Chercher un ingrédient', 'Search an ingredient'),
          ),
        ),
        if (query.isNotEmpty && ids.isEmpty)
          Text(context.t('Aucun ingrédient de ce nom.', 'No ingredient by that name.')),
        TileGrid(
          children: [
            for (final id in ids)
              PictureTile(
                label: all[id]!.nomIn(context.lang),
                ingredient: ref.watch(ingredientImagesProvider).contains(id) ? id : null,
                refused: true,
                selected: widget.selected.contains(id),
                onTap: () => widget.onChanged(_toggle(widget.selected, id)),
              ),
          ],
        ),
      ],
    );
  }
}

class GoalPicker extends StatelessWidget {
  const GoalPicker({super.key, required this.onChanged, this.selected});

  final Goal? selected;
  final ValueChanged<Goal> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    spacing: 10,
    children: [
      for (final goal in Goal.values)
        AnswerCard(
          icon: goal == Goal.muscle ? Icons.fitness_center : Icons.spa_outlined,
          title: goal.labelIn(context.lang),
          line: goal.lineIn(context.lang),
          selected: goal == selected,
          onTap: () => onChanged(goal),
        ),
    ],
  );
}
