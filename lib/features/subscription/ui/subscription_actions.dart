import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/l10n/lang.dart';
import '../../../core/analytics/analytics.dart';
import '../../../core/failure.dart';
import '../domain/subscription.dart';
import '../subscription_providers.dart';

/// « Restaurer mes achats », on the paywall and in the profile. Apple requires it wherever a subscription is sold.
Future<void> restoreSubscription(BuildContext context, WidgetRef ref) async {
  final messenger = ScaffoldMessenger.of(context);
  final lang = context.lang;
  final analytics = ref.read(analyticsProvider);
  final repository = ref.read(subscriptionRepositoryProvider);
  void say(String text) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
  try {
    final found = (await repository.restorePurchases()).status != SubscriptionStatus.free;
    analytics.log('achats_restaures', {'trouve': found ? 1 : 0});
    say(
      found
          ? lang.t('C’est fait\u00A0: Ribo+ est actif.', 'Done: Ribo+ is active.')
          : lang.t('Aucun abonnement à restaurer sur ce compte.', 'No subscription to restore on this account.'),
    );
  } catch (error) {
    final failure = Failure.from(error);
    analytics.log('achat_echoue', {'raison': failure.reason});
    say(failure.messageIn(lang));
  }
}

/// Changing or cancelling happens in the store: the app only leads there.
Future<void> manageSubscription(BuildContext context, WidgetRef ref) {
  ref.read(analyticsProvider).log('abonnement_gere');
  return openLink(context, ref, managementLink(ref.read(subscriptionStateProvider)));
}

Future<void> openLink(BuildContext context, WidgetRef ref, Uri link) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = context.t('La page ne s’ouvre pas. Réessaie.', 'The page won’t open. Try again.');
  var opened = false;
  try {
    opened = await ref.read(openLinkProvider)(link);
  } catch (error) {
    debugPrint('[abonnement] $error');
  }
  if (!opened) messenger.showSnackBar(SnackBar(content: Text(failed)));
}

/// The server's code for « no more today ».
bool isDailyLimit(Failure? failure) => failure?.reason == 'quota_atteint';

/// Where the free limit of the day stops the person. Shows nothing to someone who already has Ribo+.
class UpgradeButton extends ConsumerWidget {
  const UpgradeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(isPremiumProvider)
      ? const SizedBox.shrink()
      : FilledButton(
          onPressed: () => context.push('/abonnement'),
          child: Text(context.t('Passer à Ribo+', 'Get Ribo+'), textAlign: TextAlign.center),
        );
}
