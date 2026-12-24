import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../app/theme.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/clock.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/ui.dart';
import '../../kitchen/domain/kitchen.dart' show formatShortDay;
import '../data/subscription_repository.dart';
import '../domain/subscription.dart';
import '../subscription_providers.dart';
import 'subscription_actions.dart';

/// Ribo+: what it adds, what it costs, how to leave. The price charged and the renewal are always in plain sight
/// (App Review 3.1.2, Google Play subscriptions policy).
class PaywallScreen extends ConsumerStatefulWidget {
  const PaywallScreen({super.key});

  @override
  ConsumerState<PaywallScreen> createState() => _PaywallScreenState();
}

class _PaywallScreenState extends ConsumerState<PaywallScreen> {
  SubscriptionPlan _plan = SubscriptionPlan.annual;

  /// The store is open over the page: one payment at a time.
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log('abonnement_vu');
  }

  Future<void> _alone(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _buy(SubscriptionOffering offering) => _alone(() async {
    final messenger = ScaffoldMessenger.of(context);
    final lang = context.lang;
    final analytics = ref.read(analyticsProvider)..log('achat_lance', {'formule': offering.plan.name});
    void say(String text) => messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    try {
      final result = await ref.read(subscriptionRepositoryProvider).purchase(offering);
      analytics.log('achat_reussi', {'formule': offering.plan.name});
      say(
        result.status == SubscriptionStatus.free
            ? lang.t(
                'Ton achat est enregistré. Ribo+ s’ouvre dans un instant.',
                'Your purchase went through. Ribo+ opens in a moment.',
              )
            : lang.t('Bienvenue dans Ribo+.', 'Welcome to Ribo+.'),
      );
    } on PurchaseCancelled {
      analytics.log('achat_annule', {'formule': offering.plan.name});
    } catch (error) {
      final failure = Failure.from(error);
      analytics.log('achat_echoue', {'raison': failure.reason});
      say(failure.messageIn(lang));
    }
  });

  @override
  Widget build(BuildContext context) {
    final subscription = ref.watch(subscriptionStateProvider);
    final active = subscription.status != SubscriptionStatus.free;
    // Nothing to sell to someone who has it.
    final offers = active ? null : ref.watch(subscriptionOfferingsProvider);
    final plans = offers?.value ?? const <SubscriptionOffering>[];
    final chosen = plans.where((o) => o.plan == _plan).firstOrNull ?? plans.firstOrNull;
    const gap = SizedBox(height: 16);
    return Scaffold(
      appBar: AppBar(title: const Text('Ribo+')),
      body: PageBody(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _Hero(subscription: subscription),
                    gap,
                    const _Benefits(),
                    if (offers != null) ...[
                      SectionTitle(context.t('Choisis ta formule', 'Choose your plan')),
                      switch (offers) {
                        AsyncValue(hasValue: true) => _Plans(
                          plans: plans,
                          chosen: chosen,
                          onChosen: _busy
                              ? null
                              : (plan) {
                                  ref.read(analyticsProvider).log('abonnement_formule', {'formule': plan.name});
                                  setState(() => _plan = plan);
                                },
                        ),
                        AsyncValue(:final error?) => ErrorView(
                          error: error,
                          onRetry: () => ref.invalidate(subscriptionOfferingsProvider),
                        ),
                        _ => const Padding(padding: EdgeInsets.all(24), child: LoadingView()),
                      },
                      if (ref.watch(subscriptionRepositoryProvider).isPreview) ...[
                        const SizedBox(height: 12),
                        Text(
                          context.t(
                            'Aperçu\u00A0: ces prix sont des exemples. Rien ne peut être acheté dans cette version.',
                            'Preview: these prices are examples. Nothing can be bought in this version.',
                          ),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.mangoInk),
                        ),
                      ],
                    ],
                    gap,
                    if (active && !subscription.complimentary) ...[
                      FilledButton(
                        onPressed: () => manageSubscription(context, ref),
                        child: Text(
                          context.t('Gérer mon abonnement', 'Manage my subscription'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    if (!subscription.complimentary)
                      OutlinedButton(
                        onPressed: _busy ? null : () => _alone(() => restoreSubscription(context, ref)),
                        child: Text(
                          context.t('Restaurer mes achats', 'Restore purchases'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    gap,
                    const _Legal(),
                  ],
                ),
              ),
            ),
            if (chosen != null)
              BottomAction(
                above: Text(
                  chosen.trialDays > 0
                      ? context.t(
                          'Essai gratuit de ${chosen.trialDays} jours, puis ${chosen.pricePerPeriodIn(Lang.fr)}.',
                          'Free for ${chosen.trialDays} days, then ${chosen.pricePerPeriodIn(Lang.en)}.',
                        )
                      : context.t(
                          '${chosen.pricePerPeriodIn(Lang.fr)}, renouvelé automatiquement.',
                          '${chosen.pricePerPeriodIn(Lang.en)}, renews automatically.',
                        ),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: context.palette.mango,
                    foregroundColor: context.palette.onMango,
                  ),
                  onPressed: _busy ? null : () => _buy(chosen),
                  child: _busy
                      ? SizedBox.square(
                          dimension: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            semanticsLabel: context.t('Chargement', 'Loading'),
                          ),
                        )
                      : Text(
                          chosen.trialDays > 0
                              ? context.t(
                                  'Commencer mes ${chosen.trialDays} jours gratuits',
                                  'Start my ${chosen.trialDays}-day free trial',
                                )
                              : context.t('M’abonner à Ribo+', 'Subscribe to Ribo+'),
                          textAlign: TextAlign.center,
                        ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Hero extends ConsumerWidget {
  const _Hero({required this.subscription});

  final SubscriptionState subscription;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final theme = Theme.of(context);
    final active = subscription.status != SubscriptionStatus.free;
    final now = ref.watch(clockProvider)();
    final end = switch (subscription.expiresAt?.toLocal()) {
      final date? => formatShortDay(date.toIso8601String(), now, context.lang),
      null => null,
    };
    final line = switch (subscription) {
      SubscriptionState(status: SubscriptionStatus.free) => context.t(
        'Pose toutes tes questions, scanne ton frigo et cuisine les mains libres.',
        'Ask every question, scan your fridge and cook hands-free.',
      ),
      SubscriptionState(complimentary: true) => context.t(
        'Compris avec ton rôle dans l’équipe. Rien à payer.',
        'Included with your role on the team. Nothing to pay.',
      ),
      SubscriptionState(status: SubscriptionStatus.trial) when end != null => context.t(
        'Essai gratuit jusqu’au $end.',
        'Free trial until $end.',
      ),
      _ when end != null => context.t('Période en cours jusqu’au $end.', 'Current period until $end.'),
      _ => context.t('Merci de soutenir l’app.', 'Thank you for supporting the app.'),
    };
    return DecoratedBox(
      decoration: BoxDecoration(color: p.hero, borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            Semantics(
              header: true,
              child: Text(
                active
                    ? context.t('Ribo+ est actif', 'Ribo+ is active')
                    : context.t('Cuisine sans compter', 'Cook without counting'),
                style: theme.textTheme.headlineMedium?.copyWith(color: p.onHero),
              ),
            ),
            Text(line, style: theme.textTheme.bodyLarge?.copyWith(color: p.heroSub)),
          ],
        ),
      ),
    );
  }
}

class _Benefits extends StatelessWidget {
  const _Benefits();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final benefits = [
      (
        context.t('IA Ribo illimitée', 'Unlimited Ribo AI'),
        context.t('Questions, substitutions et astuces de chef', 'Questions, substitutions and chef’s tips'),
      ),
      (
        context.t('Voix IA naturelle en mode mains libres', 'Natural AI voice, hands-free'),
        context.t('Les étapes lues à voix haute, repas après repas', 'Steps read aloud, meal after meal'),
      ),
      (
        context.t('Scan photo illimité', 'Unlimited photo scans'),
        context.t('Ton frigo et tes tickets d’épicerie', 'Your fridge and your grocery receipts'),
      ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            for (final (title, line) in benefits)
              MergeSemantics(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 10,
                  children: [
                    LeadIcon(icon: Icons.check, color: p.leaf),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleMedium),
                          Text(line, style: theme.textTheme.bodyMedium?.copyWith(color: p.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(),
            Text(
              context.t(
                'Les recettes, Ma cuisine et la liste de courses restent toujours gratuites.',
                'Recipes, My kitchen and the shopping list always stay free.',
              ),
              style: theme.textTheme.bodyMedium,
            ),
            // « Unlimited » is a promise: its bounds are said here (PREMIUM_DAILY_LIMITS, functions/src/quota.ts).
            Text(
              context.t(
                'Illimité pour un usage personnel\u00A0: jusqu’à 100 questions et 30 photos par jour, pour éviter les abus.',
                'Unlimited for personal use: up to 100 questions and 30 photos a day, to prevent abuse.',
              ),
              style: theme.textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Plans extends StatelessWidget {
  const _Plans({required this.plans, required this.chosen, required this.onChosen});

  final List<SubscriptionOffering> plans;
  final SubscriptionOffering? chosen;
  final ValueChanged<SubscriptionPlan>? onChosen;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final theme = Theme.of(context);
    final saving = annualSaving(plans);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        for (final offer in plans)
          Semantics(
            inMutuallyExclusiveGroup: true,
            checked: offer == chosen,
            child: Material(
              color: offer == chosen ? p.leafSoft : p.card,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: offer == chosen ? p.leaf : p.control, width: offer == chosen ? 2 : 1),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onChosen == null ? null : () => onChosen!(offer.plan),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(switch (offer.plan) {
                                  SubscriptionPlan.annual => context.t('Annuel', 'Annual'),
                                  SubscriptionPlan.monthly => context.t('Mensuel', 'Monthly'),
                                }, style: theme.textTheme.titleLarge),
                                if (offer.plan == SubscriptionPlan.annual && saving != null) ...[
                                  _Badge('-$saving${context.t('\u00A0%', '%')}'),
                                  Text(
                                    context.t('Recommandé', 'Recommended'),
                                    style: theme.textTheme.labelMedium?.copyWith(color: p.mangoInk),
                                  ),
                                ],
                              ],
                            ),
                            Text(offer.pricePerPeriodIn(context.lang), style: theme.textTheme.bodyLarge),
                          ],
                        ),
                      ),
                      Icon(
                        offer == chosen ? Icons.check_circle : Icons.circle_outlined,
                        color: offer == chosen ? p.leaf : p.control,
                        size: context.iconSize(24),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.palette.mango, borderRadius: BorderRadius.circular(10)),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium?.copyWith(color: context.palette.onMango)),
    ),
  );
}

/// Renewal, how to cancel, and the two documents both stores ask for.
class _Legal extends ConsumerWidget {
  const _Legal();

  /// Apple's own terms, which apply to an app that has none of its own.
  static const _appleTerms = 'https://www.apple.com/legal/internet-services/itunes/dev/stdeula/';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final apple = !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
    final store = apple ? 'Apple' : 'Google Play';
    final config = ref.watch(appConfigProvider);
    void open(String? address) {
      if (address != null) return unawaited(openLink(context, ref, Uri.parse(address)));
      showMessage(
        context,
        context.t(
          'Cette page sera en ligne avant la sortie de l’app.',
          'This page will be online before the app is out.',
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.t(
            'L’abonnement Ribo+ se renouvelle automatiquement au même prix, sauf si tu l’annules au moins 24 heures '
                'avant la fin de la période en cours ou de l’essai gratuit. Le paiement est débité de ton compte $store à la '
                'confirmation de l’achat, ou à la fin de l’essai. Tu peux annuler à tout moment dans les réglages de ton '
                'compte $store.',
            'The Ribo+ subscription renews automatically at the same price unless you cancel at least 24 hours before the '
                'end of the current period or free trial. Payment is charged to your $store account when you confirm the '
                'purchase, or when the trial ends. You can cancel anytime in your $store account settings.',
          ),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        Wrap(
          spacing: 16,
          children: [
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => open(config.termsUrl ?? (apple ? _appleTerms : null)),
              child: Text(context.t('Conditions d’utilisation', 'Terms of use')),
            ),
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => open(config.privacyUrl),
              child: Text(context.t('Politique de confidentialité', 'Privacy policy')),
            ),
          ],
        ),
      ],
    );
  }
}
