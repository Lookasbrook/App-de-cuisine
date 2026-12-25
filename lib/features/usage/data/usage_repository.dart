import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/clock.dart';
import '../domain/usage.dart';

abstract interface class UsageRepository {
  Future<void> add(String uid, DateTime day, Map<Section, SectionUse> uses);

  /// Admin only. Both days included.
  Future<List<DayUse>> between(DateTime first, DateTime last);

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
  Future<List<DayUse>> between(DateTime first, DateTime last) async {
    final snapshot = await _db
        .collectionGroup('usage')
        .where('jour', isGreaterThanOrEqualTo: dayId(first), isLessThanOrEqualTo: dayId(last))
        .orderBy('jour', descending: true)
        .limit(2000)
        .get();
    return [for (final d in snapshot.docs) DayUse.fromMap(d.reference.parent.parent!.id, d.data())];
  }

  @override
  Future<void> forget(String uid) async {
    final days = await _db.collection('users/$uid/usage').get();
    // Days expire after 90 days, but a lagging TTL can leave more: a batch takes 500 writes at most.
    for (var i = 0; i < days.docs.length; i += 450) {
      final batch = _db.batch();
      for (final d in days.docs.skip(i).take(450)) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }
}

final usageRepositoryProvider = Provider<UsageRepository>((ref) => FirestoreUsageRepository());

/// The last N days, today included.
final usageReportProvider = FutureProvider.autoDispose.family<UsageReport, int>((ref, days) async {
  final now = ref.watch(clockProvider)();
  // Until tomorrow: phones east of here are already there.
  return UsageReport.of(
    await ref
        .watch(usageRepositoryProvider)
        .between(now.subtract(Duration(days: days - 1)), now.add(const Duration(days: 1))),
  );
});
