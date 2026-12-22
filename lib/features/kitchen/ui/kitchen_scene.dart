import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../ingredients/domain/ingredient.dart';
import 'kitchen_room.g.dart';

/// What the scene shows for one storage zone.
@immutable
class SceneZone {
  const SceneZone({required this.zone, required this.count, this.soon = 0, this.expired = 0});

  final Zone zone;
  final int count;

  /// Items close to their date (mango dot) and items past it (red dot).
  final int soon;
  final int expired;

  int get urgent => soon + expired;

  String semanticLabel([Lang lang = Lang.fr]) {
    final s = count > 1 ? 's' : '';
    final items = count == 0 ? lang.t('vide', 'empty') : lang.t('$count ingrédient$s', '$count ingredient$s');
    final late = expired == 0 ? '' : lang.t(', $expired périmé${expired > 1 ? 's' : ''}', ', $expired expired');
    final close = soon == 0 ? '' : lang.t(', $soon à utiliser vite', ', $soon to use soon');
    return '${zone.labelIn(lang)}${lang.t(' : ', ': ')}$items$late$close';
  }

  @override
  bool operator ==(Object other) =>
      other is SceneZone &&
      other.zone == zone &&
      other.count == count &&
      other.soon == soon &&
      other.expired == expired;

  @override
  int get hashCode => Object.hash(zone, count, soon, expired);
}

/// The person's kitchen as a real 3D room: 21 rendered angles (tool/studio3d), one layer per appliance they own and
/// doors that open. Drag sideways to turn the room; tap a piece of furniture to open it.
class KitchenScene extends StatefulWidget {
  const KitchenScene({super.key, required this.zones, required this.onOpen, this.appliances = const []});

  final List<SceneZone> zones;
  final ValueChanged<Zone> onOpen;

  /// Catalog ids of the appliances the person has (`KitchenConfig.equipement`).
  final List<String> appliances;

  @override
  State<KitchenScene> createState() => _KitchenSceneState();
}

class _KitchenSceneState extends State<KitchenScene> with TickerProviderStateMixin {
  static const _rest = 10.0;
  static const _last = kitchenFrames - 1.0;

  /// Position on the ring of angles, moved by the finger, the intro and the turn towards a door.
  late final AnimationController _turn = AnimationController(vsync: this, value: _rest, upperBound: _last);
  late final AnimationController _door = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));
  final _images = <String, ui.Image>{};
  bool _started = false;
  bool _failed = false;
  Zone? _opening;

  int get _frame => _turn.value.round().clamp(0, kitchenFrames - 1);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    unawaited(_loadAll());
    // One orchestrated moment: the room settles into place, unless the person asked for less motion.
    if (!MediaQuery.disableAnimationsOf(context)) {
      _turn.value = 3;
      _turn.animateTo(_rest, duration: const Duration(milliseconds: 1100), curve: Curves.easeOutCubic);
    }
  }

  @override
  void didUpdateWidget(KitchenScene old) {
    super.didUpdateWidget(old);
    if (!listEquals(old.appliances, widget.appliances)) unawaited(_loadLayers());
  }

  @override
  void dispose() {
    _turn.dispose();
    _door.dispose();
    for (final image in _images.values) {
      image.dispose();
    }
    super.dispose();
  }

  /// The resting angle first, then its neighbours outwards, then the doors.
  Future<void> _loadAll() async {
    final order = [for (var i = 0; i < kitchenFrames; i++) i]
      ..sort((a, b) => (a - _rest).abs().compareTo((b - _rest).abs()));
    await _load('f${order.first}');
    await _loadLayers();
    for (final i in order.skip(1)) {
      await _load('f$i');
    }
    for (final door in kitchenDoors.keys) {
      await _load(door);
    }
  }

  Future<void> _loadLayers() => Future.wait([
    for (final id in kitchenLayers.keys)
      if (widget.appliances.contains(id)) _load(id),
  ]);

  Future<void> _load(String name) async {
    if (!mounted || _images.containsKey(name)) return;
    try {
      final buffer = await rootBundle.loadBuffer('assets/kitchen/$name.webp');
      final codec = await ui.instantiateImageCodecFromBuffer(buffer);
      final image = (await codec.getNextFrame()).image;
      codec.dispose();
      if (!mounted || _images.containsKey(name)) return image.dispose();
      setState(() => _images[name] = image);
    } catch (error) {
      // The furniture stays reachable through its labels and the chips below.
      debugPrint('kitchen picture $name: $error');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _dragEnd(DragEndDetails details) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    final target = (_turn.value - details.velocity.pixelsPerSecond.dx / 260).clamp(0.0, _last);
    if ((target - _turn.value).abs() < 0.5) return;
    _turn.animateTo(target, duration: const Duration(milliseconds: 520), curve: Curves.easeOutCubic);
  }

  /// The room turns to the furniture, its door opens, then the content shows. Straight to it with less motion.
  Future<void> _open(Zone zone) async {
    if (_opening != null) return;
    if (MediaQuery.disableAnimationsOf(context)) return widget.onOpen(zone);
    _opening = zone;
    unawaited(HapticFeedback.selectionClick());
    final focus = kitchenFocus[zone.id]!.toDouble();
    final distance = (focus - _turn.value).abs();
    if (distance > 0.01) {
      await _turn.animateTo(
        focus,
        duration: Duration(milliseconds: 140 + (distance * 28).round()),
        curve: Curves.easeInOutCubic,
      );
    }
    if (!mounted) return;
    if (kitchenDoors.containsKey('porte_${zone.id}')) await _door.forward(from: 0);
    if (!mounted) return;
    widget.onOpen(zone);
    // Closes again behind the sheet, ready for the next visit.
    await _door.reverse();
    _opening = null;
  }

  @override
  Widget build(BuildContext context) => AspectRatio(
    aspectRatio: kitchenAspect,
    child: LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onTapUp: (details) {
          final p = details.localPosition;
          final zone = _hit(Offset(p.dx / box.maxWidth, p.dy / box.maxHeight));
          if (zone != null) _open(zone);
        },
        onHorizontalDragStart: (_) => _turn.stop(),
        onHorizontalDragUpdate: (details) {
          if (_opening == null) _turn.value -= details.delta.dx / box.maxWidth * _last * 1.15;
        },
        onHorizontalDragEnd: _dragEnd,
        child: AnimatedBuilder(
          animation: Listenable.merge([_turn, _door]),
          builder: (context, child) => CustomPaint(
            painter: _RoomPainter(
              zones: widget.zones,
              appliances: widget.appliances,
              images: _images,
              loaded: _images.length,
              failed: _failed,
              frame: _frame,
              opening: _opening,
              door: _door.value,
              palette: context.palette,
              textStyle: Theme.of(context).textTheme.labelLarge!,
              textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.4),
              onOpen: widget.onOpen,
              lang: context.lang,
            ),
            child: child,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    ),
  );

  Zone? _hit(Offset p) {
    // Nearest furniture first: the pantry and the fridge stand in front of the shelves.
    for (final zone in const [Zone.pantry, Zone.freezer, Zone.fridge, Zone.spices]) {
      if (!widget.zones.any((z) => z.zone == zone)) continue;
      final path = _outline(zone, _frame, const Size(1, 1));
      // Small targets get a finger's margin.
      if (path.contains(p) || (zone == Zone.spices && path.getBounds().inflate(0.03).contains(p))) return zone;
    }
    return null;
  }
}

Path _outline(Zone zone, int frame, Size size) {
  final p = kitchenOutlines[zone.id]![frame];
  return Path()
    ..addPolygon([for (var i = 0; i < p.length; i += 2) Offset(p[i] * size.width, p[i + 1] * size.height)], true);
}

class _RoomPainter extends CustomPainter {
  const _RoomPainter({
    required this.zones,
    required this.appliances,
    required this.images,
    required this.loaded,
    required this.failed,
    required this.frame,
    required this.opening,
    required this.door,
    required this.palette,
    required this.textStyle,
    required this.textScaler,
    required this.onOpen,
    required this.lang,
  });

  final List<SceneZone> zones;
  final List<String> appliances;
  final Map<String, ui.Image> images;

  /// How many pictures are in memory: the map itself is shared, so this is what tells a repaint is due.
  final int loaded;
  final bool failed;
  final int frame;
  final Zone? opening;
  final double door;
  final Palette palette;
  final TextStyle textStyle;
  final TextScaler textScaler;
  final ValueChanged<Zone> onOpen;
  final Lang lang;

  static const _onIsland = ['mijoteuse', 'riz_cuiseur', 'autocuiseur', 'robot'];

  /// Hidden by the door once it swings in front of them.
  static const _behindDoor = {
    Zone.fridge: {'air_fryer', 'mixeur'},
    Zone.pantry: {'grille_pain'},
  };

  /// The picture of this angle or, while it loads, of the closest one already there.
  int? get _shown {
    int? best;
    for (var i = 0; i < kitchenFrames; i++) {
      if (images.containsKey('f$i') && (best == null || (i - frame).abs() < (best - frame).abs())) best = i;
    }
    return best;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shown = _shown;
    if (shown == null) {
      _placeholder(canvas, size);
    } else {
      final paint = Paint()..filterQuality = FilterQuality.medium;
      final image = images['f$shown']!;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        Offset.zero & size,
        paint,
      );
      final scale = size.width / kitchenPictureWidth;
      final steps = shown == kitchenFocus[opening?.id] && door > 0 ? kitchenDoors['porte_${opening!.id}'] : null;
      final step = steps == null ? 0 : (door * steps.length).ceil().clamp(1, steps.length);
      void appliance(String id) => _layer(canvas, images[id], kitchenLayers[id]![shown], scale, paint);
      // From the back of the room to the front: along the walls, the open door, then the island.
      for (final id in kitchenLayers.keys.where((id) => appliances.contains(id) && !_onIsland.contains(id))) {
        if (step < 2 || !(_behindDoor[opening]?.contains(id) ?? false)) appliance(id);
      }
      if (steps != null) _layer(canvas, images['porte_${opening!.id}'], steps[step - 1], scale, paint);
      _onIsland.where(appliances.contains).forEach(appliance);
    }
    if (door == 0) {
      for (final z in zones) {
        _label(canvas, size, z);
      }
    }
  }

  void _layer(Canvas canvas, ui.Image? atlas, List<int> at, double scale, Paint paint) {
    if (atlas == null) return;
    final [ax, ay, x, y, w, h] = at;
    canvas.drawImageRect(
      atlas,
      Rect.fromLTWH(ax * 1.0, ay * 1.0, w * 1.0, h * 1.0),
      Rect.fromLTWH(x * scale, y * scale, w * scale, h * scale),
      paint,
    );
  }

  /// Loading, or a picture that could not be read: the furniture as plain shapes, already usable.
  void _placeholder(Canvas canvas, Size size) {
    for (final z in zones) {
      canvas.drawPath(_outline(z.zone, frame, size), Paint()..color = failed ? palette.leafSoft : palette.sunken);
    }
  }

  void _label(Canvas canvas, Size size, SceneZone z) {
    final text = TextPainter(
      text: TextSpan(
        text: '${z.zone.labelIn(lang)}  ',
        style: textStyle.copyWith(fontSize: 12.5, height: 1.1, color: palette.ink, fontWeight: FontWeight.w600),
        children: [
          TextSpan(
            text: '${z.count}',
            style: TextStyle(color: palette.leaf, fontWeight: FontWeight.w800),
          ),
        ],
      ),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
      maxLines: 1,
    )..layout();
    final bounds = _outline(z.zone, frame, size).getBounds();
    final dot = z.urgent > 0 ? 13.0 : 0.0;
    final w = text.width + 20 + dot, h = text.height + 11;
    final cx = bounds.center.dx.clamp(w / 2 + 2, size.width - w / 2 - 2);
    final cy = z.zone == Zone.spices ? bounds.top - h * 0.75 : bounds.center.dy;
    final pill = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset(cx, cy), width: w, height: h),
      Radius.circular(h / 2),
    );
    canvas
      ..drawShadow(Path()..addRRect(pill), const Color(0x66000000), 3, false)
      ..drawRRect(pill, Paint()..color = palette.card.withValues(alpha: 0.95));
    text.paint(canvas, Offset(pill.left + 10, cy - text.height / 2));
    if (dot > 0) {
      canvas.drawCircle(
        Offset(pill.right - 13, cy),
        4.5,
        Paint()..color = z.expired > 0 ? palette.chili : palette.mango,
      );
    }
    text.dispose();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (size) => [
        for (final z in zones)
          CustomPainterSemantics(
            rect: _outline(z.zone, frame, size).getBounds(),
            properties: SemanticsProperties(
              label: z.semanticLabel(lang),
              button: true,
              textDirection: TextDirection.ltr,
              onTap: () => onOpen(z.zone),
            ),
          ),
      ];

  @override
  bool shouldRepaint(_RoomPainter old) =>
      old.frame != frame ||
      old.loaded != loaded ||
      old.failed != failed ||
      old.door != door ||
      old.opening != opening ||
      old.palette != palette ||
      old.lang != lang ||
      old.textScaler != textScaler ||
      !listEquals(old.appliances, appliances) ||
      !listEquals(old.zones, zones);

  @override
  bool shouldRebuildSemantics(_RoomPainter old) =>
      old.frame != frame || old.lang != lang || !listEquals(old.zones, zones);
}
