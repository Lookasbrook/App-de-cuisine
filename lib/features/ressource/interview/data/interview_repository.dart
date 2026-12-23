import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/firebase/firebase_bootstrap.dart';
import '../../../../core/json.dart';
import '../../../../core/lang.dart';

enum InterviewRubrique {
  // The way it is made and the seasoning first: that is what the assistant lacks most.
  cuisson('cuisson', 'Préparation et cuisson', 'Method and cooking'),
  assaisonnement('assaisonnement', 'Épices et goût', 'Spices and taste'),
  ingredients('ingredients', 'Ingrédients', 'Ingredients'),
  conservation('conservation', 'Garder et servir', 'Storing and serving');

  const InterviewRubrique(this.id, this.label, this.labelEn);

  final String id;
  final String label;
  final String labelEn;

  String labelIn(Lang lang) => lang.t(label, labelEn);

  static InterviewRubrique? fromId(String? id) => InterviewRubrique.values.where((r) => r.id == id).firstOrNull;
}

@immutable
class InterviewReply {
  const InterviewReply({
    required this.question,
    required this.versionRecette,
    this.noteProposee,
    this.etape,
    this.modifierRecette = false,
    this.raisonModification,
    this.demo = false,
  });

  final String question;
  final String? noteProposee;
  final int? etape;
  final bool modifierRecette;
  final String? raisonModification;
  final int versionRecette;
  final bool demo;

  factory InterviewReply.fromMap(Map<String, dynamic> map) => InterviewReply(
    question: readString(map['question']),
    noteProposee: map['noteProposee'] is String ? map['noteProposee'] as String : null,
    etape: map['etape'] is int ? map['etape'] as int : null,
    modifierRecette: map['modifierRecette'] == true,
    raisonModification: map['raisonModification'] is String ? map['raisonModification'] as String : null,
    versionRecette: readInt(map['versionRecette'], 1),
    demo: map['demo'] == true,
  );
}

@immutable
class RecipeTruthNote {
  const RecipeTruthNote({
    required this.id,
    required this.texte,
    this.question = '',
    this.rubrique,
    this.etape,
    this.versionRecette,
    this.source = 'rating',
    this.statut = 'approuvee',
  });

  final String id;
  final String texte;
  final String question;
  final String? rubrique;
  final int? etape;
  final int? versionRecette;
  final String source;

  /// `approuvee`, `en_attente` or `refusee`: what the admin decided.
  final String statut;

  bool get approved => statut == 'approuvee';
  bool get pending => statut == 'en_attente';

  /// Whether the assistant uses it for this [version] of the recipe. Same rule as `loadNotes` on the server: a note
  /// without a version always counts.
  bool isCurrentFor(int version) => versionRecette == null || versionRecette == version;

  factory RecipeTruthNote.fromMap(String id, Map<String, dynamic> map) => RecipeTruthNote(
    id: id,
    texte: readString(map['texte']),
    question: readString(map['question']),
    rubrique: map['rubrique'] is String ? map['rubrique'] as String : null,
    etape: map['etape'] is int ? map['etape'] as int : null,
    versionRecette: map['versionRecette'] is int ? map['versionRecette'] as int : null,
    source: readString(map['source'], 'rating'),
    // Notes from before the approvals have none: they count.
    statut: readString(map['statut'], 'approuvee'),
  );
}

abstract interface class InterviewRepository {
  Future<InterviewReply> ask({
    required String recipeId,
    required InterviewRubrique rubrique,
    required List<({String question, String reponse})> history,
    String? currentQuestion,
    String? answer,
  });

  /// Returns the status of the note: `approuvee`, or `en_attente` until the admin has read it.
  Future<String> saveNote({
    required String recipeId,
    required int versionRecette,
    required InterviewRubrique rubrique,
    required String question,
    required String texte,
    int? etape,
  });

  Stream<List<RecipeTruthNote>> watchNotes(String recipeId, String cuisineId);
}

class FirebaseInterviewRepository implements InterviewRepository {
  final _db = FirebaseFirestore.instance;

  @override
  Future<InterviewReply> ask({
    required String recipeId,
    required InterviewRubrique rubrique,
    required List<({String question, String reponse})> history,
    String? currentQuestion,
    String? answer,
  }) async {
    final result = await appFunctions.httpsCallable('interviewerCuisiniere').call<Object?>({
      'recipeId': recipeId,
      'rubrique': rubrique.id,
      'historique': [
        for (final h in history) {'question': h.question, 'reponse': h.reponse},
      ],
      'questionCourante': ?currentQuestion,
      'reponse': ?answer,
    });
    return InterviewReply.fromMap(Map<String, dynamic>.from(result.data! as Map));
  }

  @override
  Future<String> saveNote({
    required String recipeId,
    required int versionRecette,
    required InterviewRubrique rubrique,
    required String question,
    required String texte,
    int? etape,
  }) async {
    final result = await appFunctions.httpsCallable('enregistrerNoteRecette').call<Object?>({
      'recipeId': recipeId,
      'versionRecette': versionRecette,
      'rubrique': rubrique.id,
      'question': question,
      'texte': texte,
      'etape': etape,
    });
    return readString((result.data! as Map)['statut'], 'approuvee');
  }

  @override
  Stream<List<RecipeTruthNote>> watchNotes(String recipeId, String cuisineId) => _db
      .collection('recettes/$recipeId/notes')
      .where('cuisineId', isEqualTo: cuisineId)
      .orderBy('creeLe', descending: true)
      .limit(50)
      .snapshots()
      .map((s) => [for (final d in s.docs) RecipeTruthNote.fromMap(d.id, d.data())]);
}

final interviewRepositoryProvider = Provider<InterviewRepository>((ref) => FirebaseInterviewRepository());

final recipeNotesProvider = StreamProvider.autoDispose
    .family<List<RecipeTruthNote>, ({String recipeId, String cuisineId})>(
      (ref, arg) => ref.watch(interviewRepositoryProvider).watchNotes(arg.recipeId, arg.cuisineId),
    );
