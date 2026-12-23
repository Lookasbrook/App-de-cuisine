import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';
import '../../auth/auth_providers.dart';
import '../../auth/domain/session.dart';

/// What a cook sent to the admin: a note for the AI, or a recipe to publish.
@immutable
class Contribution {
  const Contribution({
    required this.id,
    required this.type,
    required this.recetteId,
    this.recetteTitre = '',
    this.cuisineId = '',
    this.rubrique,
    this.question = '',
    this.texte = '',
    this.etape,
    this.versionRecette,
    this.auteurNom = '',
    this.statut = pending,
    this.noteId,
    this.commentaire = '',
  });

  static const note = 'note';
  static const recipe = 'recette';
  static const pending = 'en_attente';
  static const approved = 'approuvee';
  static const refused = 'refusee';

  final String id;

  /// [note] or [recipe].
  final String type;
  final String recetteId;
  final String recetteTitre;
  final String cuisineId;
  final String? rubrique;
  final String question;
  final String texte;

  /// From 0.
  final int? etape;
  final int? versionRecette;
  final String auteurNom;

  /// [pending], [approved] or [refused].
  final String statut;
  final String? noteId;

  /// What the admin tells the cook about a refusal. Empty when nothing was said.
  final String commentaire;

  bool get isNote => type == note;
  bool get isPending => statut == pending;

  factory Contribution.fromMap(String id, Map<String, dynamic> map) => Contribution(
    id: id,
    type: readString(map['type']),
    recetteId: readString(map['recetteId']),
    recetteTitre: readString(map['recetteTitre']),
    cuisineId: readString(map['cuisineId']),
    rubrique: map['rubrique'] is String ? map['rubrique'] as String : null,
    question: readString(map['question']),
    texte: readString(map['texte']),
    etape: map['etape'] is int ? map['etape'] as int : null,
    versionRecette: map['versionRecette'] is int ? map['versionRecette'] as int : null,
    auteurNom: readString(map['auteurNom']),
    statut: readString(map['statut'], pending),
    noteId: map['noteId'] is String ? map['noteId'] as String : null,
    commentaire: readString(map['commentaire']),
  );
}

abstract interface class ContributionRepository {
  /// Everything waiting for the admin, the latest first.
  Stream<List<Contribution>> watchPending();

  /// What this cook sent lately, with the admin's answers.
  Stream<List<Contribution>> watchMine(String uid);

  /// Asks the admin to publish this recipe. Sending it again replaces the request.
  Future<void> submitRecipe(String recipeId);

  /// [texte] replaces the words of a note being approved. [commentaire] tells the cook why it is refused.
  Future<void> review(String contributionId, {required bool approve, String? texte, String? commentaire});
}

class FirebaseContributionRepository implements ContributionRepository {
  final _contributions = FirebaseFirestore.instance.collection('contributions');

  @override
  Stream<List<Contribution>> watchPending() => _read(
    _contributions.where('statut', isEqualTo: Contribution.pending).orderBy('creeLe', descending: true).limit(100),
  );

  @override
  Stream<List<Contribution>> watchMine(String uid) =>
      _read(_contributions.where('auteurId', isEqualTo: uid).orderBy('creeLe', descending: true).limit(30));

  Stream<List<Contribution>> _read(Query<Map<String, dynamic>> query) =>
      query.snapshots().map((s) => [for (final d in s.docs) Contribution.fromMap(d.id, d.data())]);

  @override
  Future<void> submitRecipe(String recipeId) =>
      appFunctions.httpsCallable('soumettreRecette').call<Object?>({'recipeId': recipeId});

  @override
  Future<void> review(String contributionId, {required bool approve, String? texte, String? commentaire}) =>
      appFunctions.httpsCallable('traiterContribution').call<Object?>({
        'contributionId': contributionId,
        'decision': approve ? 'approuver' : 'refuser',
        'texte': ?texte,
        'commentaire': ?commentaire,
      });
}

final contributionRepositoryProvider = Provider<ContributionRepository>((ref) => FirebaseContributionRepository());

/// Empty for anyone but an admin: the security rules would refuse the list.
final pendingContributionsProvider = StreamProvider.autoDispose<List<Contribution>>((ref) {
  final admin = ref.watch(sessionProvider.select((s) => s is SignedIn && s.profile.roles.admin));
  return admin ? ref.watch(contributionRepositoryProvider).watchPending() : Stream.value(const []);
});

final myContributionsProvider = StreamProvider.autoDispose<List<Contribution>>(
  (ref) => ref.watch(contributionRepositoryProvider).watchMine(ref.watch(currentUidProvider)),
);
