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

/// From one part of the world to another, so that every row shows several of them. Unknown cuisines come last.
const _tour = [
  'italie', 'vietnam', 'mexique', 'burkina', 'inde', 'liban', //
  'quebec', 'senegal', 'maroc', 'haiti', 'cote-ivoire', 'cameroun',
];

final cuisinesProvider = StreamProvider<List<Cuisine>>((ref) {
  int rank(Cuisine c) => _tour.contains(c.id) ? _tour.indexOf(c.id) : _tour.length;
  return ref
      .watch(cuisineRepositoryProvider)
      .watchAll()
      .map((all) => [...all]..sort((a, b) => rank(a) == rank(b) ? a.nom.compareTo(b.nom) : rank(a) - rank(b)));
});

/// A cuisine's flag, drawn on dishes that have no photo yet.
final cuisineFlagProvider = Provider.family<String?, String>(
  (ref, id) => ref.watch(cuisinesProvider).value?.where((c) => c.id == id).firstOrNull?.drapeau,
);

/// Whether a recipe's dish is served hot, from its cuisine's list of specialities.
final servedHotProvider = Provider.family<bool, String>(
  (ref, recipeId) => (ref.watch(cuisinesProvider).value ?? const []).any(
    (c) => c.specialites.any((s) => s.recetteId == recipeId && s.chaud),
  ),
);

/// The known dish a recipe card is about: its picture and its words, there before the recipe itself has loaded.
final dishOfRecipeProvider = Provider.family<Specialty?, String>(
  (ref, recipeId) => (ref.watch(cuisinesProvider).value ?? const <Cuisine>[])
      .expand((c) => c.specialites)
      .where((s) => s.recetteId == recipeId)
      .firstOrNull,
);

/// Shared by a dish's card and its page, so that the photo flies from one to the other.
String dishHeroTag(String recipeId) => 'plat-$recipeId';
