import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../auth/auth_providers.dart';
import '../domain/application.dart';

abstract interface class ApplicationRepository {
  Stream<Application?> watchMine(String uid);
  Future<void> send(String uid, Application application);
  Stream<List<Application>> watchPending();
  Future<void> accept(String uid, CuisineTarget target);
  Future<void> refuse(String uid);
}

class FirestoreApplicationRepository implements ApplicationRepository {
  final _applications = FirebaseFirestore.instance.collection('candidatures');

  @override
  Stream<Application?> watchMine(String uid) => _applications.doc(uid).snapshots().map((s) {
    final data = s.data();
    return data == null ? null : Application.fromMap(uid, data);
  });

  @override
  Future<void> send(String uid, Application application) =>
      FirebaseFirestore.instance.runTransaction((transaction) async {
        transaction.set(_applications.doc(uid), {
          ...application.toMap(),
          'statut': ApplicationStatus.pending.id,
          'auteurId': uid,
          'creeLe': FieldValue.serverTimestamp(),
        });
      });

  @override
  Stream<List<Application>> watchPending() => _applications
      .where('statut', isEqualTo: ApplicationStatus.pending.id)
      .orderBy('creeLe')
      .snapshots()
      .map((s) => [for (final d in s.docs) Application.fromMap(d.id, d.data())]);

  @override
  Future<void> accept(String uid, CuisineTarget target) => _decide({
    'candidatureId': uid,
    'decision': 'accepter',
    ...switch (target) {
      ExistingCuisine(:final id) => {'cuisineId': id},
      NewCuisine(:final nom, :final pays, :final drapeau) => {
        'nouvelleCuisine': {'nom': nom, 'pays': pays, 'drapeau': drapeau},
      },
    },
  });

  @override
  Future<void> refuse(String uid) => _decide({'candidatureId': uid, 'decision': 'refuser'});

  Future<void> _decide(Map<String, Object> input) =>
      appFunctions.httpsCallable('traiterCandidature').call<Object?>(input);
}

final applicationRepositoryProvider = Provider<ApplicationRepository>((ref) => FirestoreApplicationRepository());

final myApplicationProvider = StreamProvider.autoDispose<Application?>(
  (ref) => ref.watch(applicationRepositoryProvider).watchMine(ref.watch(currentUidProvider)),
);

final pendingApplicationsProvider = StreamProvider.autoDispose<List<Application>>(
  (ref) => ref.watch(applicationRepositoryProvider).watchPending(),
);
