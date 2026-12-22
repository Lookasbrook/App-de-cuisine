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

/// A dish or cuisine picture: an app asset, an https image, or, when there is none or it fails to load,
/// a drawn placeholder in the app's colors so a card never shows a broken image.
class DishPhoto extends StatelessWidget {
  const DishPhoto({super.key, required this.photo, this.aspectRatio = 16 / 9, this.radius = 16, this.icon, this.flag});

  final String? photo;
  final double aspectRatio;
  final double radius;

  /// Shown on the placeholder; a plate by default.
  final IconData? icon;

  /// The cuisine's flag, drawn on the placeholder when there is no photo yet.
  final String? flag;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final flagText = flag;
    final placeholder = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [p.leafSoft, p.mangoSoft],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final side = box.biggest.shortestSide;
          final hasFlag = flagText != null && flagText.isNotEmpty && side >= 40;
          if (!hasFlag) {
            return Center(
              child: Icon(
                icon ?? Icons.restaurant,
                size: (side * 0.42).clamp(18, 64),
                color: p.leafDeep.withValues(alpha: 0.55),
              ),
            );
          }
          // An empty plate waiting for its dish, with the country in the middle.
          final plate = (side * 0.62).clamp(28.0, 150.0);
          return Center(
            child: Container(
              width: plate,
              height: plate,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: p.card,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Color(0x1F000000), blurRadius: 16, offset: Offset(0, 6))],
              ),
              child: Container(
                width: plate * 0.68,
                height: plate * 0.68,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: p.line, width: 1.5),
                ),
                child: Text(flagText, style: TextStyle(fontSize: plate * 0.3, height: 1)),
              ),
            ),
          );
        },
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
