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

/// The link at the end of a section title, on the same margin as the content below it.
class SectionLink extends StatelessWidget {
  const SectionLink({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: const EdgeInsets.only(left: 12),
      minimumSize: const Size(48, 48),
      alignment: AlignmentDirectional.centerEnd,
    ),
    onPressed: onPressed,
    child: Text(label),
  );
}

/// Under white words on a photo: only the bottom darkens, the dish keeps its own light.
const photoShade = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  stops: [0.4, 0.75, 1],
  colors: [Color(0x00000000), Color(0x99000000), Color(0xCC000000)],
);

/// Small piece of information next to a title: time, level, portions.
class MetaPill extends StatelessWidget {
  const MetaPill({super.key, required this.icon, required this.label, this.tone = PillTone.neutral});

  final IconData icon;
  final String label;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final (background, foreground) = switch (tone) {
      PillTone.neutral => (context.palette.sunken, context.palette.ink),
      PillTone.good => (context.palette.leafSoft, context.palette.leafDeep),
      PillTone.urgent => (context.palette.mangoSoft, context.palette.mangoInk),
      PillTone.alert => (context.palette.chiliSoft, context.palette.chili),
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
    decoration: BoxDecoration(
      color: context.palette.card,
      border: Border(top: BorderSide(color: context.palette.line)),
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

  Color tintOf(BuildContext context) => context.palette.zoneTints[index];

  Color inkOf(BuildContext context) => context.palette.zoneInks[index];
}

/// An icon at the head of a row, in its own column so that texts line up. No tinted tile behind it (DESIGN.md).
class LeadIcon extends StatelessWidget {
  const LeadIcon({super.key, required this.icon, required this.color, this.width = 28});

  final IconData icon;
  final Color color;
  final double width;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Icon(icon, color: color, size: context.iconSize(24)),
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

/// A dish or cuisine picture: an app asset, an https image, or, when there is none or it fails to load,
/// a plain surface in the app's colours so a card never shows a broken image.
class DishPhoto extends StatelessWidget {
  const DishPhoto({super.key, required this.photo, this.aspectRatio = 16 / 9, this.radius = 14, this.icon});

  final String? photo;
  final double aspectRatio;
  final double radius;

  /// Shown on the empty surface; cutlery by default.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final placeholder = ColoredBox(
      color: p.sunken,
      child: LayoutBuilder(
        builder: (context, box) => Center(
          child: Icon(
            icon ?? Icons.restaurant,
            size: (box.biggest.shortestSide * 0.3).clamp(18, 44),
            color: p.leafDeep.withValues(alpha: 0.4),
          ),
        ),
      ),
    );
    final source = photo;
    final Widget image = switch (source) {
      final s? when s.startsWith('assets/') => Image.asset(
        s,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
      ),
      final s? when s.startsWith('https://') => Image.network(
        s,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => placeholder,
        loadingBuilder: (_, child, progress) => progress == null ? child : placeholder,
      ),
      _ => placeholder,
    };
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: AspectRatio(
        aspectRatio: aspectRatio,
        child: ExcludeSemantics(child: image),
      ),
    );
  }
}
