import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ui.dart';

/// A dish photo that breathes: it slowly comes closer and, when the dish is served hot, steam rises from it.
/// Both end by themselves after a few seconds (battery, comfort) and never start when less motion is asked for.
class LivingPhoto extends StatefulWidget {
  const LivingPhoto({
    super.key,
    required this.photo,
    this.steam = false,
    this.aspectRatio = 16 / 10,
    this.radius = 20,
    this.shade = false,
    this.delay = Duration.zero,
  });

  final String? photo;
  final bool steam;
  final double aspectRatio;
  final double radius;

  /// Darkens the bottom so that white text reads on top of it.
  final bool shade;
  final Duration delay;

  @override
  State<LivingPhoto> createState() => _LivingPhotoState();
}

class _LivingPhotoState extends State<LivingPhoto> with SingleTickerProviderStateMixin {
  late final AnimationController _life = AnimationController(vsync: this, duration: const Duration(seconds: 11));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (widget.photo == null || MediaQuery.disableAnimationsOf(context)) {
      _life.value = 1;
    } else if (widget.delay == Duration.zero) {
      _life.forward();
    } else {
      Future<void>.delayed(widget.delay, () {
        if (mounted) _life.forward();
      });
    }
  }

  @override
  void dispose() {
    _life.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final photo = DishPhoto(photo: widget.photo, aspectRatio: widget.aspectRatio, radius: 0, underText: widget.shade);
    return ClipRRect(
      borderRadius: BorderRadius.circular(widget.radius),
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Stack(
          fit: StackFit.expand,
          children: [
            AnimatedBuilder(
              animation: _life,
              child: photo,
              builder: (context, child) => Transform.scale(
                scale: 1 + 0.09 * Curves.easeOutSine.transform(_life.value),
                alignment: const Alignment(0.1, 0.25),
                child: child,
              ),
            ),
            if (widget.steam && widget.photo != null)
              IgnorePointer(
                child: RepaintBoundary(child: CustomPaint(painter: SteamPainter(_life))),
              ),
            if (widget.shade)
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    // A little at the top for the clock and the back button, then the words at the bottom.
                    stops: [0, 0.22, 0.45, 0.78, 1],
                    colors: [
                      Color(0x73000000),
                      Color(0x00000000),
                      Color(0x00000000),
                      Color(0x99000000),
                      Color(0xCC000000),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Soft wisps rising from the middle of the dish, thinning out as they climb.
class SteamPainter extends CustomPainter {
  SteamPainter(this.life) : super(repaint: life);

  final Animation<double> life;

  @override
  void paint(Canvas canvas, Size size) {
    final t = life.value;
    if (t == 0 || t == 1) return;
    // In gently, out gently.
    final presence = math.min(1.0, math.min(t / 0.12, (1 - t) / 0.25));
    final unit = size.shortestSide;
    for (var i = 0; i < 5; i++) {
      final cycle = (t * 2.6 + i * 0.37) % 1.0;
      final fade = math.sin(cycle * math.pi) * presence;
      final x0 = size.width * (0.3 + 0.1 * i) + math.sin(i * 2.1) * unit * 0.04;
      final y0 = size.height * (0.66 - 0.05 * (i % 3));
      final climb = size.height * 0.62 * cycle;
      final path = Path();
      for (var k = 0; k <= 14; k++) {
        final h = k / 14;
        final sway = math.sin(h * 4.2 + t * 14 + i * 1.7) * unit * 0.05 * (0.3 + h);
        final p = Offset(x0 + sway, y0 - climb - h * size.height * 0.24);
        k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = unit * (0.035 + 0.05 * cycle)
          ..color = Colors.white.withValues(alpha: 0.26 * fade)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, unit * (0.022 + 0.03 * cycle)),
      );
    }
  }

  @override
  bool shouldRepaint(SteamPainter old) => old.life != life;
}

/// Slides and fades its child in, once, a little later than the previous one of the list.
class Entrance extends StatefulWidget {
  const Entrance({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<Entrance> createState() => _EntranceState();
}

class _EntranceState extends State<Entrance> with SingleTickerProviderStateMixin {
  static const _step = 55, _length = 420;

  late final int _wait = _step * widget.index.clamp(0, 7);
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _wait + _length),
  );
  late final Animation<double> _in = CurvedAnimation(
    parent: _controller,
    curve: Interval(_wait / (_wait + _length), 1, curve: Curves.easeOutCubic),
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _in,
    child: AnimatedBuilder(
      animation: _in,
      child: widget.child,
      builder: (context, child) => Transform.translate(offset: Offset(0, 22 * (1 - _in.value)), child: child),
    ),
  );
}
