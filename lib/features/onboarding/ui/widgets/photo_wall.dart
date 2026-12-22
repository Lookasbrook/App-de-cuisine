import 'package:flutter/material.dart';

/// Dishes of the catalogue in three columns that drift slowly, the middle one the other way. Drifts once, then rests;
/// still with less motion. Dishes only, never people.
class PhotoWall extends StatefulWidget {
  const PhotoWall({super.key, required this.fade});

  /// The colour of the page, into which the wall melts at the bottom.
  final Color fade;

  @override
  State<PhotoWall> createState() => _PhotoWallState();
}

class _PhotoWallState extends State<PhotoWall> with SingleTickerProviderStateMixin {
  static const _columns = [
    ['pho-bo', 'crepes', 'thieboudienne', 'tacos-poulet', 'zaalouk'],
    ['pizza-margherita', 'poutine', 'poulet-dg', 'biryani', 'taboule'],
    ['bun-cha', 'tourtiere', 'yassa-poulet', 'couscous-legumes', 'guacamole'],
  ];

  late final AnimationController _drift = AnimationController(vsync: this, duration: const Duration(seconds: 24));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (!MediaQuery.disableAnimationsOf(context)) _drift.forward();
  }

  @override
  void dispose() {
    _drift.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 10.0;
      final side = (box.maxWidth - gap * 2) / 3;
      final tall = side * 1.28;
      final whole = _columns.first.length * (tall + gap);
      final room = (whole - box.maxHeight).clamp(0.0, tall * 1.6);
      final drift = CurvedAnimation(parent: _drift, curve: Curves.easeOutSine);
      final pixels = (tall * MediaQuery.devicePixelRatioOf(context)).round();
      return ClipRect(
        child: Stack(
          children: [
            for (final (c, dishes) in _columns.indexed)
              Positioned(
                left: c * (side + gap),
                top: 0,
                width: side,
                height: whole,
                child: AnimatedBuilder(
                  animation: drift,
                  builder: (_, child) => Transform.translate(
                    offset: Offset(0, -room * (c == 1 ? 1 - drift.value : drift.value)),
                    child: child,
                  ),
                  child: RepaintBoundary(
                    child: Column(
                      spacing: gap,
                      children: [
                        for (final id in dishes)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: Image.asset(
                              'assets/photos/$id.jpg',
                              width: side,
                              height: tall,
                              fit: BoxFit.cover,
                              cacheHeight: pixels,
                              excludeFromSemantics: true,
                              errorBuilder: (_, _, _) => SizedBox(width: side, height: tall),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    stops: const [0, 0.22, 0.62, 1],
                    colors: [
                      widget.fade.withValues(alpha: 0.75),
                      widget.fade.withValues(alpha: 0),
                      widget.fade.withValues(alpha: 0),
                      widget.fade,
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    },
  );
}
