import 'package:flutter/material.dart';

/// The logo: a bowl and what rises from it, two shapes and two colours. Same numbers as tool/make_icon.py, on a
/// board of 100 by 100.
class MarkPainter extends CustomPainter {
  const MarkPainter({this.tile = false});

  /// On the green square of the app icon.
  final bool tile;

  static const green = Color(0xFF1E5B45);
  static const cream = Color(0xFFFFFCF4);
  static const mango = Color(0xFFF8B242);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..translate((size.width - size.shortestSide) / 2, (size.height - size.shortestSide) / 2)
      ..scale(size.shortestSide / 100);
    if (tile) canvas.drawRect(const Rect.fromLTRB(0, 0, 100, 100), Paint()..color = green);
    canvas
      ..save()
      ..clipRect(const Rect.fromLTRB(0, 0, 100, 43.8))
      ..drawCircle(const Offset(59, 43.8), 22, Paint()..color = mango)
      ..restore()
      ..clipRect(const Rect.fromLTRB(0, 47.2, 100, 100))
      ..drawCircle(const Offset(50, 45.5), 34, Paint()..color = cream)
      ..restore();
  }

  @override
  bool shouldRepaint(MarkPainter old) => old.tile != tile;
}
