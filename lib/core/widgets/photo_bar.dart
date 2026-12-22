import 'package:flutter/material.dart';

/// Back, readable on any photo.
class PhotoBackButton extends StatelessWidget {
  const PhotoBackButton({super.key});

  @override
  Widget build(BuildContext context) => Center(
    child: IconButton(
      tooltip: MaterialLocalizations.of(context).backButtonTooltip,
      style: IconButton.styleFrom(backgroundColor: const Color(0x73000000), foregroundColor: Colors.white),
      onPressed: () => Navigator.maybePop(context),
      icon: const BackButtonIcon(),
    ),
  );
}

/// The title of a photo bar: on the page's own margin while the photo is open, beside the back button once folded.
class PhotoTitleBar extends StatelessWidget {
  const PhotoTitleBar({
    super.key,
    required this.title,
    required this.background,
    required this.expandedHeight,
    this.end = 16,
    this.margin = 16,
  });

  final String title;
  final Widget background;
  final double expandedHeight;
  final double end;
  final double margin;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final top = MediaQuery.paddingOf(context).top;
      final open = ((box.maxHeight - top - kToolbarHeight) / (expandedHeight - kToolbarHeight)).clamp(0.0, 1.0);
      return FlexibleSpaceBar(
        stretchModes: const [StretchMode.zoomBackground],
        titlePadding: EdgeInsetsDirectional.fromSTEB(
          Navigator.canPop(context) ? 64 + (margin - 64) * open : margin,
          0,
          end,
          14,
        ),
        expandedTitleScale: 1.5,
        title: Semantics(
          header: true,
          child: Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.white, height: 1.15),
          ),
        ),
        background: background,
      );
    },
  );
}
