import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/admin_dashboard.dart';

/// The admin reads and changes the app only through functions: `config` and the counters stay closed to the app.
abstract interface class AdminRepository {
  Future<AdminDashboard> load();
  Future<AiState> setAgent({bool? agentActif, int? plafondIaParJour});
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
}

final adminRepositoryProvider = Provider<AdminRepository>((ref) => FunctionsAdminRepository());

final adminDashboardProvider = FutureProvider.autoDispose<AdminDashboard>(
  (ref) => ref.watch(adminRepositoryProvider).load(),
);
