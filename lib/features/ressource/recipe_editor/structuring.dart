import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import 'domain/structured_recipe.dart';

typedef StructureRecipe = Future<StructuredRecipe> Function(String cuisineId, String text);

final structureRecipeProvider = Provider<StructureRecipe>(
  (ref) => (cuisineId, text) async {
    final result = await appFunctions.httpsCallable('structurerRecette').call<Object?>({
      'cuisineId': cuisineId,
      'texte': text,
    });
    return StructuredRecipe.fromMap(cuisineId, Map<String, dynamic>.from(result.data! as Map));
  },
);
