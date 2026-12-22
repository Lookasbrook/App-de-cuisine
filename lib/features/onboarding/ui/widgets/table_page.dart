import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/theme.dart';
import '../../../../core/widgets/living_photo.dart';

/// The frame of the first screens: a dish across the top, the page sliding over it like a tablecloth.
class TablePage extends StatelessWidget {
  const TablePage({super.key, required this.photo, required this.child, this.over, this.share = 0.4});

  final String photo;

  /// Laid on the photo, above the page's edge.
  final Widget? over;
  final Widget child;

  /// Part of the screen's height given to the photo.
  final double share;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final top = math.max(150.0, size.height * share);
    return AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: top + 32,
              child: LivingPhoto(
                photo: photo,
                steam: true,
                aspectRatio: size.width / (top + 32),
                radius: 0,
                shade: true,
              ),
            ),
            if (over case final over?) Positioned(left: 24, right: 24, bottom: size.height - top + 18, child: over),
            Positioned.fill(
              child: SingleChildScrollView(
                child: Padding(
                  padding: EdgeInsets.only(top: top),
                  child: Container(
                    width: double.infinity,
                    constraints: BoxConstraints(minHeight: size.height - top),
                    decoration: BoxDecoration(
                      color: context.palette.ground,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
                    ),
                    child: SafeArea(
                      top: false,
                      child: Align(
                        alignment: Alignment.topCenter,
                        heightFactor: 1,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 460),
                          child: Padding(padding: const EdgeInsets.fromLTRB(24, 28, 24, 20), child: child),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
