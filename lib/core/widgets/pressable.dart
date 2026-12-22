import 'package:flutter/material.dart';

/// Gives way a little under the finger, then springs back. The tap itself stays with the child's own button.
class Pressable extends StatefulWidget {
  const Pressable({super.key, required this.child, this.scale = 0.965});

  final Widget child;
  final double scale;

  @override
  State<Pressable> createState() => _PressableState();
}

class _PressableState extends State<Pressable> {
  Offset? _down;

  void _set(Offset? position) {
    if ((position == null) != (_down == null)) setState(() => _down = position);
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (e) => _set(e.position),
    onPointerUp: (_) => _set(null),
    onPointerCancel: (_) => _set(null),
    // The finger is scrolling, not pressing.
    onPointerMove: (e) {
      if (_down case final start? when (e.position - start).distance > 10) _set(null);
    },
    child: AnimatedScale(
      scale: _down == null || MediaQuery.disableAnimationsOf(context) ? 1 : widget.scale,
      duration: Duration(milliseconds: _down == null ? 260 : 90),
      curve: _down == null ? Curves.easeOutBack : Curves.easeOut,
      child: widget.child,
    ),
  );
}
