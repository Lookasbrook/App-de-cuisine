import '../../profile/domain/food_profile.dart';
import 'session.dart';

/// Thrown when the user closes the Google or Apple window: not an error.
class SignInCancelled implements Exception {
  const SignInCancelled();
}

abstract interface class AuthRepository {
  Stream<String?> watchUid();
  Stream<Profile> watchProfile(String uid);
  Future<void> signIn(String email, String password);
  Future<void> signUp(String email, String password);
  Future<void> signInWithGoogle();
  Future<void> signInWithApple();
  Future<void> sendPasswordReset(String email);
  Future<void> updateName(String uid, String name);

  /// Saves how the person eats: allergies, diet, favourite cuisines, reminders.
  Future<void> updateFoodProfile(String uid, FoodProfile profile);
  Future<void> signOut();

  /// Deletes the person's data and login on the server, then signs out here.
  Future<void> deleteAccount();
}
