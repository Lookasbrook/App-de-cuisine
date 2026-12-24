import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../auth/auth_providers.dart';
import '../data/rating_repository.dart';
import '../domain/rating.dart';

/// « ★ 4,8 (12) ». Takes no room while nobody has rated the recipe, or when the average can't be loaded.
class RatingLine extends ConsumerWidget {
  const RatingLine({super.key, required this.recipeId});

  final String recipeId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summary = ref.watch(ratingSummaryProvider(recipeId)).value ?? RatingSummary.none;
    if (summary.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        summary.labelIn(context.lang),
        semanticsLabel: summary.spokenIn(context.lang),
        style: Theme.of(context).textTheme.titleMedium?.copyWith(color: context.palette.mangoInk),
      ),
    );
  }
}

/// Five stars to tap. The person's own rating stays shown, and one tap changes it.
class RateRecipe extends ConsumerStatefulWidget {
  const RateRecipe({super.key, required this.recipeId});

  final String recipeId;

  @override
  ConsumerState<RateRecipe> createState() => _RateRecipeState();
}

class _RateRecipeState extends ConsumerState<RateRecipe> {
  /// The star just tapped, until it is saved.
  int? _sending;
  bool _thanked = false;

  Future<void> _rate(int stars) async {
    unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _sending = stars;
      _thanked = false;
    });
    try {
      // Offline, Firestore keeps the rating and sends it later: no need to hold the person here.
      await ref
          .read(ratingRepositoryProvider)
          .rate(widget.recipeId, ref.read(currentUidProvider), stars)
          .timeout(const Duration(seconds: 4), onTimeout: () {});
      if (!mounted) return;
      ref.read(analyticsProvider).log('recette_notee', {'recette': widget.recipeId, 'note': stars});
      ref.invalidate(ratingSummaryProvider(widget.recipeId));
      setState(() => _thanked = true);
    } catch (error) {
      if (mounted) showMessage(context, failureText(context, error));
    } finally {
      if (mounted) setState(() => _sending = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mine = ref.watch(myRatingProvider(widget.recipeId)).value;
    final shown = _sending ?? mine ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          header: true,
          child: Text(context.t('Noter cette recette', 'Rate this recipe'), style: theme.textTheme.titleLarge),
        ),
        const SizedBox(height: 4),
        // Wraps rather than shrinks when the text size is raised.
        Wrap(
          children: [
            for (var star = 1; star <= maxStars; star++)
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                padding: const EdgeInsets.all(8),
                tooltip: context.t('$star sur $maxStars', '$star out of $maxStars'),
                isSelected: star == shown,
                onPressed: _sending == null ? () => _rate(star) : null,
                icon: Icon(
                  star <= shown ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: context.iconSize(32),
                  // The dark mango: the bright one is too pale for a thin shape on a light page.
                  color: star <= shown ? context.palette.mangoInk : context.palette.control,
                ),
              ),
          ],
        ),
        if (_thanked)
          Semantics(
            liveRegion: true,
            child: Text(
              context.t('Merci pour ta note\u00A0!', 'Thanks for rating!'),
              style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.leaf, fontWeight: FontWeight.w600),
            ),
          )
        else if (mine != null)
          Text(
            context.t(
              'Ta note\u00A0: $mine sur $maxStars. Touche une étoile pour la changer.',
              'Your rating: $mine out of $maxStars. Tap a star to change it.',
            ),
            style: theme.textTheme.bodyMedium?.copyWith(color: context.palette.muted),
          ),
      ],
    );
  }
}
