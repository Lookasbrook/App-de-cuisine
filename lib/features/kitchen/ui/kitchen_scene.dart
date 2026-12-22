import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../app/theme.dart';
import '../../ingredients/domain/ingredient.dart';

/// What the scene shows for one storage zone.
@immutable
class SceneZone {
  const SceneZone({required this.zone, required this.count, required this.urgent});

  final Zone zone;
  final int count;

  /// Items past or close to their date: they get a badge on the furniture.
  final int urgent;

  String get semanticLabel {
    final items = count == 0 ? 'vide' : '$count ingrédient${count > 1 ? 's' : ''}';
    final soon = urgent == 0 ? '' : ', $urgent à utiliser vite';
    return '${zone.label} : $items$soon';
  }

  @override
  bool operator ==(Object other) =>
      other is SceneZone && other.zone == zone && other.count == count && other.urgent == urgent;

  @override
  int get hashCode => Object.hash(zone, count, urgent);
}

/// The kitchen drawn as a small room in perspective: each zone is a piece of furniture.
/// Drag sideways to turn the room; tap a piece of furniture to open it.
/// Pure Flutter: a hand-rolled 3D projection painted on a canvas, no package.
class KitchenScene extends StatefulWidget {
  const KitchenScene({super.key, required this.zones, required this.onOpen});

  final List<SceneZone> zones;
  final ValueChanged<Zone> onOpen;

  @override
  State<KitchenScene> createState() => _KitchenSceneState();
}

class _KitchenSceneState extends State<KitchenScene> with SingleTickerProviderStateMixin {
  static const _restYaw = 0.38;
  static const _maxYaw = 0.62;

  late final AnimationController _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  double _yaw = _restYaw;
  _Projection? _lastFrame;

  @override
  void initState() {
    super.initState();
    _intro.addListener(() {
      setState(() => _yaw = _restYaw + 0.42 * (1 - Curves.easeOutCubic.transform(_intro.value)));
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // One orchestrated moment: the room settles into place, unless the person asked for less motion.
    if (!_intro.isAnimating && _intro.value == 0) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _intro.value = 1;
      } else {
        _intro.forward();
      }
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  void _tap(Offset position) {
    final zone = _lastFrame?.hit(position);
    if (zone != null) widget.onOpen(zone);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final textStyle = Theme.of(context).textTheme.labelLarge!;
    return AspectRatio(
      aspectRatio: 1.2,
      child: GestureDetector(
        onTapUp: (details) => _tap(details.localPosition),
        onHorizontalDragStart: (_) => _intro.stop(),
        onHorizontalDragUpdate: (details) =>
            setState(() => _yaw = (_yaw - details.delta.dx / 260).clamp(-_maxYaw, _maxYaw)),
        child: CustomPaint(
          painter: _ScenePainter(
            zones: widget.zones,
            yaw: _yaw,
            palette: palette,
            dark: dark,
            textStyle: textStyle,
            textScaler: MediaQuery.textScalerOf(context),
            onFrame: (frame) => _lastFrame = frame,
            onOpen: widget.onOpen,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Geometry

class _V3 {
  const _V3(this.x, this.y, this.z);
  final double x, y, z;
  _V3 operator +(_V3 o) => _V3(x + o.x, y + o.y, z + o.z);
}

/// An axis-aligned box in room units: x to the right, y up, z towards the viewer (0 = back wall).
class _Box {
  const _Box(this.x, this.y, this.z, this.w, this.h, this.d);
  final double x, y, z, w, h, d;

  _V3 at(double u, double v, double t) => _V3(x + u * w, y + v * h, z + t * d);
  _V3 get center => at(0.5, 0.5, 0.5);
}

const _roomW = 10.0, _roomD = 5.6, _roomH = 6.2;

/// Where each zone stands in the room.
const _layout = {
  Zone.fridge: _Box(0.5, 0, 0.35, 2.3, 5.3, 2.1),
  Zone.freezer: _Box(3.1, 0, 0.35, 2.6, 2.5, 2.1),
  Zone.pantry: _Box(7.1, 0, 0.35, 2.5, 4.7, 2.0),
  Zone.spices: _Box(3.1, 3.5, 0.15, 2.6, 0.28, 0.95),
};

/// A neutral counter between the freezer and the pantry, so the room reads as a kitchen.
const _counter = _Box(5.85, 0, 0.35, 1.1, 2.5, 2.1);

/// Camera, perspective and fit to the canvas, for one frame.
class _Projection {
  _Projection(this.size, double yaw) : _cy = math.cos(yaw), _sy = math.sin(yaw) {
    camera = _V3(
      _pivot.x - _dist * math.cos(_pitch) * _sy,
      _pivot.y + _dist * math.sin(_pitch),
      _pivot.z + _dist * math.cos(_pitch) * _cy,
    );
    // Fit the whole room in the canvas, with room above for the labels.
    final corners = [
      for (final x in [0.0, _roomW])
        for (final y in [0.0, _roomH])
          for (final z in [0.0, _roomD]) _raw(_V3(x, y, z)),
    ];
    final left = corners.map((p) => p.dx).reduce(math.min), right = corners.map((p) => p.dx).reduce(math.max);
    final top = corners.map((p) => p.dy).reduce(math.min), bottom = corners.map((p) => p.dy).reduce(math.max);
    const pad = 14.0, labelRoom = 30.0;
    _scale = math.min((size.width - 2 * pad) / (right - left), (size.height - 2 * pad - labelRoom) / (bottom - top));
    _offset = Offset(
      (size.width - (right - left) * _scale) / 2 - left * _scale,
      pad + labelRoom + (size.height - 2 * pad - labelRoom - (bottom - top) * _scale) / 2 - top * _scale,
    );
  }

  static const _pitch = 0.52, _dist = 22.0, _focal = 1.0;
  static const _pivot = _V3(_roomW / 2, _roomH / 3, _roomD / 2);

  final Size size;
  final double _cy, _sy;
  late final _V3 camera;
  late final double _scale;
  late final Offset _offset;

  /// Furniture outlines on screen, nearest last, for tapping.
  final List<(Zone, Path)> targets = [];

  Offset _raw(_V3 v) {
    final px = v.x - _pivot.x, py = v.y - _pivot.y, pz = v.z - _pivot.z;
    final x1 = px * _cy + pz * _sy;
    final z1 = -px * _sy + pz * _cy;
    final y2 = py * math.cos(_pitch) - z1 * math.sin(_pitch);
    final z2 = py * math.sin(_pitch) + z1 * math.cos(_pitch);
    final depth = _dist - z2;
    return Offset(_focal * x1 / depth * 10, -_focal * y2 / depth * 10);
  }

  Offset call(_V3 v) => _raw(v) * _scale + _offset;

  double distanceTo(_V3 v) {
    final dx = v.x - camera.x, dy = v.y - camera.y, dz = v.z - camera.z;
    return dx * dx + dy * dy + dz * dz;
  }

  Path face(List<_V3> corners) => Path()..addPolygon([for (final c in corners) call(c)], true);

  Zone? hit(Offset position) {
    for (final (zone, path) in targets.reversed) {
      if (path.contains(position)) return zone;
    }
    return null;
  }

  Rect boundsOf(Zone zone) => targets
      .where((t) => t.$1 == zone)
      .map((t) => t.$2.getBounds())
      .fold<Rect?>(null, (all, r) => all == null ? r : all.expandToInclude(r))!;
}

// ---------------------------------------------------------------------------
// Painting

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.zones,
    required this.yaw,
    required this.palette,
    required this.dark,
    required this.textStyle,
    required this.textScaler,
    required this.onFrame,
    required this.onOpen,
  });

  final List<SceneZone> zones;
  final double yaw;
  final Palette palette;
  final bool dark;
  final TextStyle textStyle;
  final TextScaler textScaler;
  final ValueChanged<_Projection> onFrame;
  final ValueChanged<Zone> onOpen;

  _Projection? _frame;

  Color _top(Color c) => Color.lerp(c, Colors.white, dark ? 0.10 : 0.35)!;
  Color _side(Color c) => Color.lerp(c, Colors.black, dark ? 0.30 : 0.16)!;

  @override
  void paint(Canvas canvas, Size size) {
    final p = _Projection(size, yaw);
    _frame = p;
    _room(canvas, p);

    final shown = {for (final z in zones) z.zone: z};
    final boxes = <(Zone?, _Box)>[for (final zone in shown.keys) (zone, _layout[zone]!), (null, _counter)]
      ..sort((a, b) => p.distanceTo(b.$2.center).compareTo(p.distanceTo(a.$2.center)));

    for (final (_, box) in boxes) {
      if (box.y == 0) _shadow(canvas, p, box);
    }
    for (final (zone, box) in boxes) {
      final base = zone == null ? palette.card : _tint(zone);
      final ink = zone == null ? palette.control : _ink(zone);
      final outline = _box(canvas, p, box, base, ink);
      if (zone != null) {
        // The spice shelf is thin: its jars count as part of it for a finger.
        p.targets.add((zone, zone == Zone.spices ? _spiceTarget(p, box) : outline));
        _details(canvas, p, zone, box, ink);
      }
      if (zone == null) _cooktop(canvas, p, box);
    }
    // Labels last, so furniture never hides them; lowest anchors first, each pushed up past the ones placed.
    final placed = <Rect>[];
    final labelled = [
      for (final (zone, box) in boxes)
        if (zone != null) (shown[zone]!, box),
    ]..sort((a, b) => _anchor(p, b.$1, b.$2).dy.compareTo(_anchor(p, a.$1, a.$2).dy));
    for (final (info, box) in labelled) {
      placed.add(_label(canvas, p, info, box, placed, size));
    }
    onFrame(p);
  }

  Path _spiceTarget(_Projection p, _Box b) {
    final reach = _Box(b.x, b.y - 0.3, b.z, b.w, b.h + 1.3, b.d);
    return Path()
      ..addPath(p.face([reach.at(0, 0, 1), reach.at(1, 0, 1), reach.at(1, 1, 1), reach.at(0, 1, 1)]), Offset.zero)
      ..addPath(p.face([reach.at(0, 1, 1), reach.at(1, 1, 1), reach.at(1, 1, 0), reach.at(0, 1, 0)]), Offset.zero);
  }

  Color _tint(Zone zone) => palette.zoneTints[zone.index];
  Color _ink(Zone zone) => palette.zoneInks[zone.index];

  void _room(Canvas canvas, _Projection p) {
    final wall = dark ? Color.lerp(palette.card, Colors.white, 0.03)! : Color.lerp(palette.card, palette.sunken, 0.7)!;
    final sideWall = _side(wall);
    final floor = dark ? palette.sunken : Color.lerp(palette.sunken, palette.line, 0.35)!;
    final line = Paint()
      ..color = palette.line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    // Floor, with tiles for depth.
    final floorPath = p.face(const [_V3(0, 0, 0), _V3(_roomW, 0, 0), _V3(_roomW, 0, _roomD), _V3(0, 0, _roomD)]);
    canvas.drawPath(floorPath, Paint()..color = floor);
    for (var x = 1.0; x < _roomW; x += 1.25) {
      canvas.drawLine(p(_V3(x, 0, 0)), p(_V3(x, 0, _roomD)), line);
    }
    for (var z = 1.0; z < _roomD; z += 1.25) {
      canvas.drawLine(p(_V3(0, 0, z)), p(_V3(_roomW, 0, z)), line);
    }

    // Back wall, and the side wall the camera faces: a cut-away room.
    canvas.drawPath(
      p.face(const [_V3(0, 0, 0), _V3(_roomW, 0, 0), _V3(_roomW, _roomH, 0), _V3(0, _roomH, 0)]),
      Paint()..color = wall,
    );
    final rightSide = p.camera.x < _roomW / 2;
    final sx = rightSide ? _roomW : 0.0;
    canvas.drawPath(
      p.face([_V3(sx, 0, 0), _V3(sx, 0, _roomD), _V3(sx, _roomH, _roomD), _V3(sx, _roomH, 0)]),
      Paint()..color = sideWall,
    );
    // Backsplash: a band of tiles behind the counter height.
    final band = Paint()..color = Color.lerp(wall, palette.leafSoft, 0.55)!;
    canvas.drawPath(p.face(const [_V3(0, 2.5, 0), _V3(_roomW, 2.5, 0), _V3(_roomW, 3.3, 0), _V3(0, 3.3, 0)]), band);
    for (var x = 0.5; x < _roomW; x += 0.5) {
      canvas.drawLine(p(_V3(x, 2.5, 0)), p(_V3(x, 3.3, 0)), line);
    }
    // A window on the side wall: light comes in, the room feels lived in.
    final win = [_V3(sx, 2.9, 2.0), _V3(sx, 2.9, 4.6), _V3(sx, 5.0, 4.6), _V3(sx, 5.0, 2.0)];
    canvas.drawPath(p.face(win), Paint()..color = Color.lerp(palette.zoneTints[0], Colors.white, dark ? 0.05 : 0.45)!);
    canvas.drawPath(p.face(win), line..strokeWidth = 2);
    canvas.drawLine(p(_V3(sx, 2.9, 2.9)), p(_V3(sx, 5.0, 2.9)), line);
    canvas.drawLine(p(_V3(sx, 3.95, 1.8)), p(_V3(sx, 3.95, 4.0)), line);
  }

  void _shadow(Canvas canvas, _Projection p, _Box b) {
    const g = 0.25;
    final path = p.face([
      _V3(b.x - g, 0, b.z),
      _V3(b.x + b.w + g, 0, b.z),
      _V3(b.x + b.w + g, 0, b.z + b.d + g * 1.6),
      _V3(b.x - g, 0, b.z + b.d + g * 1.6),
    ]);
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: dark ? 0.35 : 0.12)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
  }

  /// Draws the faces of a box the camera can see; returns its outline on screen.
  Path _box(Canvas canvas, _Projection p, _Box b, Color base, Color ink) {
    final cam = p.camera;
    final edge = Paint()
      ..color = ink.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..strokeJoin = StrokeJoin.round;
    final outline = Path();
    void face(List<_V3> corners, Color color) {
      final path = p.face(corners);
      canvas.drawPath(path, Paint()..color = color);
      canvas.drawPath(path, edge);
      outline.addPath(path, Offset.zero);
    }

    if (cam.x < b.x) face([b.at(0, 0, 0), b.at(0, 0, 1), b.at(0, 1, 1), b.at(0, 1, 0)], _side(base));
    if (cam.x > b.x + b.w) face([b.at(1, 0, 1), b.at(1, 0, 0), b.at(1, 1, 0), b.at(1, 1, 1)], _side(base));
    if (cam.y > b.y + b.h) face([b.at(0, 1, 1), b.at(1, 1, 1), b.at(1, 1, 0), b.at(0, 1, 0)], _top(base));
    if (cam.z > b.z + b.d) face([b.at(0, 0, 1), b.at(1, 0, 1), b.at(1, 1, 1), b.at(0, 1, 1)], base);
    return outline;
  }

  void _seg(Canvas canvas, _Projection p, _V3 a, _V3 b, Paint paint) => canvas.drawLine(p(a), p(b), paint);

  /// Doors, handles and jars: enough detail to recognise each piece of furniture.
  void _details(Canvas canvas, _Projection p, Zone zone, _Box b, Color ink) {
    final seam = Paint()
      ..color = ink.withValues(alpha: 0.55)
      ..strokeWidth = 1.4;
    final handle = Paint()
      ..color = ink
      ..strokeWidth = 3.2
      ..strokeCap = StrokeCap.round;
    switch (zone) {
      case Zone.fridge:
        _seg(canvas, p, b.at(0, 0.68, 1), b.at(1, 0.68, 1), seam);
        _seg(canvas, p, b.at(0.86, 0.74, 1), b.at(0.86, 0.9, 1), handle);
        _seg(canvas, p, b.at(0.86, 0.42, 1), b.at(0.86, 0.62, 1), handle);
      case Zone.freezer:
        _seg(canvas, p, b.at(0, 0.82, 1), b.at(1, 0.82, 1), seam);
        _seg(canvas, p, b.at(0.35, 0.72, 1), b.at(0.65, 0.72, 1), handle);
        _seg(canvas, p, b.at(0.05, 0.12, 1), b.at(0.95, 0.12, 1), seam);
      case Zone.pantry:
        _seg(canvas, p, b.at(0.5, 0.02, 1), b.at(0.5, 0.98, 1), seam);
        _seg(canvas, p, b.at(0.03, 0.5, 1), b.at(0.97, 0.5, 1), seam);
        _seg(canvas, p, b.at(0.44, 0.62, 1), b.at(0.44, 0.7, 1), handle);
        _seg(canvas, p, b.at(0.56, 0.62, 1), b.at(0.56, 0.7, 1), handle);
      case Zone.spices:
        // Four jars standing on the shelf.
        for (var i = 0; i < 4; i++) {
          final jar = _Box(b.x + 0.25 + i * 0.6, b.y + b.h, b.z + 0.25, 0.4, 0.62, 0.42);
          final colors = [palette.chili, palette.mango, palette.leaf, palette.mangoInk];
          _box(canvas, p, jar, Color.lerp(_tint(zone), colors[i], 0.45)!, ink);
          final lid = _Box(jar.x, jar.y + jar.h, jar.z, jar.w, 0.12, jar.d);
          _box(canvas, p, lid, ink, ink);
        }
        // Brackets under the shelf.
        _seg(canvas, p, b.at(0.12, 0, 0), b.at(0.12, -1.6, 0), seam);
        _seg(canvas, p, b.at(0.88, 0, 0), b.at(0.88, -1.6, 0), seam);
    }
  }

  void _cooktop(Canvas canvas, _Projection p, _Box b) {
    final ring = Paint()
      ..color = palette.control
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final (u, t) in [(0.3, 0.3), (0.7, 0.62)]) {
      final c = b.at(u, 1, t);
      final pts = [
        for (var a = 0; a < 16; a++)
          _V3(c.x + 0.24 * math.cos(a * math.pi / 8), c.y, c.z + 0.24 * math.sin(a * math.pi / 8)),
      ];
      canvas.drawPath(p.face(pts), ring);
    }
  }

  Offset _anchor(_Projection p, SceneZone info, _Box b) =>
      p(b.at(0.5, 1, 1) + _V3(0, info.zone == Zone.spices ? 0.95 : 0.15, 0));

  Rect _label(Canvas canvas, _Projection p, SceneZone info, _Box b, List<Rect> placed, Size size) {
    final anchor = _anchor(p, info, b);
    final text = TextPainter(
      text: TextSpan(
        text: info.zone.label,
        style: textStyle.copyWith(color: palette.ink, fontWeight: FontWeight.w600),
        children: [
          TextSpan(
            text: '  ${info.count}',
            style: textStyle.copyWith(color: _ink(info.zone), fontWeight: FontWeight.w800),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler.clamp(maxScaleFactor: 1.3),
      maxLines: 1,
    )..layout();
    const padX = 10.0, padY = 5.0;
    final width = text.width + 2 * padX, height = text.height + 2 * padY;
    var rect = Rect.fromCenter(center: anchor.translate(0, -height / 2 - 6), width: width, height: height);
    // Stay inside the canvas, then climb above any label already there.
    rect = rect.shift(
      Offset((4 - rect.left).clamp(0, double.infinity) - (rect.right - size.width + 4).clamp(0, double.infinity), 0),
    );
    // The urgent badge sits on the label's top-right corner: it counts as part of the label.
    Rect reach(Rect r) => info.urgent > 0 ? Rect.fromLTRB(r.left, r.top - 12, r.right + 12, r.bottom) : r;
    for (var moved = true; moved;) {
      moved = false;
      for (final other in placed) {
        if (other.inflate(3).overlaps(reach(rect))) {
          rect = rect.shift(Offset(0, other.top - 4 - rect.bottom));
          moved = true;
        }
      }
    }
    if (reach(rect).top < 2) rect = rect.shift(Offset(0, 2 - reach(rect).top));
    final pill = RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2));
    canvas.drawRRect(
      pill.shift(const Offset(0, 2)),
      Paint()..color = Colors.black.withValues(alpha: dark ? 0.4 : 0.10),
    );
    canvas.drawRRect(pill, Paint()..color = palette.card);
    canvas.drawRRect(
      pill,
      Paint()
        ..color = _ink(info.zone).withValues(alpha: 0.5)
        ..style = PaintingStyle.stroke,
    );
    text.paint(canvas, Offset(rect.left + padX, rect.top + padY));
    // A pointer from the label down to the furniture.
    canvas.drawLine(
      rect.bottomCenter,
      anchor,
      Paint()
        ..color = _ink(info.zone).withValues(alpha: 0.6)
        ..strokeWidth = 1.2,
    );

    if (info.urgent > 0) {
      final badge = TextPainter(
        text: TextSpan(
          text: '${info.urgent}',
          style: textStyle.copyWith(color: palette.ground, fontWeight: FontWeight.w800, fontSize: 12),
        ),
        textDirection: TextDirection.ltr,
        textScaler: TextScaler.noScaling,
      )..layout();
      final r = math.max(10.0, badge.width / 2 + 5);
      final c = rect.topRight.translate(-2, 2);
      canvas.drawCircle(c, r + 2, Paint()..color = palette.card);
      canvas.drawCircle(c, r, Paint()..color = palette.chili);
      badge.paint(canvas, c - Offset(badge.width / 2, badge.height / 2));
    }
    return reach(rect);
  }

  @override
  bool shouldRepaint(_ScenePainter old) =>
      old.yaw != yaw ||
      old.palette != palette ||
      old.dark != dark ||
      !_same(old.zones, zones) ||
      old.textStyle != textStyle;

  bool _same(List<SceneZone> a, List<SceneZone> b) =>
      a.length == b.length && [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((s) => s);

  @override
  SemanticsBuilderCallback get semanticsBuilder => (size) {
    final frame = _frame ?? _Projection(size, yaw);
    if (_frame == null) {
      // Semantics can be asked before the first paint: lay the furniture out without drawing.
      for (final z in zones) {
        final b = _layout[z.zone]!;
        frame.targets.add((z.zone, frame.face([b.at(0, 0, 1), b.at(1, 0, 1), b.at(1, 1, 1), b.at(0, 1, 1)])));
      }
    }
    return [
      for (final z in zones)
        CustomPainterSemantics(
          key: ValueKey(z.zone),
          rect: frame.boundsOf(z.zone),
          properties: SemanticsProperties(
            label: z.semanticLabel,
            hint: 'Ouvrir',
            button: true,
            textDirection: TextDirection.ltr,
            onTap: () => onOpen(z.zone),
          ),
        ),
    ];
  };

  @override
  bool shouldRebuildSemantics(_ScenePainter old) => shouldRepaint(old);
}
