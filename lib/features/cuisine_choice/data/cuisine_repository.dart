import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/cuisine.dart';

abstract interface class CuisineRepository {
  Stream<List<Cuisine>> watchAll();
}

class FirestoreCuisineRepository implements CuisineRepository {
  @override
  Stream<List<Cuisine>> watchAll() => FirebaseFirestore.instance
      .collection('cuisines')
      .orderBy('nom')
      .snapshots()
      .map((s) => [for (final d in s.docs) Cuisine.fromMap(d.id, d.data())]);
}

final cuisineRepositoryProvider = Provider<CuisineRepository>((ref) => FirestoreCuisineRepository());

final cuisinesProvider = StreamProvider<List<Cuisine>>((ref) => ref.watch(cuisineRepositoryProvider).watchAll());

/// A cuisine's flag, drawn on dishes that have no photo yet.
final cuisineFlagProvider = Provider.family<String?, String>(
  (ref, id) => ref.watch(cuisinesProvider).value?.where((c) => c.id == id).firstOrNull?.drapeau,
);
