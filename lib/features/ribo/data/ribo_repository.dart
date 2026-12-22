import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/l10n/lang.dart';
import '../../../core/failure.dart';
import '../../../core/firebase/firebase_bootstrap.dart';
import '../domain/ribo_message.dart';

abstract interface class RiboRepository {
  Future<RiboReply> ask(String message, {required List<RiboMessage> history, required Lang lang});

  /// Wakes the server while the person is still typing, so that the first answer comes fast.
  Future<void> wake();
}

class FunctionsRiboRepository implements RiboRepository {
  @override
  Future<RiboReply> ask(String message, {required List<RiboMessage> history, required Lang lang}) async {
    final result = await appFunctions.httpsCallable('discuterAvecRibo').call<Object?>({
      'message': message,
      'langue': lang.code,
      'historique': [
        for (final m in history.skip(history.length > 8 ? history.length - 8 : 0))
          if (m.text.isNotEmpty)
            {
              'role': m.reply == null ? 'moi' : 'ribo',
              'texte': m.text,
              if (m.reply case final reply?) ...{
                'plats': [for (final d in reply.dishes) d.recetteId],
                'ingredients': reply.seen,
              },
            },
      ],
    });
    final reply = RiboReply.fromMap(Map<String, dynamic>.from(result.data! as Map));
    if (reply.message.trim().isEmpty) {
      throw const Failure(
        'La recherche ne répond pas en ce moment. Réessaie dans un instant.',
        en: 'Search isn’t answering right now. Try again in a moment.',
        reason: 'ia_indisponible',
      );
    }
    return reply;
  }

  @override
  Future<void> wake() async {
    try {
      await appFunctions.httpsCallable('discuterAvecRibo').call<Object?>({'reveil': true});
    } catch (error) {
      debugPrint('[ribo] réveil : $error');
    }
  }
}

final riboRepositoryProvider = Provider<RiboRepository>((ref) => FunctionsRiboRepository());
