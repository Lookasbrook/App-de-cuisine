import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/admin_dashboard.dart';
import '../domain/unknown_appliance.dart';

/// The admin reads and changes the app only through functions: `config` and the counters stay closed to the app.
abstract interface class AdminRepository {
  Future<AdminDashboard> load();
  Future<AiState> setAgent({bool? agentActif, int? plafondIaParJour});
  Future<void> setCuisineVisible(String cuisineId, {required bool visible});
  Future<void> addCook(String cuisineId, String email);
  Future<void> removeCook(String cuisineId, String uid);
  Future<UnknownAppliances> unknownAppliances();
  Future<void> addAppliance(NewAppliance appliance);
}

class FunctionsAdminRepository implements AdminRepository {
  @override
  Future<AdminDashboard> load() async {
    final result = await appFunctions.httpsCallable('lireTableauAdmin').call<Object?>(<String, Object>{});
    return AdminDashboard.fromMap(result.data is Map ? result.data! as Map : const {});
  }

  @override
  Future<AiState> setAgent({bool? agentActif, int? plafondIaParJour}) async {
    final result = await appFunctions.httpsCallable('reglerAgent').call<Object?>({
      'agentActif': ?agentActif,
      'plafondIaParJour': ?plafondIaParJour,
    });
    return AiState.fromMap(result.data);
  }

  @override
  Future<void> setCuisineVisible(String cuisineId, {required bool visible}) =>
      _call('modifierCuisine', {'cuisineId': cuisineId, 'actif': visible});

  @override
  Future<void> addCook(String cuisineId, String email) =>
      _call('changerRessource', {'cuisineId': cuisineId, 'action': 'ajouter', 'courriel': email});

  @override
  Future<void> removeCook(String cuisineId, String uid) =>
      _call('changerRessource', {'cuisineId': cuisineId, 'action': 'retirer', 'uid': uid});

  @override
  Future<UnknownAppliances> unknownAppliances() async {
    final result = await appFunctions.httpsCallable('listerAppareilsInconnus').call<Object?>(<String, Object>{});
    return UnknownAppliances.fromMap(result.data is Map ? result.data! as Map : const {});
  }

  @override
  Future<void> addAppliance(NewAppliance appliance) => _call('ajouterAppareil', {
    'nom': appliance.nom,
    if (appliance.nomEn.isNotEmpty) 'nom_en': appliance.nomEn,
    'type': appliance.type,
    'fonctions': appliance.fonctions,
  });
}

extension on FunctionsAdminRepository {
  Future<void> _call(String name, Map<String, Object> input) => appFunctions.httpsCallable(name).call<Object?>(input);
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) => FunctionsAdminRepository());

/// Counted on the server from every kitchen: read only when the page is open.
final unknownAppliancesProvider = FutureProvider.autoDispose<UnknownAppliances>(
  (ref) => ref.watch(adminRepositoryProvider).unknownAppliances(),
);

final adminDashboardProvider = FutureProvider.autoDispose<AdminDashboard>(
  (ref) => ref.watch(adminRepositoryProvider).load(),
);
