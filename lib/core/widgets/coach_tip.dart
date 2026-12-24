import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/l10n/lang.dart';
import '../../app/theme.dart';
import '../../features/onboarding/data/tips_store.dart';
import '../analytics/analytics.dart';
import 'ui.dart';

extension TipText on Tip {
  String textIn(Lang lang) => switch (this) {
    Tip.home => lang.t(
      'Appuie sur «\u00A0Trouver un plat\u00A0» ou sur l’appareil photo pour photographier ton frigo ou ton ticket '
          'd’épicerie\u00A0: Ribo s’adapte à ce que tu as chez toi.',
      'Tap “Find a dish”, or the camera to snap your fridge or your grocery receipt: '
          'Ribo works with what you have at home.',
    ),
    Tip.kitchen => lang.t(
      'Ajoute tes ingrédients ici (à la main, en photo ou depuis un ticket d’épicerie). '
          'Les idées de plats se mettent à jour toutes seules\u00A0!',
      'Add your ingredients here (by hand, with a photo or from a grocery receipt). '
          'Dish ideas update on their own!',
    ),
    Tip.ribo => lang.t(
      'Parle ou écris à Ribo comme à un chef\u00A0: demande une idée, un substitut d’ingrédient '
          'ou une astuce de cuisson.',
      'Talk or type to Ribo the way you would to a chef: ask for an idea, an ingredient swap or a cooking tip.',
    ),
    Tip.recipe => lang.t(
      'Ajuste les portions, vois où trouver les épices, note le plat après l’avoir testé, '
          'puis lance «\u00A0Commencer à cuisiner\u00A0» en mode mains libres.',
      'Adjust the servings, see where to find the spices, rate the dish once you’ve tried it, '
          'then tap “Start cooking” to go hands-free.',
    ),
  };
}

/// A short word of help at the top of a screen, until it is closed. It sits in the page, never over it: the screen
/// stays usable, and nothing has to be dismissed to go on. Takes no room at all once seen.
class CoachTip extends ConsumerWidget {
  const CoachTip(this.tip, {super.key, this.padding = const EdgeInsets.only(bottom: 16)});

  final Tip tip;

  /// Around the card, gone with it.
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final seen = ref.watch(seenTipsProvider.select((tips) => tips.contains(tip)));
    final card = seen ? const SizedBox(width: double.infinity) : _card(context, ref);
    if (MediaQuery.disableAnimationsOf(context)) return card;
    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      alignment: Alignment.topCenter,
      child: card,
    );
  }

  Widget _card(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    void close(String how) {
      ref.read(analyticsProvider).log('conseil_ferme', {'conseil': tip.id, 'par': how});
      unawaited(ref.read(seenTipsProvider.notifier).close(tip));
    }

    return Padding(
      padding: padding,
      child: Material(
        color: p.leafSoft,
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: LeadIcon(icon: Icons.lightbulb_outline, color: p.leafDeep),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        tip.textIn(context.lang),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: p.leafDeep),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: context.t('Fermer le conseil', 'Close this tip'),
                    onPressed: () => close('croix'),
                    icon: Icon(Icons.close, size: context.iconSize(20), color: p.leafDeep),
                  ),
                ],
              ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: p.leafDeep),
                  onPressed: () => close('compris'),
                  child: Text(context.t('Compris', 'Got it')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
