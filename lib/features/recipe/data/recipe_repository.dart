import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/failure.dart';
import '../domain/recipe.dart';

/// Who signs a validated recipe.
typedef Signature = ({String uid, String nom});

abstract interface class RecipeRepository {
  /// Null when the recipe does not exist, or is no longer published.
  Stream<Recipe?> watch(String id);
  Stream<List<Recipe>> watchCuisine(String cuisineId);

  /// Only what a cook has validated: the list anyone may read.
  Stream<List<Recipe>> watchValidated(String cuisineId);

  /// Saves a draft, or publishes when [signature] is given. Returns the recipe as saved.
  /// An empty [Recipe.id] creates a new recipe.
  Future<Recipe> save(Recipe recipe, {Signature? signature});
}

class FirestoreRecipeRepository implements RecipeRepository {
  final _recipes = FirebaseFirestore.instance.collection('recettes');

  /// Stays open after an error: when the network comes back, the server's answer replaces "no connection".
  @override
  Stream<Recipe?> watch(String id) => _recipes
      .doc(id)
      .snapshots(includeMetadataChanges: true)
      .transform(
        StreamTransformer.fromHandlers(
          handleData: (snapshot, sink) {
            final data = snapshot.data();
            // Offline and never opened: the cache knows nothing, which is not the same as "removed".
            if (data == null && snapshot.metadata.isFromCache) {
              sink.addError(
                const Failure(
                  'Pas de connexion. Vérifie ton réseau et réessaie.',
                  en: 'No connection. Check your network and try again.',
                  reason: 'hors_ligne',
                ),
              );
              return;
            }
            sink.add(data == null ? null : Recipe.fromMap(id, data));
          },
          handleError: (error, stack, sink) {
            // Back to draft: Firestore cuts the listener instead of sending "absent".
            if (error is FirebaseException && error.code == 'permission-denied') {
              sink.add(null);
            } else {
              sink.addError(error, stack);
            }
          },
        ),
      );

  @override
  Stream<List<Recipe>> watchCuisine(String cuisineId) => _recipes
      .where('cuisineId', isEqualTo: cuisineId)
      .orderBy('modifieeLe', descending: true)
      .snapshots()
      .map((s) => [for (final d in s.docs) Recipe.fromMap(d.id, d.data())]);

  @override
  Stream<List<Recipe>> watchValidated(String cuisineId) => _recipes
      .where('cuisineId', isEqualTo: cuisineId)
      .where('statut', isEqualTo: 'validee')
      .snapshots()
      .map((s) => [for (final d in s.docs) Recipe.fromMap(d.id, d.data())]);

  @override
  Future<Recipe> save(Recipe recipe, {Signature? signature}) async {
    final ref = recipe.id.isEmpty ? _recipes.doc() : _recipes.doc(recipe.id);
    final data = {
      ...recipe.contentToMap(),
      'statut': signature == null ? 'brouillon' : 'validee',
      'validee_par': signature?.uid,
      'validee_par_nom': signature?.nom,
      'version': recipe.version + 1,
    };
    // A transaction fails offline instead of waiting silently, and detects a concurrent change.
    await FirebaseFirestore.instance.runTransaction((transaction) async {
      if (recipe.id.isNotEmpty) {
        final current = (await transaction.get(ref)).data();
        if (current?['version'] != recipe.version) {
          throw const Failure(
            'Quelqu’un a modifié cette recette pendant ce temps. Copie ton texte, puis rouvre la fiche.',
            en: 'Someone changed this recipe meanwhile. Copy your text, then reopen the recipe.',
            reason: 'conflit',
          );
        }
      }
      transaction.set(ref, {...data, 'modifieeLe': FieldValue.serverTimestamp()});
    });
    return Recipe.fromMap(ref.id, data);
  }
}

final recipeRepositoryProvider = Provider<RecipeRepository>((ref) => FirestoreRecipeRepository());

final recipeProvider = StreamProvider.autoDispose.family<Recipe?, String>(
  (ref, id) => ref.watch(recipeRepositoryProvider).watch(id),
);

final cuisineRecipesProvider = StreamProvider.autoDispose.family<List<Recipe>, String>(
  (ref, cuisineId) => ref.watch(recipeRepositoryProvider).watchCuisine(cuisineId),
);

final validatedRecipesProvider = StreamProvider.autoDispose.family<List<Recipe>, String>(
  (ref, cuisineId) => ref.watch(recipeRepositoryProvider).watchValidated(cuisineId),
);
