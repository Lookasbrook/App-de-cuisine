import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/auth_providers.dart';
import '../domain/cook_history.dart';

abstract interface class CookHistoryRepository {
  Stream<List<CookHistoryEntry>> watchRecent(String uid);
  Future<void> record(String uid, CookHistoryEntry entry);
  Future<void> delete(String uid, String id);
}

class FirestoreCookHistoryRepository implements CookHistoryRepository {
  final _db = FirebaseFirestore.instance;

  @override
  Stream<List<CookHistoryEntry>> watchRecent(String uid) => _db
      .collection('users/$uid/historique')
      .orderBy('cuisineeLe', descending: true)
      .limit(100)
      .snapshots()
      .map((s) => [for (final d in s.docs) CookHistoryEntry.fromMap(d.id, d.data())]);

  @override
  Future<void> record(String uid, CookHistoryEntry entry) async {
    final ref = _db.doc('users/$uid/historique/${entry.id}');
    // Deterministic id per session: create once so tap + voice cannot duplicate.
    try {
      await ref.set({
        'recetteId': entry.recetteId,
        'titre': entry.titre,
        'cuisineId': entry.cuisineId,
        'photo': entry.photo,
        'portions': entry.portions.clamp(1, 50),
        'cuisineeLe': FieldValue.serverTimestamp(),
      });
    } on FirebaseException catch (e) {
      // Rules disallow update: ignore only if this session id was genuinely already recorded.
      if (e.code == 'permission-denied') {
        final existing = await ref.get();
        if (existing.exists) return;
      }
      rethrow;
    }
  }

  @override
  Future<void> delete(String uid, String id) => _db.doc('users/$uid/historique/$id').delete();
}

final cookHistoryRepositoryProvider = Provider<CookHistoryRepository>((ref) => FirestoreCookHistoryRepository());

final cookHistoryProvider = StreamProvider.autoDispose<List<CookHistoryEntry>>((ref) {
  final uid = ref.watch(currentUidProvider);
  return ref.watch(cookHistoryRepositoryProvider).watchRecent(uid);
});
