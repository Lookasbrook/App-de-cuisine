import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/json.dart';
import '../../recipe/domain/recipe.dart';

class Report {
  const Report({
    required this.id,
    required this.recetteId,
    required this.recetteTitre,
    required this.message,
    this.etape,
    this.resolu = false,
  });

  final String id;
  final String recetteId;
  final String recetteTitre;
  final String message;

  /// Zero-based step, or null for the whole recipe.
  final int? etape;
  final bool resolu;
}

abstract interface class ReportRepository {
  Future<void> send(String uid, Recipe recipe, {required String message, int? etape});
  Stream<List<Report>> watchCuisine(String cuisineId);
  Future<void> setResolved(String id, {required bool resolved});
}

class FirestoreReportRepository implements ReportRepository {
  final _reports = FirebaseFirestore.instance.collection('signalements');

  @override
  Future<void> send(String uid, Recipe recipe, {required String message, int? etape}) {
    final ref = _reports.doc();
    // Transaction: fails at once offline, instead of claiming it was sent.
    return FirebaseFirestore.instance.runTransaction((transaction) async {
      transaction.set(ref, {
        'recetteId': recipe.id,
        'recetteTitre': recipe.titre,
        // The rules check it against the recipe: it decides who receives the report.
        'cuisineId': recipe.cuisineId,
        'etape': etape,
        'message': message,
        'auteurId': uid,
        'statut': 'nouveau',
        'creeLe': FieldValue.serverTimestamp(),
      });
    });
  }

  @override
  Stream<List<Report>> watchCuisine(String cuisineId) => _reports
      .where('cuisineId', isEqualTo: cuisineId)
      .orderBy('creeLe', descending: true)
      .limit(100)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            Report(
              id: d.id,
              recetteId: readString(d['recetteId']),
              recetteTitre: readString(d['recetteTitre']),
              message: readString(d['message']),
              etape: d['etape'] is num ? readInt(d['etape']) : null,
              resolu: d['statut'] == 'resolu',
            ),
        ],
      );

  @override
  Future<void> setResolved(String id, {required bool resolved}) =>
      _reports.doc(id).update({'statut': resolved ? 'resolu' : 'nouveau'});
}

final reportRepositoryProvider = Provider<ReportRepository>((ref) => FirestoreReportRepository());

final cuisineReportsProvider = StreamProvider.autoDispose.family<List<Report>, String>(
  (ref, cuisineId) => ref.watch(reportRepositoryProvider).watchCuisine(cuisineId),
);
