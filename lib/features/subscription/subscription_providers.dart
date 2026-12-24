import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/clock.dart';
import '../../core/firebase/app_config.dart';
import '../auth/auth_providers.dart';
import '../auth/domain/session.dart';
import 'data/revenuecat_subscription_repository.dart';
import 'data/subscription_repository.dart';
import 'domain/subscription.dart';

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  final key = ref.watch(appConfigProvider).revenueCatKey;
  return key == null ? const DemoSubscriptionRepository() : RevenueCatSubscriptionRepository(key);
});

/// What the store says of one account. By uid: the next person on this phone never sees the previous one's.
final storeSubscriptionProvider = StreamProvider.autoDispose.family<SubscriptionState, String>((ref, uid) async* {
  final repository = ref.watch(subscriptionRepositoryProvider);
  try {
    yield await repository.logIn(uid);
  } catch (error) {
    // Offline, or the store is down: the server's copy still counts, and a later change still arrives.
    debugPrint('[abonnement] $error');
    yield SubscriptionState.free;
  }
  yield* repository.customerInfoStream;
});

/// Everything known about Ribo+ for this person: the store, then our server, then their role.
final subscriptionStateProvider = Provider.autoDispose<SubscriptionState>((ref) {
  final session = ref.watch(sessionProvider);
  if (session is! SignedIn) return SubscriptionState.free;
  final now = ref.watch(clockProvider)();
  final server = session.profile.subscription;
  // A role is not a purchase: nothing to ask the store. One bought before the role can still be cancelled.
  if (session.profile.roles.canOpenRessource) {
    return server.isPremiumAt(now)
        ? server
        : const SubscriptionState(status: SubscriptionStatus.premium, complimentary: true);
  }
  final store = ref.watch(storeSubscriptionProvider(session.uid)).value ?? SubscriptionState.free;
  if (store.isPremiumAt(now)) return store;
  return server.isPremiumAt(now) ? server : SubscriptionState(managementUrl: store.managementUrl);
});

/// Admins and cooks are always premium: they never meet the paywall.
final isPremiumProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(subscriptionStateProvider).status != SubscriptionStatus.free,
);

final subscriptionOfferingsProvider = FutureProvider.autoDispose<List<SubscriptionOffering>>((ref) {
  // Prices and trials belong to one account.
  ref.watch(currentUidProvider);
  return ref.watch(subscriptionRepositoryProvider).getOfferings();
});

/// Opens a page outside the app. Replaced in tests.
final openLinkProvider = Provider<Future<bool> Function(Uri link)>(
  (ref) =>
      (link) => launchUrl(link, mode: LaunchMode.externalApplication),
);

/// Where the person changes or cancels: only the store can do it.
Uri managementLink(SubscriptionState subscription) {
  if (Uri.tryParse(subscription.managementUrl ?? '') case final link? when link.isScheme('https')) return link;
  // The stores' own names: one product cannot be cancelled from the other's page.
  return Uri.parse(
    defaultTargetPlatform == TargetPlatform.iOS
        ? 'https://apps.apple.com/account/subscriptions'
        : 'https://play.google.com/store/account/subscriptions',
  );
}
