import 'package:flutter/material.dart';

import 'mark.dart';
import 'theme.dart';

/// The name of the app, never of a character in it: the screens speak plainly and say « the app » or « the AI ».
/// Provisional, chosen by Guy: « ribo » means food in Mooré. Not the final name (CLAUDE.md §9).
const appName = 'Ribo';

/// The app icon beside the wordmark, as on the phone's home screen.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 36, this.showName = true, this.color});

  final double size;
  final bool showName;

  /// Of the wordmark; the brand green by default.
  final Color? color;

  @override
  Widget build(BuildContext context) => Semantics(
    label: appName,
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: size * 0.3,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.24),
          child: CustomPaint(size: Size.square(size), painter: const MarkPainter(tile: true)),
        ),
        if (showName)
          Text(
            appName,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              color: color ?? context.palette.leaf,
              fontSize: size * 0.68,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
      ],
    ),
  );
}
