import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';

@immutable
class CookAccount {
  const CookAccount({required this.uid, required this.nom, required this.email, required this.cuisines});

  final String uid;
  final String nom;
  final String email;
  final List<String> cuisines;

  factory CookAccount.fromMap(Map<String, dynamic> map) => CookAccount(
    uid: readString(map['uid']),
    nom: readString(map['nom']),
    email: readString(map['email']),
    cuisines: readStrings(map['cuisines']),
  );
}

abstract interface class CookRoleRepository {
  Future<List<CookAccount>> list();
  Future<CookAccount> setCuisines({String? uid, String? email, required List<String> cuisines});
}

class FunctionsCookRoleRepository implements CookRoleRepository {
  @override
  Future<List<CookAccount>> list() async {
    final result = await appFunctions.httpsCallable('listerCuisinieres').call<Object?>();
    final data = Map<String, dynamic>.from(result.data! as Map);
    return [for (final m in readMaps(data['cuisinieres'])) CookAccount.fromMap(m)];
  }

  @override
  Future<CookAccount> setCuisines({String? uid, String? email, required List<String> cuisines}) async {
    final result = await appFunctions.httpsCallable('gererRoleCuisiniere').call<Object?>({
      'uid': ?uid,
      'email': ?email,
      'cuisines': cuisines,
    });
    return CookAccount.fromMap(Map<String, dynamic>.from(result.data! as Map));
  }
}

final cookRoleRepositoryProvider = Provider<CookRoleRepository>((ref) => FunctionsCookRoleRepository());

final cookAccountsProvider = FutureProvider.autoDispose<List<CookAccount>>(
  (ref) => ref.watch(cookRoleRepositoryProvider).list(),
);
