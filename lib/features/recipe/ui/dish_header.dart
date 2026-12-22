import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/living_photo.dart';
import '../../../core/widgets/photo_bar.dart';
import '../../ingredients/ui/ingredient_image.dart';

/// The dish across the whole width, steaming; it folds into a bar with its name as the page scrolls.
class DishHeader extends StatelessWidget {
  const DishHeader({
    super.key,
    required this.title,
    required this.photo,
    required this.steam,
    this.flag,
    this.heroTag,
    this.actions = const [],
  });

  final String title;
  final String? photo;
  final bool steam;
  final String? flag;
  final String? heroTag;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final grown = MediaQuery.textScalerOf(context).scale(30) - 30;
    final height = photo == null ? 230.0 : math.min(size.width * 1.02, size.height * 0.48);
    final picture = LayoutBuilder(
      builder: (context, box) => LivingPhoto(
        photo: photo,
        steam: steam,
        flag: flag,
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
        margin: 20,
        background: heroTag == null ? picture : Hero(tag: heroTag!, child: picture),
      ),
    );
  }
}

/// What the dish is made of, sliding out from under its photo one bowl after the other.
class IngredientParade extends StatefulWidget {
  const IngredientParade({super.key, required this.ids, required this.total});

  /// Only ingredients that ship an image.
  final List<String> ids;

  /// Every ingredient of the dish, pictured or not.
  final int total;

  @override
  State<IngredientParade> createState() => _IngredientParadeState();
}

class _IngredientParadeState extends State<IngredientParade> with SingleTickerProviderStateMixin {
  static const _bowl = 58.0;

  late final AnimationController _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    MediaQuery.disableAnimationsOf(context) ? _out.value = 1 : _out.forward();
  }

  @override
  void dispose() {
    _out.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: LayoutBuilder(
      builder: (context, box) {
        final room = ((box.maxWidth + 8) / (_bowl + 8)).floor();
        final pictured = widget.ids.length;
        final whole = widget.total == pictured && pictured <= room;
        final count = whole ? pictured : math.min(pictured, math.max(0, room - 1));
        return SizedBox(
          height: _bowl,
          child: Row(
            spacing: 8,
            children: [
              for (var i = 0; i < (whole ? count : count + 1); i++)
                AnimatedBuilder(
                  animation: _out,
                  child: i < count
                      ? IngredientBowl(id: widget.ids[i], size: _bowl)
                      : CircleAvatar(
                          radius: _bowl / 2,
                          backgroundColor: context.palette.sunken,
                          child: Text(
                            '+${widget.total - count}',
                            textScaler: TextScaler.noScaling,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                  builder: (context, child) {
                    // The photo lands first, then the bowls follow.
                    final from = 0.22 + 0.075 * i;
                    final raw = ((_out.value - from) / 0.36).clamp(0.0, 1.0);
                    final t = Curves.easeOutBack.transform(raw);
                    return Opacity(
                      opacity: math.min(1, raw * 3),
                      child: Transform.translate(
                        offset: Offset(0, -64 * (1 - t)),
                        child: Transform.rotate(
                          angle: (1 - t) * -0.7,
                          child: Transform.scale(scale: 0.5 + 0.5 * t, child: child),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ),
        );
      },
    ),
  );
}
