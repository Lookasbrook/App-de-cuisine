import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';
import '../../kitchen/data/kitchen_repository.dart';
import '../../profile/profile_providers.dart';
import '../domain/suggestion.dart';

abstract interface class SuggestionRepository {
  /// Null means "surprends-moi".
  Future<Suggestions> suggest(String? cuisineId);
}

class FunctionsSuggestionRepository implements SuggestionRepository {
  @override
  Future<Suggestions> suggest(String? cuisineId) async {
    final result = await appFunctions.httpsCallable('proposerPlats').call<Object?>({'cuisineId': cuisineId});
    final data = Map<String, dynamic>.from(result.data! as Map);
    return Suggestions(
      plats: [for (final p in readMaps(data['plats'])) DishSuggestion.fromMap(p)],
      aucuneRecettePourCuisine: data['aucuneRecettePourCuisine'] == true,
      ecartes: readInt(data['ecartes']),
    );
  }
}

final suggestionRepositoryProvider = Provider<SuggestionRepository>((ref) => FunctionsSuggestionRepository());

final suggestionsProvider = FutureProvider.autoDispose.family<Suggestions, String?>((ref, cuisineId) {
  // A new allergy, diet or goal must never leave yesterday's dishes on screen. What is in the kitchen counts too.
  ref
    ..watch(foodProfileProvider)
    ..watch(kitchenProvider.select((k) => (k.value?.articles.keys.toList()?..sort())?.join(',')));
  return ref.watch(suggestionRepositoryProvider).suggest(cuisineId);
});
