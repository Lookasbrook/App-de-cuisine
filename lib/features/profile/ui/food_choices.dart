import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../cuisine_choice/domain/cuisine.dart';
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

class _ChipsAndAction extends StatelessWidget {
  const _ChipsAndAction({required this.chips, this.action, this.onDone});

  final List<Widget> chips;
  final String? action;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 260),
        child: SingleChildScrollView(child: Wrap(spacing: 8, runSpacing: 8, children: chips)),
      ),
      if (action != null) ...[const SizedBox(height: 12), FilledButton(onPressed: onDone, child: Text(action!))],
    ],
  );
}

class CuisinePicker extends StatelessWidget {
  const CuisinePicker({
    super.key,
    required this.selected,
    required this.cuisines,
    required this.onChanged,
    this.action,
    this.onDone,
  });

  final Set<String> selected;
  final List<Cuisine> cuisines;
  final ValueChanged<Set<String>> onChanged;
  final String? action;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    if (cuisines.isEmpty) {
      return _ChipsAndAction(
        chips: [Text(context.t('Les cuisines se chargent…', 'Loading cuisines…'))],
        action: action,
        onDone: onDone,
      );
    }
    return _ChipsAndAction(
      chips: [
        for (final c in cuisines.where((c) => c.actif))
          _Choice(
            label: '${c.drapeau}  ${c.nomIn(context.lang)}',
            selected: selected.contains(c.id),
            onTap: () => onChanged(_toggle(selected, c.id)),
          ),
      ],
      action: action,
      onDone: onDone,
    );
  }
}

class AllergyPicker extends StatelessWidget {
  const AllergyPicker({super.key, required this.selected, required this.onChanged, this.action, this.onDone});

  final Set<Allergen> selected;
  final ValueChanged<Set<Allergen>> onChanged;
  final String? action;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => _ChipsAndAction(
    chips: [
      _Choice(label: context.t('Aucune', 'None'), selected: selected.isEmpty, onTap: () => onChanged(const {})),
      for (final a in Allergen.values)
        _Choice(
          label: a.labelIn(context.lang),
          selected: selected.contains(a),
          onTap: () => onChanged(_toggle(selected, a)),
        ),
    ],
    action: action == null ? null : (selected.isEmpty ? context.t('Aucune allergie', 'No allergy') : action),
    onDone: onDone,
  );
}

class DietPicker extends StatelessWidget {
  const DietPicker({super.key, required this.selected, required this.onChanged});

  final Diet selected;
  final ValueChanged<Diet> onChanged;

  @override
  Widget build(BuildContext context) => _ChipsAndAction(
    chips: [
      for (final d in Diet.values)
        _Choice(
          label: d.labelIn(context.lang),
          leading: Icon(d.icon, size: 18),
          selected: d == selected,
          onTap: () => onChanged(d),
        ),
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
  Widget build(BuildContext context) => _ChipsAndAction(
    chips: [for (final o in options) _Choice(label: label(o), selected: o == selected, onTap: () => onChosen(o))],
  );
}

String formatTime(BuildContext context, TimeOfDay time) =>
    MaterialLocalizations.of(context).formatTimeOfDay(time, alwaysUse24HourFormat: context.lang == Lang.fr);

/// Lunch, late afternoon, evening, or a time picked on the clock; null means no reminder.
class ReminderPicker extends StatelessWidget {
  const ReminderPicker({super.key, required this.onChosen});

  final ValueChanged<TimeOfDay?> onChosen;

  static const presets = [
    TimeOfDay(hour: 11, minute: 0),
    TimeOfDay(hour: 16, minute: 30),
    TimeOfDay(hour: 18, minute: 0),
  ];

  @override
  Widget build(BuildContext context) => _ChipsAndAction(
    chips: [
      for (final t in presets)
        _Choice(
          label: formatTime(context, t),
          leading: const Icon(Icons.notifications_active_outlined, size: 18),
          selected: false,
          onTap: () => onChosen(t),
        ),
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
  );
}
