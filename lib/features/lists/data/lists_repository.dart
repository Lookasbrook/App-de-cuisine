import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../auth/auth_providers.dart';
import '../domain/shopping_item.dart';

/// The person's shopping list and favourite dishes (users/{uid}/cuisine/courses and /favoris).
abstract interface class ListsRepository {
  Stream<Map<String, ShoppingItem>> watchShopping(String uid);
  Future<void> updateShopping(String uid, {Map<String, ShoppingItem> set, Iterable<String> remove});
  Stream<List<String>> watchFavourites(String uid);
  Future<void> setFavourite(String uid, String recipeId, bool favourite);

  /// Dishes without a recipe yet that the person would like to cook (`Specialty.id`).
  Stream<List<String>> watchWishes(String uid);
  Future<void> setWish(String uid, String dishId, bool wanted);
}

class FirestoreListsRepository implements ListsRepository {
  final _db = FirebaseFirestore.instance;

  DocumentReference<Map<String, dynamic>> _doc(String uid, String name) => _db.doc('users/$uid/cuisine/$name');

  @override
  Stream<Map<String, ShoppingItem>> watchShopping(String uid) => _doc(uid, 'courses').snapshots().map((s) {
    final items = s.data()?['articles'];
    if (items is! Map) return const {};
    return {
      for (final MapEntry(:key, :value) in items.entries)
        if (value is Map) '$key': ShoppingItem.fromMap(Map<String, dynamic>.from(value)),
    };
  });

  @override
  Future<void> updateShopping(
    String uid, {
    Map<String, ShoppingItem> set = const {},
    Iterable<String> remove = const [],
  }) => _send(
    _doc(uid, 'courses').set({
      'articles': <String, Object>{
        for (final MapEntry(:key, :value) in set.entries) key: value.toMap(),
        for (final id in remove) id: FieldValue.delete(),
      },
    }, SetOptions(merge: true)),
  );

  @override
  Stream<List<String>> watchFavourites(String uid) =>
      _doc(uid, 'favoris').snapshots().map((s) => readStrings(s.data()?['recettes']));

  @override
  Future<void> setFavourite(String uid, String recipeId, bool favourite) => _send(
    _doc(uid, 'favoris').set({
      'recettes': favourite ? FieldValue.arrayUnion([recipeId]) : FieldValue.arrayRemove([recipeId]),
    }, SetOptions(merge: true)),
  );

  @override
  Stream<List<String>> watchWishes(String uid) =>
      _doc(uid, 'favoris').snapshots().map((s) => readStrings(s.data()?['envies']));

  @override
  Future<void> setWish(String uid, String dishId, bool wanted) => _send(
    _doc(uid, 'favoris').set({
      'envies': wanted ? FieldValue.arrayUnion([dishId]) : FieldValue.arrayRemove([dishId]),
    }, SetOptions(merge: true)),
  );

  /// Offline, Firestore applies the change locally and only answers once back online: do not block the screen.
  Future<void> _send(Future<void> write) =>
      write.timeout(const Duration(seconds: 6), onTimeout: () => debugPrint('[listes] écriture en attente du réseau'));
}

final listsRepositoryProvider = Provider<ListsRepository>((ref) => FirestoreListsRepository());

final shoppingProvider = StreamProvider<Map<String, ShoppingItem>>(
  (ref) => ref.watch(listsRepositoryProvider).watchShopping(ref.watch(currentUidProvider)),
);

final favouritesProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(listsRepositoryProvider).watchFavourites(ref.watch(currentUidProvider)),
);

final wishesProvider = StreamProvider<List<String>>(
  (ref) => ref.watch(listsRepositoryProvider).watchWishes(ref.watch(currentUidProvider)),
);
