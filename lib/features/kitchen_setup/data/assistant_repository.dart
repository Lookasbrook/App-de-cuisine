import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/assistant.dart';

abstract interface class AssistantRepository {
  Future<AssistantTurn> start(Map<String, Object?> installation);
  Future<AssistantTurn> answer(AssistantTurn question, AssistantAnswer answer);
}

class FunctionsAssistantRepository implements AssistantRepository {
  FunctionsAssistantRepository(this._lang);

  /// The assistant's questions come from the server, in the person's language.
  final Lang Function() _lang;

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
    final result = await appFunctions.httpsCallable('assistantCuisine').call<Object?>({
      ...input,
      'langue': _lang().code,
    });
    return AssistantTurn.fromMap(Map<String, dynamic>.from(result.data! as Map));
  }
}

final assistantRepositoryProvider = Provider<AssistantRepository>(
  (ref) => FunctionsAssistantRepository(() => ref.read(languageProvider) ?? Lang.fr),
);
