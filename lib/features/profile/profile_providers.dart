import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/session.dart';
import 'domain/food_profile.dart';

/// How the signed-in person eats; an empty profile before sign-in.
final foodProfileProvider = Provider<FoodProfile>(
  (ref) => switch (ref.watch(sessionProvider)) {
    SignedIn(:final profile) => profile.food,
    _ => const FoodProfile.unknown(),
  },
);
