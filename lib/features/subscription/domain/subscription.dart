import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../../../core/lang.dart';

/// The right that Ribo+ opens, as named in RevenueCat and in functions/src/webhookRevenueCat.ts.
const riboPlusEntitlement = 'ribo_plus';

enum SubscriptionStatus { free, trial, premium }

enum SubscriptionPlan {
  monthly('ribo_plus_monthly'),
  annual('ribo_plus_annual');

  const SubscriptionPlan(this.productId);

  /// The product in App Store Connect and Google Play.
  final String productId;
}

/// One way to subscribe, with the price as the store writes it.
@immutable
class SubscriptionOffering {
  const SubscriptionOffering({
    required this.plan,
    required this.productId,
    required this.price,
    required this.priceText,
    this.priceTextEn,
    this.trialDays = 0,
  });

  final SubscriptionPlan plan;
  final String productId;

  /// Only to compare two plans; people read [priceIn].
  final double price;
  final String priceText;

  /// When it differs from [priceText]. The stores already write prices for the person's country.
  final String? priceTextEn;

  /// 0 when this person has no free trial, for example because they already used it.
  final int trialDays;

  String priceIn(Lang lang) => lang == Lang.en ? priceTextEn ?? priceText : priceText;

  /// « 39,99 $ par an », « 39,99 $ per year ».
  String pricePerPeriodIn(Lang lang) => switch (plan) {
    SubscriptionPlan.monthly => lang.t('${priceIn(lang)} par mois', '${priceIn(lang)} per month'),
    SubscriptionPlan.annual => lang.t('${priceIn(lang)} par an', '${priceIn(lang)} per year'),
  };
}

/// What the annual plan saves over twelve months, in percent. Null when there is nothing true to announce.
int? annualSaving(List<SubscriptionOffering> offerings) {
  double? price(SubscriptionPlan plan) => offerings.where((o) => o.plan == plan).firstOrNull?.price;
  final (month, year) = (price(SubscriptionPlan.monthly), price(SubscriptionPlan.annual));
  if (month == null || year == null || month <= 0) return null;
  // Rounded down: never announce more than what is saved.
  final percent = ((1 - year / (month * 12)) * 100).floor();
  return percent > 0 ? percent : null;
}

@immutable
class SubscriptionState {
  const SubscriptionState({
    this.status = SubscriptionStatus.free,
    this.productId,
    this.expiresAt,
    this.managementUrl,
    this.complimentary = false,
  });

  static const free = SubscriptionState();

  final SubscriptionStatus status;
  final String? productId;

  /// Null when free, or for a purchase that never ends.
  final DateTime? expiresAt;

  /// Where the store lets the person change or cancel.
  final String? managementUrl;

  /// Given with the role (admin, cook), not bought.
  final bool complimentary;

  bool isPremiumAt(DateTime now) => status != SubscriptionStatus.free && (expiresAt == null || expiresAt!.isAfter(now));

  /// `users/{uid}.abonnement`, written by the server only. Anything unreadable is free.
  factory SubscriptionState.fromMap(Object? value) {
    if (value is! Map || value['actif'] != true) return free;
    final end = value['expireLe'];
    if (end != null && end is! Timestamp) return free;
    return SubscriptionState(
      status: value['statut'] == 'essai' ? SubscriptionStatus.trial : SubscriptionStatus.premium,
      productId: value['produit'] is String ? value['produit'] as String : null,
      expiresAt: end is Timestamp ? end.toDate() : null,
    );
  }
}
