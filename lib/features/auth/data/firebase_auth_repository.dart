import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/auth_repository.dart';
import '../domain/session.dart';
import '../../profile/domain/food_profile.dart';
import '../../subscription/domain/subscription.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._config);

  final AppConfig _config;
  final _auth = FirebaseAuth.instance;
  Future<void>? _googleReady;

  DocumentReference<Map<String, dynamic>> _user(String uid) => FirebaseFirestore.instance.doc('users/$uid');

  @override
  Stream<String?> watchUid() => _auth.authStateChanges().map((user) => user?.uid);

  @override
  Stream<Profile> watchProfile(String uid) => _user(uid).snapshots().asyncMap((snapshot) async {
    final data = snapshot.data();
    if (data == null) {
      // First sign-in, whatever the method; Google and Apple already know the name. Merge: the server may be writing roles.
      if (!snapshot.metadata.isFromCache) {
        await _user(uid).set({
          'nom': (_auth.currentUser?.displayName ?? '').trim().split(' ').first,
          'preferences': <String, Object>{},
        }, SetOptions(merge: true));
      }
      return missingProfile(fromCache: snapshot.metadata.isFromCache);
    }
    return profileOf(data);
  });

  @override
  Future<void> signIn(String email, String password) =>
      _guard(() => _auth.signInWithEmailAndPassword(email: email, password: password));

  @override
  Future<void> signUp(String email, String password) =>
      _guard(() => _auth.createUserWithEmailAndPassword(email: email, password: password));

  @override
  Future<void> sendPasswordReset(String email) => _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> signInWithApple() => _guard(() {
    final provider = AppleAuthProvider()
      ..addScope('email')
      ..addScope('name');
    return kIsWeb ? _auth.signInWithPopup(provider) : _auth.signInWithProvider(provider);
  });

  @override
  Future<void> signInWithGoogle() => _guard(() async {
    if (kIsWeb) return _auth.signInWithPopup(GoogleAuthProvider());
    if (_config.googleClientIdWeb == null) {
      throw const Failure(
        'La connexion Google n’est pas encore configurée.',
        en: 'Google sign-in isn’t set up yet.',
        reason: 'google_config',
      );
    }
    await (_googleReady ??= GoogleSignIn.instance.initialize(
      clientId: defaultTargetPlatform == TargetPlatform.iOS ? _config.googleClientIdIos : null,
      serverClientId: _config.googleClientIdWeb,
    ));
    final account = await GoogleSignIn.instance.authenticate();
    return _auth.signInWithCredential(GoogleAuthProvider.credential(idToken: account.authentication.idToken));
  });

  @override
  Future<void> updateName(String uid, String name) => _user(uid).set({'nom': name.trim()}, SetOptions(merge: true));

  @override
  Future<void> updateFoodProfile(String uid, FoodProfile profile) async =>
      _user(uid).set({'preferences': profile.writable.toMap()}, SetOptions(merge: true));

  @override
  Future<void> signOut() async {
    if (!kIsWeb && _googleReady != null) await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }

  @override
  Future<void> deleteAccount() async {
    try {
      await appFunctions.httpsCallable('supprimerCompte').call<Object?>();
    } on FirebaseFunctionsException catch (error) {
      throw Failure.from(error);
    }
    await signOut();
  }

  Future<void> _guard(Future<Object?> Function() action) async {
    try {
      await action();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) throw const SignInCancelled();
      throw const Failure(
        'La connexion Google a échoué. Réessaie.',
        en: 'Google sign-in failed. Try again.',
        reason: 'google',
      );
    } on FirebaseAuthException catch (error) {
      throw authError(error.code);
    }
  }
}

/// A document missing from the cache says nothing about the account: its allergies may be on the server.
@visibleForTesting
Profile missingProfile({required bool fromCache}) =>
    fromCache ? const Profile(food: FoodProfile.unknown()) : const Profile();

@visibleForTesting
Profile profileOf(Map<String, dynamic> data) {
  final food = FoodProfile.fromMap(data['preferences']);
  final nom = data['nom'];
  return Profile(
    nom: nom is String ? nom : '',
    roles: Roles.fromMap(data['roles']),
    food: food,
    // An unreadable profile is not a new account: asking again could not be saved.
    needsWelcome: food.known && !food.completed,
    subscription: SubscriptionState.fromMap(data['abonnement']),
  );
}

@visibleForTesting
Exception authError(String code) => switch (code) {
  'canceled' ||
  'web-context-canceled' ||
  'popup-closed-by-user' ||
  'cancelled-popup-request' => const SignInCancelled(),
  // Same message for both: never reveal whether an account exists.
  'invalid-credential' || 'wrong-password' || 'user-not-found' => const Failure(
    'Courriel ou mot de passe incorrect.',
    en: 'Wrong email or password.',
    reason: 'identifiants',
  ),
  'invalid-email' => const Failure('Ce courriel n’est pas valide.', en: 'This email isn’t valid.', reason: 'courriel'),
  'email-already-in-use' => const Failure(
    'Un compte existe déjà avec ce courriel. Connecte-toi.',
    en: 'An account already exists with this email. Sign in.',
    reason: 'existe',
  ),
  'weak-password' => const Failure(
    'Choisis un mot de passe plus long (8 caractères ou plus).',
    en: 'Choose a longer password (8 characters or more).',
    reason: 'mot_de_passe',
  ),
  'too-many-requests' => const Failure(
    'Trop d’essais. Attends quelques minutes.',
    en: 'Too many attempts. Wait a few minutes.',
    reason: 'trop_essais',
  ),
  'network-request-failed' => const Failure(
    'Pas de connexion. Vérifie ton réseau et réessaie.',
    en: 'No connection. Check your network and try again.',
    reason: 'reseau',
  ),
  'account-exists-with-different-credential' => const Failure(
    'Ce courriel est lié à une autre méthode de connexion.',
    en: 'This email is linked to another sign-in method.',
    reason: 'autre_methode',
  ),
  'user-disabled' => const Failure('Ce compte est désactivé.', en: 'This account is disabled.', reason: 'desactive'),
  _ => const Failure('La connexion a échoué. Réessaie.', en: 'Sign-in failed. Try again.', reason: 'connexion'),
};
