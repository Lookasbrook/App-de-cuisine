import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../../../core/json.dart';

/// What the agent said about a question on the recipe being cooked.
class AgentAnswer {
  const AgentAnswer({
    required this.questionId,
    required this.reponse,
    this.etape,
    this.minuteur,
    this.horsFiche = false,
    this.fromNotes = false,
    this.demo = false,
  });

  factory AgentAnswer.fromMap(Map<String, dynamic> map) => AgentAnswer(
    questionId: readString(map['questionId']),
    reponse: readString(map['reponse']),
    etape: map['etape'] is num ? readInt(map['etape']) : null,
    minuteur: map['minuteur'] is num ? readInt(map['minuteur']) : null,
    horsFiche: map['horsFiche'] == true,
    fromNotes: (map['notesUtilisees'] as List?)?.isNotEmpty ?? false,
    demo: map['demo'] == true,
  );

  final String questionId;
  final String reponse;

  /// Zero-based step the answer comes from.
  final int? etape;

  /// Seconds of the timer the answer offers. It only starts when the person taps it.
  final int? minuteur;

  /// The recipe does not say: the agent declines instead of inventing.
  final bool horsFiche;

  /// Answered by the free demo AI of the development project, not by the real assistant.
  final bool demo;

  /// The answer uses a correction a cook made earlier.
  final bool fromNotes;
}

/// A question waiting for a cook's verdict.
class AgentQuestion {
  const AgentQuestion({
    required this.id,
    required this.recetteId,
    required this.recetteTitre,
    required this.question,
    required this.reponse,
    this.etape,
    this.horsFiche = false,
  });

  final String id;
  final String recetteId;
  final String recetteTitre;
  final String question;
  final String reponse;
  final int? etape;
  final bool horsFiche;
}

abstract interface class AgentRepository {
  /// [servings] are the ones being cooked: the amounts in the answer follow them. [previous] gives meaning to « et après ? ».
  Future<AgentAnswer> ask({
    required String recipeId,
    required int? step,
    required String question,
    required Lang lang,
    int? servings,
    List<({String question, String answer})> previous = const [],
  });
  Stream<List<AgentQuestion>> watchPending(String cuisineId);

  /// [correction] is required when the answer is wrong: it becomes a note the agent uses from then on.
  Future<void> rate(String questionId, {required bool right, String? correction});
}

class FirebaseAgentRepository implements AgentRepository {
  final _questions = FirebaseFirestore.instance.collection('questionsAgent');

  @override
  Future<AgentAnswer> ask({
    required String recipeId,
    required int? step,
    required String question,
    required Lang lang,
    int? servings,
    List<({String question, String answer})> previous = const [],
  }) async {
    final result = await appFunctions.httpsCallable('repondreQuestion').call<Object?>({
      'recetteId': recipeId,
      'etape': step,
      'question': question,
      'langue': lang.code,
      'portions': servings,
      'historique': [
        for (final p in previous.skip(previous.length > 3 ? previous.length - 3 : 0))
          {'question': p.question, 'reponse': p.answer},
      ],
    });
    final answer = AgentAnswer.fromMap(Map<String, dynamic>.from(result.data! as Map));
    // An empty card would look like an answer; say it failed instead.
    if (answer.reponse.trim().isEmpty) {
      throw const Failure(
        'L’assistant ne répond pas en ce moment. Réessaie, ou continue sans lui.',
        en: 'The assistant isn’t answering right now. Try again, or continue without it.',
        reason: 'ia_indisponible',
      );
    }
    return answer;
  }

  @override
  Stream<List<AgentQuestion>> watchPending(String cuisineId) => _questions
      .where('cuisineId', isEqualTo: cuisineId)
      .where('statut', isEqualTo: 'a_noter')
      .orderBy('creeLe', descending: true)
      .limit(50)
      .snapshots()
      .map(
        (s) => [
          for (final d in s.docs)
            AgentQuestion(
              id: d.id,
              recetteId: readString(d['recetteId']),
              recetteTitre: readString(d['recetteTitre']),
              question: readString(d['question']),
              reponse: readString(d['reponse']),
              etape: d['etapeCitee'] is num ? readInt(d['etapeCitee']) : null,
              horsFiche: d['horsFiche'] == true,
            ),
        ],
      );

  @override
  Future<void> rate(String questionId, {required bool right, String? correction}) => appFunctions
      .httpsCallable('noterReponse')
      .call<Object?>({'questionId': questionId, 'verdict': right ? 'juste' : 'a_corriger', 'correction': ?correction});
}

final agentRepositoryProvider = Provider<AgentRepository>((ref) => FirebaseAgentRepository());

final pendingAgentQuestionsProvider = StreamProvider.autoDispose.family<List<AgentQuestion>, String>(
  (ref, cuisineId) => ref.watch(agentRepositoryProvider).watchPending(cuisineId),
);
