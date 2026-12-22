import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/firebase/app_config.dart';
import '../profile/domain/food_profile.dart';
import 'data/firebase_auth_repository.dart';
import 'domain/auth_repository.dart';
import 'domain/session.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) => FirebaseAuthRepository(ref.watch(appConfigProvider)));

final uidProvider = StreamProvider<String?>((ref) => ref.watch(authRepositoryProvider).watchUid());

final profileProvider = StreamProvider.family<Profile, String>(
  (ref, uid) => ref.watch(authRepositoryProvider).watchProfile(uid),
);

final sessionProvider = Provider<Session>((ref) {
  final uid = ref.watch(uidProvider);
  if (uid.isLoading && !uid.hasValue) return const SessionLoading();
  final id = uid.value;
  if (id == null) return const SignedOut();
  final profile = ref.watch(profileProvider(id));
  if (profile.hasValue) return SignedIn(id, profile.value!);
  // Profile unreadable: the app stays usable, without any special role.
  return profile.hasError ? SignedIn(id, const Profile(food: FoodProfile.unknown())) : const SessionLoading();
});

/// Uid for screens that only exist once signed in.
final currentUidProvider = Provider<String>(
  (ref) => switch (ref.watch(sessionProvider)) {
    SignedIn(:final uid) => uid,
    _ => throw StateError('Aucun compte connecté'),
  },
);
