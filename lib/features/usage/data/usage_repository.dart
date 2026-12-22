import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/usage.dart';

abstract interface class UsageRepository {
  Future<void> add(String uid, DateTime day, Map<Section, SectionUse> uses);

  /// Admin only.
  Future<List<DayUse>> since(DateTime day);

  /// Everything kept about one person.
  Future<void> forget(String uid);
}

/// `users/{uid}/usage/{day}`: under the person, so deleting the account deletes it too.
class FirestoreUsageRepository implements UsageRepository {
  final _db = FirebaseFirestore.instance;

  @override
  Future<void> add(String uid, DateTime day, Map<Section, SectionUse> uses) =>
      _db.doc('users/$uid/usage/${dayId(day)}').set({
        'jour': dayId(day),
        'expireLe': Timestamp.fromDate(day.add(const Duration(days: 90))),
        'sections': {
          for (final MapEntry(key: section, value: use) in uses.entries)
            section.id: {'s': FieldValue.increment(use.seconds), 'v': FieldValue.increment(use.visits)},
        },
      }, SetOptions(merge: true));

  @override
  Future<List<DayUse>> since(DateTime day) async {
    final snapshot = await _db
        .collectionGroup('usage')
        .where('jour', isGreaterThanOrEqualTo: dayId(day))
        .orderBy('jour', descending: true)
        .limit(2000)
        .get();
    return [for (final d in snapshot.docs) DayUse.fromMap(d.reference.parent.parent!.id, d.data())];
  }

  @override
  Future<void> forget(String uid) async {
    final days = await _db.collection('users/$uid/usage').get();
    final batch = _db.batch();
    for (final d in days.docs) {
      batch.delete(d.reference);
    }
    await batch.commit();
  }
}

final usageRepositoryProvider = Provider<UsageRepository>((ref) => FirestoreUsageRepository());

/// The last N days, today included.
final usageReportProvider = FutureProvider.autoDispose.family<UsageReport, int>((ref, days) async {
  final since = DateTime.now().subtract(Duration(days: days - 1));
  return UsageReport.of(await ref.watch(usageRepositoryProvider).since(since));
});
