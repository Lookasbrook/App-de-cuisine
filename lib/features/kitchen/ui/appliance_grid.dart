import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';

/// The rendered picture of an appliance; a drawn one for those the person added themselves.
class ApplianceImage extends StatelessWidget {
  const ApplianceImage(this.id, {super.key, this.size = 84});

  final String id;
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/appliances/$id.webp',
    width: size,
    height: size,
    cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
    excludeFromSemantics: true, // the name sits right below
    errorBuilder: (context, _, _) => SizedBox.square(
      dimension: size,
      child: Center(
        child: LeadIcon(icon: Icons.blender_outlined, color: context.palette.leaf),
      ),
    ),
  );
}

typedef ApplianceChoice = ({String id, String name});

/// Appliances to pick by their look: a picture, its name, a check once chosen.
class ApplianceGrid extends StatelessWidget {
  const ApplianceGrid({
    super.key,
    required this.choices,
    required this.selected,
    required this.onToggle,
    this.fadeOthers = false,
  });

  /// In one's own kitchen: what is not there steps back. Not while choosing, where everything is on offer.
  final bool fadeOthers;

  final List<ApplianceChoice> choices;
  final Set<String> selected;
  final void Function(String id, bool on) onToggle;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      const gap = 10.0;
      // Fewer, wider tiles when the text is enlarged, so that names keep fitting.
      final wanted = 108 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7);
      final columns = ((box.maxWidth + gap) / (wanted + gap)).floor().clamp(2, 6);
      final width = (box.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final choice in choices)
            SizedBox(
              width: width,
              child: _ApplianceTile(
                choice: choice,
                selected: selected.contains(choice.id),
                faded: fadeOthers && !selected.contains(choice.id),
                imageSize: (width - 20).clamp(56, 120),
                onToggle: (on) => onToggle(choice.id, on),
              ),
            ),
        ],
      );
    },
  );
}

class _ApplianceTile extends StatelessWidget {
  const _ApplianceTile({
    required this.choice,
    required this.selected,
    required this.faded,
    required this.imageSize,
    required this.onToggle,
  });

  final ApplianceChoice choice;
  final bool selected;
  final bool faded;
  final double imageSize;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 220);
    return Semantics(
      button: true,
      selected: selected,
      child: AnimatedContainer(
        duration: duration,
        curve: Curves.easeOutCubic,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: faded ? p.card.withValues(alpha: 0) : p.card,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: () {
              HapticFeedback.selectionClick();
              onToggle(!selected);
            },
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 6, 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 4,
                      children: [
                        AnimatedScale(
                          scale: selected ? 1 : 0.92,
                          duration: duration,
                          curve: Curves.easeOutBack,
                          child: AnimatedOpacity(
                            opacity: faded ? 0.5 : 1,
                            duration: duration,
                            child: ApplianceImage(choice.id, size: imageSize),
                          ),
                        ),
                        // Two lines reserved: tiles of a row stay the same height.
                        ConstrainedBox(
                          constraints: BoxConstraints(minHeight: MediaQuery.textScalerOf(context).scale(34)),
                          child: Center(
                            child: Text(
                              choice.name,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.labelLarge
                                  ?.copyWith(fontSize: 13, height: 1.2, color: faded ? p.muted : p.ink),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (selected)
                  PositionedDirectional(top: 7, end: 7, child: Icon(Icons.check_circle, size: 22, color: p.leaf)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
