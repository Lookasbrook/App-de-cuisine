import 'package:flutter/material.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/widgets/ui.dart';
import '../domain/cuisine.dart';

/// A country by the look of its table: its photo, its flag, its name.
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
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      color: context.palette.hero,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (photo != null)
            LayoutBuilder(
              builder: (context, box) =>
                  DishPhoto(photo: photo, aspectRatio: box.maxWidth / box.maxHeight, radius: 0, flag: cuisine.drapeau),
            ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.3, 1],
                colors: [Color(0x14000000), Color(0xCC000000)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (favourite)
                  Align(
                    alignment: AlignmentDirectional.topEnd,
                    child: CircleAvatar(
                      radius: 13,
                      backgroundColor: context.palette.leaf,
                      child: Icon(
                        Icons.favorite,
                        size: 14,
                        color: context.palette.onLeaf,
                        semanticLabel: context.t('Cuisine préférée', 'Favourite cuisine'),
                      ),
                    ),
                  ),
                const Spacer(),
                Row(
                  spacing: 7,
                  children: [
                    ExcludeSemantics(
                      child: Text(
                        cuisine.drapeau.isEmpty ? '🍽️' : cuisine.drapeau,
                        style: const TextStyle(fontSize: 18),
                      ),
                    ),
                    Expanded(
                      child: Text(
                        cuisine.nomIn(context.lang),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(color: Colors.white, height: 1.15),
                      ),
                    ),
                  ],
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
