import 'package:flutter/material.dart';

import '../../app/theme.dart';
import '../../features/ingredients/domain/ingredient.dart';

/// Heading of a block, with an optional action on the right.
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.trailing, this.padding = const EdgeInsets.fromLTRB(0, 28, 0, 10)});

  final String text;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padding,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleLarge)),
        ),
        ?trailing,
      ],
    ),
  );
}

/// Small piece of information next to a title: time, level, portions.
class MetaPill extends StatelessWidget {
  const MetaPill({super.key, required this.icon, required this.label, this.tone = PillTone.neutral});

  final IconData icon;
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      PillTone.neutral => (Palette.sunken, Palette.ink),
      PillTone.good => (Palette.leafSoft, Palette.leafDeep),
      PillTone.urgent => (Palette.mangoSoft, Palette.mangoInk),
      PillTone.alert => (const Color(0xFFF8DEDA), Palette.chili),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(14)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Icon(icon, size: context.iconSize(16), color: foreground),
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(color: foreground),
              maxLines: 3,
            ),
          ),
        ],
      ),
    );
  }
}

enum PillTone { neutral, good, urgent, alert }

/// The main action of a screen, pinned at the bottom, within thumb reach.
class BottomAction extends StatelessWidget {
  const BottomAction({super.key, required this.child, this.above});

  final Widget child;

  /// A short status shown just above the button.
  final Widget? above;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: Palette.card,
      border: Border(top: BorderSide(color: Palette.line)),
    ),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [?above, child],
        ),
      ),
    ),
  );
}

/// One look per storage zone, used wherever a zone appears.
extension ZoneLook on Zone {
  IconData get icon => switch (this) {
    Zone.fridge => Icons.kitchen_outlined,
    Zone.freezer => Icons.ac_unit,
    Zone.pantry => Icons.inventory_2_outlined,
    Zone.spices => Icons.spa_outlined,
  };

  Color get tint => switch (this) {
    Zone.fridge => const Color(0xFFDDEBF2),
    Zone.freezer => const Color(0xFFE3E6F5),
    Zone.pantry => const Color(0xFFF3E9D8),
    Zone.spices => const Color(0xFFF6E1D9),
  };

  Color get ink => switch (this) {
    Zone.fridge => const Color(0xFF1F4E66),
    Zone.freezer => const Color(0xFF33407A),
    Zone.pantry => const Color(0xFF6B4A12),
    Zone.spices => const Color(0xFF7D3420),
  };
}

/// A rounded square holding an icon, tinted by its context.
class IconBadge extends StatelessWidget {
  const IconBadge({super.key, required this.icon, required this.background, required this.foreground, this.size = 44});

  final IconData icon;
  final Color background;
  final Color foreground;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(size * 0.3)),
    child: Icon(icon, color: foreground, size: size * 0.5),
  );
}

String capitalize(String text) => text.isEmpty ? text : text[0].toUpperCase() + text.substring(1);

/// Icons that carry meaning grow with the text-size setting (Apple: typography › Supporting Dynamic Type).
extension ScaledIconSize on BuildContext {
  double iconSize(double base) => MediaQuery.textScalerOf(this).scale(base).clamp(base, base * 1.8);
}

/// Scales the default icon sizes of icons and buttons app-wide with the text-size setting.
class ScaledIcons extends StatelessWidget {
  const ScaledIcons({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final factor = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.8);
    if (factor == 1.0) return child;
    ButtonStyle? scaled(ButtonStyle? style) =>
        (style ?? const ButtonStyle()).copyWith(iconSize: WidgetStatePropertyAll(20 * factor));
    return Theme(
      data: theme.copyWith(
        iconTheme: theme.iconTheme.copyWith(size: 24 * factor),
        filledButtonTheme: FilledButtonThemeData(style: scaled(theme.filledButtonTheme.style)),
        outlinedButtonTheme: OutlinedButtonThemeData(style: scaled(theme.outlinedButtonTheme.style)),
        textButtonTheme: TextButtonThemeData(style: scaled(theme.textButtonTheme.style)),
      ),
      child: child,
    );
  }
}
