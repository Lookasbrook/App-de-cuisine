import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../domain/ingredient.dart';

abstract interface class IngredientRepository {
  /// The closed list, sorted by name.
  Stream<List<Ingredient>> watchAll();
}

class FirestoreIngredientRepository implements IngredientRepository {
  @override
  Stream<List<Ingredient>> watchAll() => FirebaseFirestore.instance.collection('ingredients').snapshots().map((s) {
    final list = [for (final d in s.docs) Ingredient.fromMap(d.id, d.data())];
    return list..sort((a, b) => fold(a.nom).compareTo(fold(b.nom)));
  });
}

final ingredientRepositoryProvider = Provider<IngredientRepository>((ref) => FirestoreIngredientRepository());

final ingredientsProvider = StreamProvider<List<Ingredient>>(
  (ref) => ref.watch(ingredientRepositoryProvider).watchAll(),
);

final ingredientsByIdProvider = Provider<AsyncValue<Map<String, Ingredient>>>(
  (ref) => ref.watch(ingredientsProvider).whenData((list) => {for (final i in list) i.id: i}),
);
