import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../auth/auth_providers.dart';
import '../domain/kitchen.dart';

abstract interface class KitchenRepository {
  Stream<KitchenConfig?> watchConfig(String uid);
  Stream<Map<String, PantryItem>> watchArticles(String uid);
  Stream<List<Appliance>> watchCatalogue();
  Future<void> saveConfig(String uid, KitchenConfig config);

  /// Adds or replaces [set] and deletes [remove]; other items are untouched.
  Future<void> updateArticles(String uid, {Map<String, PantryItem> set, Iterable<String> remove});
}

class FirestoreKitchenRepository implements KitchenRepository {
  final _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _doc(String uid, String name) => _db.doc('users/$uid/cuisine/$name');

  @override
  Stream<KitchenConfig?> watchConfig(String uid) => _doc(uid, 'config').snapshots().map((s) {
    final data = s.data();
    return data == null ? null : KitchenConfig.fromMap(data);
  });

  @override
  Stream<Map<String, PantryItem>> watchArticles(String uid) => _doc(uid, 'articles').snapshots().map((s) {
    final articles = s.data()?['articles'];
    if (articles is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in articles.entries)
        if (value is Map) '$key': PantryItem.fromMap(Map<String, dynamic>.from(value)),
    };
  });

  @override
  Stream<List<Appliance>> watchCatalogue() => _db.collection('appareils').snapshots().map((s) {
    final list = [for (final d in s.docs) Appliance.fromMap(d.id, d.data())];
    return list..sort((a, b) => fold(a.nom).compareTo(fold(b.nom)));
  });

  @override
  Future<void> saveConfig(String uid, KitchenConfig config) => _send(_doc(uid, 'config').set(config.toMap()));

  @override
  Future<void> updateArticles(
    String uid, {
    Map<String, PantryItem> set = const {},
    Iterable<String> remove = const [],
  }) => _send(
    _doc(uid, 'articles').set({
      'articles': <String, Object>{
        for (final MapEntry(:key, :value) in set.entries) key: value.toMap(),
        for (final id in remove) id: FieldValue.delete(),
      },
    }, SetOptions(merge: true)),
  );

  /// Offline, Firestore applies the change locally and only answers once back online: do not block the screen.
  Future<void> _send(Future<void> write) =>
      write.timeout(const Duration(seconds: 6), onTimeout: () => debugPrint('[cuisine] écriture en attente du réseau'));
}

final kitchenRepositoryProvider = Provider<KitchenRepository>((ref) => FirestoreKitchenRepository());

final _configProvider = StreamProvider<KitchenConfig?>(
  (ref) => ref.watch(kitchenRepositoryProvider).watchConfig(ref.watch(currentUidProvider)),
);
final _articlesProvider = StreamProvider<Map<String, PantryItem>>(
  (ref) => ref.watch(kitchenRepositoryProvider).watchArticles(ref.watch(currentUidProvider)),
);
final applianceCatalogueProvider = StreamProvider<List<Appliance>>(
  (ref) => ref.watch(kitchenRepositoryProvider).watchCatalogue(),
);

final kitchenProvider = Provider<AsyncValue<Kitchen>>((ref) {
  final config = ref.watch(_configProvider);
  final articles = ref.watch(_articlesProvider);
  if (config.hasValue && articles.hasValue) {
    return AsyncData(Kitchen(config: config.value, articles: articles.value!));
  }
  final failed = config.hasError ? config : articles;
  if (failed.hasError) return AsyncError(failed.error!, failed.stackTrace!);
  return const AsyncLoading();
});

extension KitchenRetry on WidgetRef {
  void retryKitchen() {
    invalidate(_configProvider);
    invalidate(_articlesProvider);
  }
}
