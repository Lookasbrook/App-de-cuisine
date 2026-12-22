import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';

/// The frame of the first screens: the scene at night, then words straight on it, or a sheet when there is a form.
class TablePage extends StatelessWidget {
  const TablePage({
    super.key,
    required this.stage,
    required this.child,
    this.over,
    this.share = 0.4,
    this.sheet = false,
  });

  final Widget stage;

  /// At the top left, above the stage.
  final Widget? over;
  final Widget child;

  /// Part of the screen's height given to the stage.
  final double share;
  final bool sheet;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final size = MediaQuery.sizeOf(context);
    final top = math.max(170.0, size.height * share);
    final body = SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Padding(padding: EdgeInsets.fromLTRB(24, sheet ? 28 : 30, 24, 20), child: child),
        ),
      ),
    );
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: p.hero,
        body: SingleChildScrollView(
          child: Column(
            children: [
              SizedBox(
                height: top,
                child: SafeArea(
                  bottom: false,
                  child: Stack(
                    children: [
                      Positioned.fill(child: stage),
                      if (over case final over?) PositionedDirectional(start: 24, top: 12, child: over),
                    ],
                  ),
                ),
              ),
              if (sheet)
                Container(
                  width: double.infinity,
                  constraints: BoxConstraints(minHeight: size.height - top),
                  decoration: BoxDecoration(
                    color: p.ground,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: body,
                )
              else
                body,
            ],
          ),
        ),
      ),
    );
  }
}
