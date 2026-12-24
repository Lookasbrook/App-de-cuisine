import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_providers.dart';
import '../domain/rating.dart';

/// Star ratings, in `recettes/{recipeId}/avis/{uid}`: one per person and per recipe.
abstract interface class RatingRepository {
  /// Computed by Firestore on demand: nothing to keep in step when a rating changes.
  Future<RatingSummary> summary(String recipeId);

  /// Null when this person has not rated the recipe.
  Stream<int?> watchMine(String recipeId, String uid);

  /// Replaces the earlier rating, if any.
  Future<void> rate(String recipeId, String uid, int stars);
}

class FirestoreRatingRepository implements RatingRepository {
  CollectionReference<Map<String, dynamic>> _ratings(String recipeId) =>
      FirebaseFirestore.instance.collection('recettes/$recipeId/avis');

  @override
  Future<RatingSummary> summary(String recipeId) async {
    final result = await _ratings(recipeId).aggregate(count(), average('note')).get();
    return RatingSummary(count: result.count ?? 0, average: result.getAverage('note') ?? 0);
  }

  @override
  Stream<int?> watchMine(String recipeId, String uid) => _ratings(recipeId).doc(uid).snapshots().map((snapshot) {
    final note = snapshot.data()?['note'];
    return note is int && note >= 1 && note <= maxStars ? note : null;
  });

  @override
  Future<void> rate(String recipeId, String uid, int stars) =>
      _ratings(recipeId).doc(uid).set({'note': stars, 'majLe': FieldValue.serverTimestamp()});
}

final ratingRepositoryProvider = Provider<RatingRepository>((ref) => FirestoreRatingRepository());

final ratingSummaryProvider = FutureProvider.autoDispose.family<RatingSummary, String>(
  (ref, recipeId) => ref.watch(ratingRepositoryProvider).summary(recipeId),
);

final myRatingProvider = StreamProvider.autoDispose.family<int?, String>(
  (ref, recipeId) => ref.watch(ratingRepositoryProvider).watchMine(recipeId, ref.watch(currentUidProvider)),
);
