import 'package:flutter/material.dart';

import 'theme.dart';

/// Provisional name chosen by Guy: « ribo » means food in Mooré. Not the final name (CLAUDE.md §9).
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
          child: Image.asset(
            'assets/brand/ribo-mark.png',
            width: size,
            height: size,
            cacheWidth: (size * 3).round(),
            errorBuilder: (_, _, _) => SizedBox.square(
              dimension: size,
              child: ColoredBox(color: context.palette.leaf),
            ),
          ),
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
