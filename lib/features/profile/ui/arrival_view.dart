import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';

/// The account exists: a check draws itself, a pinch of confetti, and the way to the questions.
/// Plays once. The button works from the first instant; with less motion everything is in place.
class ArrivalView extends StatefulWidget {
  const ArrivalView({super.key, required this.name, required this.onStart});

  final String name;
  final VoidCallback onStart;

  @override
  State<ArrivalView> createState() => _ArrivalViewState();
}

class _ArrivalViewState extends State<ArrivalView> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController(vsync: this, duration: const Duration(milliseconds: 1900));
  bool _started = false;
  AppLifecycleListener? _waiting;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = 1;
    } else {
      // « Save this password? » may be covering the page: the moment waits until it is seen.
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) {
        _play();
      } else {
        _waiting = AppLifecycleListener(onResume: _play);
      }
    }
  }

  void _play() {
    _waiting?.dispose();
    _waiting = null;
    unawaited(HapticFeedback.mediumImpact());
    _time.forward();
  }

  @override
  void dispose() {
    _waiting?.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) => SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: box.maxHeight, minWidth: double.infinity),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            height: 220,
                            width: double.infinity,
                            child: CustomPaint(painter: _CheckPainter(_time, p)),
                          ),
                          Semantics(
                            header: true,
                            liveRegion: true,
                            child: Text(
                              widget.name.isEmpty
                                  ? context.t('Ton compte est prêt', 'Your account is ready')
                                  : context.t(
                                      'Ton compte est prêt, ${widget.name}',
                                      'Your account is ready, ${widget.name}',
                                    ),
                              textAlign: TextAlign.center,
                              style: theme.textTheme.displaySmall,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            context.t(
                              'Cinq questions rapides, et l’app te propose des plats à ton goût.',
                              'Five quick questions, and the app suggests dishes to your taste.',
                            ),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(color: p.muted),
                          ),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: widget.onStart,
                    child: Text(context.t('Personnaliser mes plats', 'Personalise my dishes')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.time, this.palette) : super(repaint: time);

  final Animation<double> time;
  final Palette palette;

  static double _span(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final t = time.value;
    final confetti = _span(t, 0.2, 1);
    if (confetti > 0 && confetti < 1) {
      final colors = [palette.mango, palette.leaf, const Color(0xFFD9542B), palette.zoneInks[1]];
      final random = math.Random(5);
      for (var i = 0; i < 44; i++) {
        final angle = random.nextDouble() * 2 * math.pi;
        final far = 62 + random.nextDouble() * 92;
        final at =
            center +
            Offset(math.cos(angle) * 1.25, math.sin(angle)) * far * Curves.easeOutQuart.transform(confetti) +
            Offset(0, 46 * confetti * confetti);
        final side = 4 + random.nextDouble() * 4;
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(angle + confetti * 5)
          ..drawRRect(
            RRect.fromRectAndRadius(
              Rect.fromCenter(center: Offset.zero, width: side * 1.7, height: side),
              const Radius.circular(1.5),
            ),
            Paint()..color = colors[i % colors.length].withValues(alpha: math.min(1, (1 - confetti) * 2.2)),
          )
          ..restore();
      }
    }
    final grow = Curves.easeOutCubic.transform(_span(t, 0, 0.24));
    canvas.drawCircle(center, 52 * grow, Paint()..color = palette.leaf);
    final path = Path()
      ..moveTo(center.dx - 21, center.dy + 2)
      ..lineTo(center.dx - 6, center.dy + 17)
      ..lineTo(center.dx + 22, center.dy - 15);
    final line = path.computeMetrics().first;
    final drawn = Curves.easeInOutCubic.transform(_span(t, 0.16, 0.42));
    if (drawn == 0) return;
    canvas.drawPath(
      line.extractPath(0, line.length * drawn),
      Paint()
        ..color = palette.onLeaf
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) => old.time != time;
}
