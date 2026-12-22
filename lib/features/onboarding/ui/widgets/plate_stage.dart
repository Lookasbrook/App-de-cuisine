import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../core/widgets/living_photo.dart';
import '../../../ingredients/ui/ingredient_image.dart';

/// What the app does, in one picture: ingredients gather over an empty plate, drop in, and the dish is there, steaming.
/// Plays once; a tap on the plate plays it again. With less motion, everything is simply on the table.
class PlateStage extends StatefulWidget {
  const PlateStage({super.key, required this.photo, this.ingredients = const [], this.steam = true, this.ring});

  final String photo;

  /// Ids of ingredients that ship an image. Empty: the plate is served straight away and only its dish changes.
  final List<String> ingredients;
  final bool steam;

  /// Drawn around the plate, from 0 to 1: a timer.
  final double? ring;

  @override
  State<PlateStage> createState() => _PlateStageState();
}

class _PlateStageState extends State<PlateStage> with SingleTickerProviderStateMixin {
  late final AnimationController _play = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));
  bool _started = false;
  int _round = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _restart();
  }

  @override
  void didUpdateWidget(PlateStage old) {
    super.didUpdateWidget(old);
    if (old.ingredients.isEmpty != widget.ingredients.isEmpty) _restart();
  }

  void _restart() {
    if (widget.ingredients.isEmpty || MediaQuery.disableAnimationsOf(context)) {
      _play.value = 1;
    } else {
      _round++;
      _play.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _play.dispose();
    super.dispose();
  }

  static double _span(double t, double from, double to, Curve curve) =>
      curve.transform(((t - from) / (to - from)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final p = context.palette;
    return LayoutBuilder(
      builder: (context, box) {
        final plate = math.min(box.maxWidth * 0.66, box.maxHeight * 0.68);
        final center = Offset(box.maxWidth / 2, box.maxHeight / 2);
        final bowl = plate * 0.29;
        // Wider than high, so that nothing leaves a narrow screen.
        final reach = Offset(
          math.min(plate * 0.68, box.maxWidth / 2 - bowl * 0.52),
          math.min(plate * 0.66, box.maxHeight / 2 - bowl * 0.52),
        );
        final count = widget.ingredients.length;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fromRect(
              rect: Rect.fromCenter(center: center, width: plate, height: plate),
              child: GestureDetector(
                onTap: _restart,
                child: AnimatedBuilder(
                  animation: _play,
                  builder: (context, _) {
                    final t = _play.value;
                    final served = _span(t, 0.7, 0.9, Curves.easeOutBack);
                    // The plate takes the weight of what falls in.
                    final knock = math.sin(_span(t, 0.62, 0.78, Curves.linear) * math.pi) * 0.035;
                    return Transform.scale(
                      // Small while the bowls need room, then the dish takes its place.
                      scale:
                          1 +
                          (widget.ingredients.isEmpty || still ? 0 : 0.2 * _span(t, 0.7, 0.92, Curves.easeOutBack)) -
                          knock,
                      child: _Plate(
                        size: plate,
                        ring: widget.ring,
                        ringColor: p.mango,
                        rim: p.line,
                        child: t < 0.68
                            ? null
                            : Opacity(
                                opacity: _span(t, 0.68, 0.76, Curves.easeOut),
                                child: Transform.scale(
                                  scale: 0.35 + 0.65 * served,
                                  child: AnimatedSwitcher(
                                    duration: Duration(milliseconds: still ? 0 : 520),
                                    switchInCurve: Curves.easeOutBack,
                                    switchOutCurve: Curves.easeIn,
                                    transitionBuilder: (child, a) => RotationTransition(
                                      turns: Tween(begin: -0.08, end: 0.0).animate(a),
                                      child: ScaleTransition(
                                        scale: Tween(begin: 0.6, end: 1.0).animate(a),
                                        child: FadeTransition(opacity: a, child: child),
                                      ),
                                    ),
                                    child: LivingPhoto(
                                      key: ValueKey('${widget.photo}$_round'),
                                      photo: widget.photo,
                                      steam: widget.steam,
                                      aspectRatio: 1,
                                      radius: plate / 2,
                                    ),
                                  ),
                                ),
                              ),
                      ),
                    );
                  },
                ),
              ),
            ),
            for (final (i, id) in widget.ingredients.indexed)
              AnimatedBuilder(
                animation: _play,
                child: IngredientBowl(id: id, size: bowl),
                builder: (context, child) {
                  final t = _play.value;
                  final angle = -math.pi / 2 + (i + 0.5) * 2 * math.pi / count;
                  final home = Offset(math.cos(angle) * reach.dx, math.sin(angle) * reach.dy);
                  final shown = still ? 1.0 : _span(t, 0.03 * i, 0.03 * i + 0.2, Curves.easeOutBack);
                  final fall = still ? 0.0 : _span(t, 0.42 + 0.035 * i, 0.6 + 0.035 * i, Curves.easeInCubic);
                  if (fall == 1) return const SizedBox.shrink();
                  // Tossed: up first, then down into the plate.
                  final lift = math.sin(fall * math.pi) * plate * 0.16;
                  final at = center + home * (1 - fall) - Offset(0, lift);
                  final scale = shown * (1 - 0.45 * fall);
                  return Positioned(
                    left: at.dx - bowl / 2,
                    top: at.dy - bowl / 2,
                    child: Transform.rotate(
                      angle: fall * (i.isEven ? 0.9 : -0.9),
                      child: Transform.scale(scale: math.max(0, scale), child: child),
                    ),
                  );
                },
              ),
          ],
        );
      },
    );
  }
}

class _Plate extends StatelessWidget {
  const _Plate({required this.size, required this.rim, required this.ringColor, this.ring, this.child});

  final double size;
  final Color rim;
  final Color ringColor;
  final double? ring;
  final Widget? child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: ring == null ? null : _RingPainter(ring!, ringColor),
    child: Container(
      padding: EdgeInsets.all(size * 0.075),
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(color: Color(0x40000000), blurRadius: 34, offset: Offset(0, 18)),
          BoxShadow(color: Color(0x1F000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFFFBFAF7),
          border: Border.all(color: rim, width: 1.5),
        ),
        child: ClipOval(child: child ?? const SizedBox.expand()),
      ),
    ),
  );
}

class _RingPainter extends CustomPainter {
  const _RingPainter(this.value, this.color);

  final double value;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = size.width * 0.032
      ..color = color;
    final rect = (Offset.zero & size).deflate(size.width * 0.036);
    canvas.drawArc(rect, -math.pi / 2, 2 * math.pi * value, false, paint);
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.value != value || old.color != color;
}
