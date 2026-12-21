import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/assistant.dart';

abstract interface class AssistantRepository {
  Future<AssistantTurn> start(Map<String, Object?> installation);
  Future<AssistantTurn> answer(AssistantTurn question, AssistantAnswer answer);
}

class FunctionsAssistantRepository implements AssistantRepository {
  @override
  Future<AssistantTurn> start(Map<String, Object?> installation) =>
      _call({'etape': 'debut', 'installation': installation});

  @override
  Future<AssistantTurn> answer(AssistantTurn question, AssistantAnswer answer) => _call({
    'etape': question.step,
    'reponse': answer.toMap(),
    'installation': question.installation,
    'appareilPropose': question.proposedAppliance,
  });

  Future<AssistantTurn> _call(Map<String, Object?> input) async {
    final result = await appFunctions.httpsCallable('assistantCuisine').call<Object?>(input);
    return AssistantTurn.fromMap(Map<String, dynamic>.from(result.data! as Map));
  }
}

final assistantRepositoryProvider = Provider<AssistantRepository>((ref) => FunctionsAssistantRepository());
