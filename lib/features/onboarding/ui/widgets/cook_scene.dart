import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../app/l10n/lang.dart';

/// What the cook is doing.
enum CookAct {
  /// Tossing vegetables in the pan.
  toss(Duration(milliseconds: 2300)),

  /// Slicing a carrot; the slices hop into the bowl.
  chop(Duration(milliseconds: 5200)),

  /// Stirring while the phone keeps the time.
  stir(Duration(milliseconds: 3400));

  const CookAct(this.loop);

  final Duration loop;
}

/// The cook of the first screens, drawn and animated in code: flat shapes, arms that really reach what they hold.
/// It plays a few loops, then rests; a tap plays it again. With less motion, it is a still picture.
class CookScene extends StatefulWidget {
  const CookScene({super.key, required this.act, this.loops = 8});

  final CookAct act;
  final int loops;

  @override
  State<CookScene> createState() => _CookSceneState();
}

class _CookSceneState extends State<CookScene> with SingleTickerProviderStateMixin {
  late final AnimationController _time = AnimationController.unbounded(vsync: this);
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _play();
  }

  @override
  void didUpdateWidget(CookScene old) {
    super.didUpdateWidget(old);
    if (old.act != widget.act) _play();
  }

  void _play() {
    if (MediaQuery.disableAnimationsOf(context)) {
      _time.value = CookPainter.still(widget.act);
      return;
    }
    _time.value = 0;
    _time.animateTo(widget.loops.toDouble(), duration: widget.act.loop * widget.loops);
  }

  @override
  void dispose() {
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.t('Une personne cuisine', 'Someone cooking'),
    image: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _play,
      child: RepaintBoundary(
        child: CustomPaint(size: Size.infinite, painter: CookPainter(widget.act, _time)),
      ),
    ),
  );
}

const _shirt = Color(0xFFF6F1E7), _shirtShade = Color(0xFFDDD5C6);
const _apron = Color(0xFFF2A73B), _apronShade = Color(0xFFD98C22);
const _skin = Color(0xFFC98A62), _skinShade = Color(0xFFAE7049);
const _hair = Color(0xFF231A1C);
const _tomato = Color(0xFFE4573D), _tomatoShade = Color(0xFFB93F2B);
const _carrot = Color(0xFFF08A32), _carrotLight = Color(0xFFFFB061);
const _leaf = Color(0xFF6FBF73), _leafShade = Color(0xFF3F8F55);
const _wood = Color(0xFFD9A566), _woodShade = Color(0xFFB98345);
const _steel = Color(0xFFE6ECEC), _steelShade = Color(0xFFB4C1C1);
const _ink = Color(0xFF0A1D16);

/// Drawn on a 400-wide board where the worktop is at y = 318.
class CookPainter extends CustomPainter {
  CookPainter(this.act, this.time) : super(repaint: time);

  final CookAct act;

  /// In loops: the whole part counts them, the rest is the moment inside one.
  final Animation<double> time;

  /// The moment that says it best in a still picture.
  static double still(CookAct act) => switch (act) {
    CookAct.toss => 0.5,
    CookAct.chop => 0.36,
    CookAct.stir => 0.2,
  };

  static const _top = 318.0;

  @override
  bool shouldRepaint(CookPainter old) => old.act != act;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width / 376, size.height / 292);
    if (scale <= 0) return;
    canvas
      ..save()
      ..translate(size.width / 2 - 200 * scale, size.height - 332 * scale)
      ..scale(scale);
    final u = time.value - time.value.floorToDouble();
    _backdrop(canvas);
    switch (act) {
      case CookAct.toss:
        _toss(canvas, u);
      case CookAct.chop:
        _chop(canvas, u);
      case CookAct.stir:
        _stir(canvas, u);
    }
    canvas.restore();
  }

  // The kitchen

  void _backdrop(Canvas canvas) {
    canvas.drawCircle(const Offset(200, 196), 138, Paint()..color = const Color(0xFF1D4A38));
    // A shelf, cut by the round window.
    canvas
      ..save()
      ..clipPath(Path()..addOval(Rect.fromCircle(center: const Offset(200, 196), radius: 138)));
    final dim = Paint()..color = const Color(0xFF2A5F49);
    canvas.drawRect(const Rect.fromLTWH(60, 138, 280, 5), dim);
    for (final (x, w, h) in [(84.0, 20.0, 30.0), (110.0, 15.0, 22.0), (290.0, 22.0, 26.0), (318.0, 14.0, 34.0)]) {
      canvas.drawRRect(RRect.fromLTRBR(x, 138 - h, x + w, 138, const Radius.circular(5)), dim);
    }
    canvas.restore();
  }

  void _worktop(Canvas canvas) {
    canvas
      ..drawRect(const Rect.fromLTRB(-600, _top, 1000, _top + 9), Paint()..color = _shirt)
      ..drawRect(const Rect.fromLTRB(-600, _top + 9, 1000, _top + 14), Paint()..color = _shirtShade);
  }

  // The cook

  /// Everything but the arms. [look] from -1, down at the hands, to 1, up at what is in the air.
  void _person(Canvas canvas, double cx, double u, {required double look, required double lean}) {
    final breath = math.sin(u * 2 * math.pi) * 1.2;
    canvas
      ..save()
      ..clipRect(const Rect.fromLTRB(-200, 0, 600, _top + 2))
      ..translate(cx, breath * 0.5);

    final neck = Path()
      ..moveTo(-13, 140)
      ..lineTo(13, 140)
      ..lineTo(16, 184)
      ..lineTo(-16, 184)
      ..close();
    canvas.drawPath(neck, Paint()..color = _skinShade);

    final torso = Path()
      ..moveTo(-60, 330)
      ..lineTo(-66, 214)
      ..quadraticBezierTo(-66, 182, -34, 176)
      ..lineTo(-15, 171)
      ..quadraticBezierTo(0, 186, 15, 171)
      ..lineTo(34, 176)
      ..quadraticBezierTo(66, 182, 66, 214)
      ..lineTo(60, 330)
      ..close();
    canvas
      ..drawPath(torso, Paint()..color = _shirt)
      ..save()
      ..clipPath(torso)
      ..drawRect(const Rect.fromLTRB(36, 160, 80, 340), Paint()..color = _shirtShade)
      ..restore();

    final straps = Paint()
      ..color = _apronShade
      ..style = PaintingStyle.stroke
      ..strokeWidth = 7;
    canvas
      ..drawLine(const Offset(-32, 222), const Offset(-22, 173), straps)
      ..drawLine(const Offset(32, 222), const Offset(22, 173), straps);
    final apron = Path()
      ..moveTo(-38, 220)
      ..quadraticBezierTo(0, 228, 38, 220)
      ..quadraticBezierTo(40, 254, 58, 266)
      ..lineTo(60, 332)
      ..lineTo(-60, 332)
      ..lineTo(-58, 266)
      ..quadraticBezierTo(-40, 254, -38, 220)
      ..close();
    canvas
      ..drawPath(apron, Paint()..color = _apron)
      ..drawPath(
        Path()
          ..moveTo(-24, 274)
          ..lineTo(24, 274)
          ..quadraticBezierTo(24, 304, 0, 304)
          ..quadraticBezierTo(-24, 304, -24, 274),
        Paint()
          ..color = _apronShade
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.6
          ..strokeCap = StrokeCap.round,
      );

    // The head turns around the neck.
    canvas
      ..translate(0, 158)
      ..rotate(lean)
      ..translate(0, -152 + breath * 0.5);
    _head(canvas, u, look);
    canvas.restore();
  }

  void _head(Canvas canvas, double u, double look) {
    final hair = Paint()..color = _hair;
    canvas
      ..drawCircle(const Offset(10, 74), 17, hair)
      ..drawOval(const Rect.fromLTRB(-33, 82, 36, 148), hair);
    final face = Path()
      ..moveTo(-28, 112)
      ..quadraticBezierTo(-29, 90, 0, 90)
      ..quadraticBezierTo(29, 90, 28, 118)
      ..quadraticBezierTo(26, 146, 4, 156)
      ..quadraticBezierTo(-4, 158, -12, 153)
      ..quadraticBezierTo(-27, 142, -28, 112)
      ..close();
    canvas
      ..drawPath(face, Paint()..color = _skin)
      ..drawCircle(const Offset(29, 122), 7.5, Paint()..color = _skin)
      ..drawCircle(const Offset(29, 122), 3.4, Paint()..color = _skinShade)
      // The fringe, swept to one side.
      ..drawPath(
        Path()
          ..moveTo(-33, 112)
          ..quadraticBezierTo(-34, 80, 2, 80)
          ..quadraticBezierTo(37, 80, 34, 116)
          ..quadraticBezierTo(26, 112, 23, 101)
          ..quadraticBezierTo(-2, 106, -16, 97)
          ..quadraticBezierTo(-24, 101, -28, 114)
          ..close(),
        hair,
      );
    final line = Paint()
      ..color = _hair
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.3
      ..strokeCap = StrokeCap.round;
    // Looking towards the food, on the left.
    final eyes = Offset(-8, 121 - look * 2.4);
    final closed = u > 0.9 && u < 0.945;
    for (final dx in [-11.0, 11.0]) {
      final at = eyes + Offset(dx, 0);
      if (closed || look < -0.5) {
        canvas.drawArc(Rect.fromCenter(center: at, width: 9, height: 6), 0.2, math.pi - 0.4, false, line);
      } else {
        canvas.drawOval(Rect.fromCenter(center: at, width: 4.8, height: 6), hair);
      }
      canvas.drawArc(
        Rect.fromCenter(center: at + Offset(0, -9 - look.clamp(0, 1) * 1.6), width: 12, height: 6),
        math.pi + 0.4,
        math.pi - 0.8,
        false,
        line,
      );
    }
    canvas
      ..drawPath(
        Path()
          ..moveTo(eyes.dx - 1, eyes.dy + 4)
          ..quadraticBezierTo(eyes.dx - 7, eyes.dy + 12, eyes.dx, eyes.dy + 12),
        Paint()
          ..color = _skinShade
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.3
          ..strokeCap = StrokeCap.round,
      )
      ..drawArc(const Rect.fromLTRB(-16, 132, 2, 145), 0.25, math.pi - 0.6, false, line)
      ..drawCircle(const Offset(10, 134), 5.5, Paint()..color = _tomato.withValues(alpha: 0.22));
  }

  /// An arm from the shoulder to the hand, the elbow found from both; [out] is the side it points to.
  void _arm(Canvas canvas, Offset shoulder, Offset hand, double out, {double upper = 60}) {
    // Shorter when it comes towards us.
    final fore = upper + 2;
    final reach = hand - shoulder;
    final d = reach.distance.clamp(20.0, upper + fore - 1);
    final along = (upper * upper - fore * fore + d * d) / (2 * d);
    final off = math.sqrt(math.max(0, upper * upper - along * along));
    final dir = reach / reach.distance;
    final elbow = shoulder + dir * along + Offset(-dir.dy, dir.dx) * off * out;
    Paint limb(Color c, double w) => Paint()
      ..color = c
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    // The sleeve is rolled just past the elbow.
    final cuff = Offset.lerp(elbow, hand, 0.2)!;
    canvas
      ..drawLine(elbow, hand, limb(_skin, 17))
      ..drawPath(
        Path()
          ..moveTo(shoulder.dx, shoulder.dy)
          ..lineTo(elbow.dx, elbow.dy)
          ..lineTo(cuff.dx, cuff.dy),
        limb(_shirtShade, 31),
      )
      ..drawPath(
        Path()
          ..moveTo(shoulder.dx, shoulder.dy)
          ..lineTo(elbow.dx, elbow.dy)
          ..lineTo(cuff.dx, cuff.dy),
        limb(_shirt, 27),
      );
  }

  void _hand(Canvas canvas, Offset at, [double angle = 0]) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(angle)
      ..drawRRect(RRect.fromLTRBR(-12, -9, 12, 10, const Radius.circular(9)), Paint()..color = _skin);
    final fold = Paint()
      ..color = _skinShade
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    for (final x in [-5.0, 0.5, 6.0]) {
      canvas.drawLine(Offset(x, 1), Offset(x, 7), fold);
    }
    canvas.restore();
  }

  // The things

  static const _panReach = 98.0;

  void _hob(Canvas canvas, double x) {
    canvas
      ..drawRRect(RRect.fromLTRBR(x - 62, _top - 8, x + 62, _top, const Radius.circular(4)), Paint()..color = _ink)
      ..drawRRect(
        RRect.fromLTRBR(x - 34, _top - 9.5, x + 34, _top - 6.5, const Radius.circular(2)),
        Paint()..color = _tomato,
      );
  }

  /// The pan, drawn around the end of its handle; [food] goes between its back and its front.
  void _pan(Canvas canvas, Offset hold, double angle, VoidCallback food) {
    void placed(VoidCallback draw) {
      canvas
        ..save()
        ..translate(hold.dx, hold.dy)
        ..rotate(angle);
      draw();
      canvas.restore();
    }

    const c = Offset(-_panReach, 2);
    placed(() {
      canvas
        ..drawLine(
          const Offset(-_panReach + 52, 3),
          const Offset(12, -2),
          Paint()
            ..color = _woodShade
            ..strokeWidth = 9
            ..strokeCap = StrokeCap.round,
        )
        ..drawOval(Rect.fromCenter(center: c, width: 118, height: 21), Paint()..color = _tomatoShade)
        ..drawOval(Rect.fromCenter(center: c, width: 108, height: 15), Paint()..color = const Color(0xFF3B1F1B));
    });
    food();
    placed(() {
      final body = Path()
        ..moveTo(c.dx - 59, c.dy)
        ..quadraticBezierTo(c.dx - 54, c.dy + 21, c.dx - 38, c.dy + 21)
        ..lineTo(c.dx + 38, c.dy + 21)
        ..quadraticBezierTo(c.dx + 54, c.dy + 21, c.dx + 59, c.dy)
        ..arcTo(Rect.fromCenter(center: c, width: 118, height: 21), 0, math.pi, false)
        ..close();
      canvas
        ..drawPath(body, Paint()..color = _tomato)
        ..drawLine(
          c + const Offset(-40, 14),
          c + const Offset(-14, 16.5),
          Paint()
            ..color = const Color(0x66FFFFFF)
            ..strokeWidth = 3
            ..strokeCap = StrokeCap.round,
        );
    });
  }

  void _bite(Canvas canvas, int kind, Offset at, double turn) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(turn);
    Paint fill(Color c) => Paint()..color = c;
    Paint stroke(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    switch (kind % 6) {
      case 0: // cherry tomato
        canvas
          ..drawCircle(Offset.zero, 9.5, fill(_tomato))
          ..drawCircle(const Offset(-3, -3.4), 2.4, fill(const Color(0x88FFFFFF)))
          ..drawLine(const Offset(0, -9), const Offset(3, -13), stroke(_leaf, 2.6));
      case 1: // broccoli
        canvas
          ..drawLine(const Offset(0, 1), const Offset(0, 10), stroke(const Color(0xFFA9D68E), 6))
          ..drawCircle(const Offset(-6, -1), 6.6, fill(_leafShade))
          ..drawCircle(const Offset(6, -1), 6.6, fill(_leafShade))
          ..drawCircle(const Offset(0, -5), 7.6, fill(_leaf));
      case 2: // carrot slice
        canvas
          ..drawCircle(Offset.zero, 8.4, fill(_carrot))
          ..drawCircle(Offset.zero, 4.4, fill(_carrotLight));
      case 3: // yellow pepper
        canvas.drawArc(const Rect.fromLTRB(-11, -8, 11, 12), math.pi + 0.3, math.pi - 0.6, false, stroke(_yellow, 6.4));
      case 4: // mushroom
        canvas
          ..drawRRect(RRect.fromLTRBR(-3.6, -1, 3.6, 10, const Radius.circular(3)), fill(_shirtShade))
          ..drawArc(const Rect.fromLTRB(-11, -10, 11, 10), math.pi, math.pi, true, fill(_shirt));
      case 5: // basil
        canvas
          ..drawPath(
            Path()
              ..moveTo(-11, 0)
              ..quadraticBezierTo(0, -10, 11, 0)
              ..quadraticBezierTo(0, 10, -11, 0),
            fill(_leaf),
          )
          ..drawLine(const Offset(-9, 0), const Offset(8, 0), stroke(_leafShade, 1.6));
    }
    canvas.restore();
  }

  static const _yellow = Color(0xFFFFCF4A);

  void _steam(Canvas canvas, double x, double y, double u, double strength) {
    for (var i = 0; i < 3; i++) {
      final v = (u + i / 3) % 1;
      final alpha = math.sin(v * math.pi) * 0.3 * strength;
      if (alpha <= 0.01) continue;
      final bx = x + (i - 1) * 22, by = y - v * 44;
      canvas.drawPath(
        Path()
          ..moveTo(bx, by)
          ..cubicTo(bx - 9, by - 11, bx + 9, by - 19, bx, by - 30),
        Paint()
          ..color = Colors.white.withValues(alpha: alpha)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  // The three acts

  static const _slots = [
    Offset(-36, -3),
    Offset(-22, -7),
    Offset(-7, -3),
    Offset(8, -8),
    Offset(23, -3),
    Offset(37, -5),
    Offset(-14, 1),
    Offset(15, 1),
  ];

  static const _handAtRest = Offset(196, 287);

  void _toss(Canvas canvas, double u) {
    const cx = 240.0;
    (Offset, double) pan(double v) => (
      _handAtRest +
          Offset(
            _keys(v, const [(0, 0), (0.17, 9), (0.33, -9), (0.5, 0), (1, 0)]),
            _keys(v, const [(0, 0), (0.17, 3), (0.33, -30), (0.5, -15), (0.7, -14), (0.79, 2), (0.9, -1), (1, 0)]),
          ),
      _keys(v, const [(0, 0), (0.17, -0.05), (0.33, 0.2), (0.5, 0.02), (0.7, 0.02), (0.79, -0.04), (0.9, 0), (1, 0)]),
    );
    Offset inPan((Offset, double) at, Offset slot) {
      final p = const Offset(-_panReach, 2) + slot;
      final c = math.cos(at.$2), s = math.sin(at.$2);
      return at.$1 + Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
    }

    final now = pan(u);
    const up = 0.3;
    final air = _span(u, up, 0.74);
    _steam(canvas, 98, 262, u, 1 - math.sin(air * math.pi));
    _person(
      canvas,
      cx,
      u,
      look: _keys(u, const [(0, -0.2), (0.3, 0), (0.48, 1), (0.6, 1), (0.8, -0.2), (1, -0.2)]),
      lean: -0.07 + _keys(u, const [(0, 0), (0.2, -0.04), (0.45, 0.07), (0.8, -0.03), (1, 0)]),
    );
    _arm(canvas, const Offset(cx + 54, 204), const Offset(322, 302), -1);
    _worktop(canvas);
    _hob(canvas, 98);
    _hand(canvas, const Offset(324, 308));
    _pan(canvas, now.$1, now.$2, () {
      for (final (i, slot) in _slots.indexed) {
        // Each piece leaves a little after the one before, and lands in its own place.
        final own = _span(u, up + 0.006 * i, 0.68 + 0.008 * i);
        var at = inPan(now, slot);
        if (own > 0 && own < 1) {
          final from = inPan(pan(up + 0.006 * i), slot), to = inPan(pan(0.68 + 0.008 * i), slot);
          final high = 104 + 26.0 * ((i * 5) % 4);
          at =
              Offset.lerp(from, to, own)! +
              Offset(math.sin(own * math.pi) * (slot.dx * 0.55 + 6), -high * 4 * own * (1 - own));
        }
        _bite(canvas, i, at, (i * 0.9) + own * 2 * math.pi * (i.isEven ? 1 : -1));
      }
    });
    _arm(canvas, const Offset(cx - 54, 204), now.$1, 1);
    _hand(canvas, now.$1, now.$2);
  }

  void _chop(Canvas canvas, double u) {
    const cx = 200.0, cuts = 7, from = 250.0, step = 11.0, held = 150.0;
    const cutting = 0.6;
    final beat = (u / cutting).clamp(0.0, 1.0) * cuts;
    final done = beat.floor().clamp(0, cuts);
    final within = beat - beat.floorToDouble();
    // Up slowly, down fast.
    final lift = u >= cutting ? 0.0 : (within < 0.6 ? math.sin(within / 0.6 * math.pi / 2) : 1 - (within - 0.6) / 0.4);
    final knifeX = from - (math.min(beat, cuts - 1.0).floor() + 1) * step + 2;
    final rest = _span(u, cutting, 0.68) - _span(u, 0.92, 1);
    final knife = Offset.lerp(
      Offset(knifeX + 40, 284 - lift * 20),
      const Offset(296, 262),
      Curves.easeInOut.transform(rest.clamp(0, 1)),
    )!;

    // The other hand goes back to the crate for the next carrot.
    final away = Curves.easeInOut.transform(_span(u, 0.68, 0.79)) - Curves.easeInOut.transform(_span(u, 0.83, 0.95));
    final fresh = u > 0.81;
    final hand =
        Offset.lerp(const Offset(held, 292), const Offset(66, 284), away)! + Offset(0, -math.sin(away * math.pi) * 26);
    final length = fresh ? (from - held) * (1 - 0.72 * away) : from - held - done * step;

    _person(canvas, cx, u, look: -0.2, lean: -0.05 + 0.03 * lift - 0.07 * away);
    _worktop(canvas);
    canvas
      ..drawRRect(RRect.fromLTRBR(112, _top - 10, 288, _top, const Radius.circular(4)), Paint()..color = _wood)
      ..drawRRect(RRect.fromLTRBR(112, _top - 3, 288, _top, const Radius.circular(3)), Paint()..color = _woodShade);

    // The bowl waits on the right.
    const bowl = Offset(334, 288);
    canvas.drawOval(Rect.fromCenter(center: bowl, width: 68, height: 13), Paint()..color = _steelShade);
    // Always some in it, so that nothing vanishes when the loop starts again.
    for (var i = 0; i < cuts; i++) {
      canvas.drawCircle(
        bowl + Offset(-20 + i * 6.6, i.isEven ? -1 : -5),
        8,
        Paint()..color = i.isEven ? _carrot : _carrotLight,
      );
    }
    canvas.drawPath(
      Path()
        ..moveTo(bowl.dx - 34, bowl.dy)
        ..quadraticBezierTo(bowl.dx - 30, _top, bowl.dx - 12, _top)
        ..lineTo(bowl.dx + 12, _top)
        ..quadraticBezierTo(bowl.dx + 30, _top, bowl.dx + 34, bowl.dy)
        ..arcTo(Rect.fromCenter(center: bowl, width: 68, height: 13), 0, math.pi, false)
        ..close(),
      Paint()..color = _steel,
    );

    _carrotStick(canvas, hand + const Offset(0, 6), length, away, whole: fresh || done == 0);
    for (var i = 0; i < math.min(done, cuts); i++) {
      final hop = _span(u, 0.62 + 0.018 * i, 0.78 + 0.018 * i);
      if (hop == 1) continue;
      final cutAt = (i + 1) / cuts * cutting;
      final slide = Curves.easeOut.transform(_span(u, cutAt - 0.01, cutAt + 0.05));
      final home = Offset(from - (i + 0.5) * step + 6 + slide * (12 - i * 0.6), 298);
      final at = Offset.lerp(home, bowl, hop)! - Offset(0, math.sin(hop * math.pi) * (56 + 7.0 * (i % 3)));
      canvas
        ..save()
        ..translate(at.dx, at.dy)
        ..rotate(hop * math.pi * 1.5 + slide * 0.35);
      final r = 10.5 - 0.5 * (cuts - i) * 0.4;
      canvas
        ..drawOval(Rect.fromCenter(center: Offset.zero, width: 9 + 8 * hop, height: r * 2), Paint()..color = _carrot)
        ..drawOval(
          Rect.fromCenter(center: const Offset(1, 0), width: 4 + 4 * hop, height: r),
          Paint()..color = _carrotLight,
        )
        ..restore();
    }

    _arm(canvas, const Offset(cx + 54, 204), knife, -1, upper: 60 - 11 * rest.clamp(0, 1));
    _knife(canvas, knife, 0.12 * lift - 0.05 - 0.25 * rest.clamp(0, 1));
    _hand(canvas, knife, -0.2);
    _arm(canvas, const Offset(cx - 54, 204), hand, 1, upper: 60 - 6 * away);
    _hand(canvas, hand, 0.15 - away * 0.5);
    _crate(canvas);
  }

  void _carrotStick(Canvas canvas, Offset at, double length, double away, {required bool whole}) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(away * 1.1);
    final green = Paint()
      ..color = _leaf
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    for (final dy in [-10.0, -1.0, 7.0]) {
      canvas.drawLine(const Offset(-10, 0), Offset(-28, dy), green);
    }
    final end = 11 - 3.5 * (length / 100);
    final body = Path()
      ..moveTo(-8, -11)
      ..lineTo(length - (whole ? 8 : 0), -end)
      ..quadraticBezierTo(length + (whole ? 6 : 1), 0, length - (whole ? 8 : 0), end)
      ..lineTo(-8, 11)
      ..quadraticBezierTo(-16, 0, -8, -11)
      ..close();
    canvas.drawPath(body, Paint()..color = _carrot);
    final mark = Paint()
      ..color = _carrotLight
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    for (var x = 20.0; x < length - 12; x += 19) {
      canvas.drawLine(Offset(x, -7), Offset(x + 1, -2), mark);
    }
    canvas.restore();
  }

  void _knife(Canvas canvas, Offset hand, double angle) {
    canvas
      ..save()
      ..translate(hand.dx, hand.dy)
      ..rotate(angle)
      ..drawPath(
        Path()
          ..moveTo(-8, -6)
          ..lineTo(-56, -4)
          ..quadraticBezierTo(-66, 4, -68, 18)
          ..lineTo(-8, 16)
          ..close(),
        Paint()..color = _steel,
      )
      ..drawPath(
        Path()
          ..moveTo(-68, 18)
          ..lineTo(-8, 16)
          ..lineTo(-8, 10)
          ..lineTo(-66, 11)
          ..close(),
        Paint()..color = _steelShade,
      )
      ..drawRRect(RRect.fromLTRBR(-10, -6, 24, 5, const Radius.circular(5)), Paint()..color = _ink)
      ..restore();
  }

  void _crate(Canvas canvas) {
    _bite(canvas, 0, const Offset(48, 272), 0);
    canvas.drawCircle(const Offset(48, 273), 13, Paint()..color = _tomato);
    canvas.drawCircle(const Offset(44, 268), 3, Paint()..color = const Color(0x88FFFFFF));
    for (final (x, y, r) in [(80.0, 268.0, 11.0), (92.0, 273.0, 10.0), (86.0, 260.0, 9.0)]) {
      canvas.drawCircle(Offset(x, y), r, Paint()..color = r > 10.5 ? _leafShade : _leaf);
    }
    for (var i = 0; i < 3; i++) {
      final y = 274.0 + i * 15;
      canvas.drawRRect(
        RRect.fromLTRBR(26, y, 104, y + 12.5, const Radius.circular(3)),
        Paint()..color = i.isEven ? _wood : const Color(0xFFCC9656),
      );
    }
    for (final x in [30.0, 94.0]) {
      canvas.drawRect(Rect.fromLTWH(x, 274, 6, 43), Paint()..color = _woodShade);
    }
  }

  void _stir(Canvas canvas, double u) {
    const cx = 232.0;
    final turn = u * 2 * 2 * math.pi;
    final hand = Offset(150 + math.cos(turn) * 11, 246 + math.sin(turn) * 4);
    final spoon = Offset(104 + math.cos(turn) * 25, 285 + math.sin(turn) * 3.5);
    _steam(canvas, 96, 258, u, 1);
    _person(canvas, cx, u, look: -0.2, lean: 0.03 * math.sin(u * 2 * math.pi) - 0.02);
    _worktop(canvas);
    _hob(canvas, 98);
    _pan(canvas, _handAtRest, 0, () {
      for (final (i, slot) in _slots.indexed) {
        final sway = Offset(math.cos(turn - i * 0.7) * 4, math.sin(turn - i * 0.7) * 1.6);
        _bite(canvas, i, _handAtRest + const Offset(-_panReach, 2) + slot + sway, i * 0.9 + math.sin(turn - i) * 0.25);
      }
      canvas.drawLine(
        hand + (hand - spoon) * 0.22,
        spoon,
        Paint()
          ..color = _wood
          ..strokeWidth = 7
          ..strokeCap = StrokeCap.round,
      );
    });
    _arm(canvas, const Offset(cx - 54, 204), hand, 1, upper: 40);
    _hand(canvas, hand, -0.5);
    _arm(canvas, const Offset(cx + 54, 204), const Offset(286, 302), -1);
    _hand(canvas, const Offset(286, 308));
    _phone(canvas, u);
  }

  /// The app at work: the time runs on the phone, and it speaks.
  void _phone(Canvas canvas, double u) {
    canvas
      ..save()
      ..translate(340, _top)
      ..rotate(0.09);
    final screen = RRect.fromLTRBR(-25, -92, 25, -2, const Radius.circular(9));
    const middle = Offset(0, -50);
    canvas
      ..drawRRect(screen, Paint()..color = _ink)
      ..drawRRect(screen.deflate(3), Paint()..color = const Color(0xFF1D5B43));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas
      ..drawCircle(middle, 14, ring..color = const Color(0x40FFFFFF))
      ..drawArc(
        Rect.fromCircle(center: middle, radius: 14),
        -math.pi / 2,
        2 * math.pi * (1 - Curves.easeInOut.transform(_span(u, 0, 0.92)) + _span(u, 0.94, 1)).clamp(0.02, 1.0),
        false,
        ring..color = _apron,
      )
      ..drawRRect(
        RRect.fromLTRBR(-12, -22, 12, -17, const Radius.circular(3)),
        Paint()..color = const Color(0x99FFFFFF),
      );
    for (var i = 0; i < 2; i++) {
      final v = (u * 2 + i * 0.5) % 1;
      canvas.drawArc(
        Rect.fromCircle(center: const Offset(0, -92), radius: 12 + v * 20),
        -math.pi * 0.78,
        math.pi * 0.56,
        false,
        Paint()
          ..color = _apron.withValues(alpha: math.sin(v * math.pi) * 0.9)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.4
          ..strokeCap = StrokeCap.round,
      );
    }
    canvas.restore();
  }

  static double _span(double t, double from, double to) => ((t - from) / (to - from)).clamp(0.0, 1.0);

  /// A value that eases from one key to the next.
  static double _keys(double t, List<(double, double)> keys) {
    for (var i = 1; i < keys.length; i++) {
      final (at, value) = keys[i];
      if (t > at) continue;
      final (before, old) = keys[i - 1];
      return old + (value - old) * Curves.easeInOutSine.transform(_span(t, before, at));
    }
    return keys.last.$2;
  }
}
