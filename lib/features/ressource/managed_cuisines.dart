import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/domain/session.dart';
import '../cuisine_choice/data/cuisine_repository.dart';
import '../cuisine_choice/domain/cuisine.dart';

/// Cuisines this account may edit: its own, or all of them for an admin.
final managedCuisinesProvider = Provider<AsyncValue<List<Cuisine>>>((ref) {
  final session = ref.watch(sessionProvider);
  final roles = session is SignedIn ? session.profile.roles : const Roles();
  return ref
      .watch(cuisinesProvider)
      .whenData(
        (all) => [
          for (final c in all)
            if (roles.admin || roles.ressource.contains(c.id)) c,
        ],
      );
});

class SelectedCuisine extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String id) => state = id;
}

final _selectedProvider = NotifierProvider<SelectedCuisine, String?>(SelectedCuisine.new);

extension ManagedCuisineRef on WidgetRef {
  void selectCuisine(String id) => read(_selectedProvider.notifier).select(id);

  /// The selected cuisine, or the first one.
  Cuisine? currentCuisine(List<Cuisine> managed) {
    final id = watch(_selectedProvider);
    for (final cuisine in managed) {
      if (cuisine.id == id) return cuisine;
    }
    return managed.firstOrNull;
  }
}
