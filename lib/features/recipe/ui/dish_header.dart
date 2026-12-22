import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/photo_bar.dart';

/// The dish across the whole width, steaming; it folds into a bar with its name as the page scrolls.
class DishHeader extends StatelessWidget {
  const DishHeader({
    super.key,
    required this.title,
    required this.photo,
    required this.steam,
    this.heroTag,
    this.actions = const [],
  });

  final String title;
  final String? photo;
  final bool steam;
  final String? heroTag;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final grown = MediaQuery.textScalerOf(context).scale(30) - 30;
    final height = photo == null ? 230.0 : math.min(size.width, size.height * 0.4);
    final picture = LayoutBuilder(
      builder: (context, box) => LivingPhoto(
        photo: photo,
        steam: steam,
        aspectRatio: box.maxWidth / math.max(box.maxHeight, 1),
        radius: 0,
        shade: true,
      ),
    );
    return SliverAppBar(
      pinned: true,
      stretch: true,
      expandedHeight: height + grown,
      backgroundColor: context.palette.hero,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      leading: Navigator.canPop(context) ? const PhotoBackButton() : null,
      actions: [...actions, const SizedBox(width: 8)],
      flexibleSpace: PhotoTitleBar(
        title: title,
        expandedHeight: height + grown,
        end: 56,
        margin: 16,
        background: heroTag == null ? picture : Hero(tag: heroTag!, child: picture),
      ),
    );
  }
}
