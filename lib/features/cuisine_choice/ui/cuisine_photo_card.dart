import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../domain/cuisine.dart';

/// A country by the look of its table: its photo and its name.
class CuisinePhotoCard extends StatelessWidget {
  const CuisinePhotoCard({super.key, required this.cuisine, required this.onTap, this.favourite = false, this.caption});

  final Cuisine cuisine;
  final VoidCallback onTap;
  final bool favourite;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final photo = cuisine.photo ?? cuisine.specialites.map((s) => s.photo).nonNulls.firstOrNull;
    return Material(
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      color: context.palette.hero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null)
            LayoutBuilder(
              builder: (context, box) => DishPhoto(photo: photo, aspectRatio: box.maxWidth / box.maxHeight, radius: 0),
            ),
          const DecoratedBox(decoration: BoxDecoration(gradient: photoShade)),
          Padding(
            padding: const EdgeInsets.all(10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (favourite)
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: Container(
                      padding: const EdgeInsets.all(7),
                      decoration: const BoxDecoration(color: Color(0x73000000), shape: BoxShape.circle),
                      child: Icon(
                        Icons.favorite,
                        size: 16,
                        color: Colors.white,
                        semanticLabel: context.t('Cuisine préférée', 'Favourite cuisine'),
                      ),
                    ),
                  ),
                const Spacer(),
                Text(
                  cuisine.nomIn(context.lang),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                ),
                if (caption case final caption?)
                  Text(caption, style: theme.textTheme.labelMedium?.copyWith(color: const Color(0xE6FFFFFF))),
              ],
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: InkWell(onTap: onTap),
          ),
        ],
      ),
    );
  }
}
