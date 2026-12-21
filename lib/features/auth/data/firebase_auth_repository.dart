import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/failure.dart';
import '../../../core/firebase/app_config.dart';
import '../domain/auth_repository.dart';
import '../domain/session.dart';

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
      // First sign-in, whatever the method. Merge: the server may be writing roles.
      if (!snapshot.metadata.isFromCache) {
        await _user(uid).set({'nom': '', 'preferences': <String, Object>{}}, SetOptions(merge: true));
      }
      return const Profile();
    }
    return Profile(nom: data['nom'] as String? ?? '', roles: Roles.fromMap(data['roles']));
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
    final provider = AppleAuthProvider()..addScope('email');
    return kIsWeb ? _auth.signInWithPopup(provider) : _auth.signInWithProvider(provider);
  });

  @override
  Future<void> signInWithGoogle() => _guard(() async {
    if (kIsWeb) return _auth.signInWithPopup(GoogleAuthProvider());
    if (_config.googleClientIdWeb == null) {
      throw const Failure("La connexion Google n'est pas encore configurée.", reason: 'google_config');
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
  Future<void> signOut() async {
    if (!kIsWeb && _googleReady != null) await GoogleSignIn.instance.signOut();
    await _auth.signOut();
  }

  Future<void> _guard(Future<Object?> Function() action) async {
    try {
      await action();
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) throw const SignInCancelled();
      throw const Failure('La connexion Google a échoué. Réessaie.', reason: 'google');
    } on FirebaseAuthException catch (error) {
      throw authError(error.code);
    }
  }
}

@visibleForTesting
Exception authError(String code) => switch (code) {
  'canceled' ||
  'web-context-canceled' ||
  'popup-closed-by-user' ||
  'cancelled-popup-request' => const SignInCancelled(),
  // Same message for both: never reveal whether an account exists.
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' => const Failure('Courriel ou mot de passe incorrect.', reason: 'identifiants'),
  'invalid-email' => const Failure("Ce courriel n'est pas valide.", reason: 'courriel'),
  'email-already-in-use' => const Failure('Un compte existe déjà avec ce courriel. Connecte-toi.', reason: 'existe'),
  'weak-password' => const Failure('Choisis un mot de passe plus long (8 caractères ou plus).', reason: 'mot_de_passe'),
  'too-many-requests' => const Failure('Trop d’essais. Attends quelques minutes.', reason: 'trop_essais'),
  'network-request-failed' => const Failure('Pas de connexion. Vérifie ton réseau et réessaie.', reason: 'reseau'),
  'account-exists-with-different-credential' => const Failure(
    'Ce courriel est lié à une autre méthode de connexion.',
    reason: 'autre_methode',
  ),
  'user-disabled' => const Failure('Ce compte est désactivé.', reason: 'desactive'),
  _ => const Failure('La connexion a échoué. Réessaie.', reason: 'connexion'),
};
