import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

/// An error whose message can be shown to the user as is.
class Failure implements Exception {
  const Failure(this.message, {this.reason = 'inconnue'});

  final String message;

  /// Stable code, safe for Analytics.
  final String reason;

  factory Failure.from(Object error) {
    if (error is Failure) return error;
    // The user only sees a simple sentence: keep the technical cause for developers.
    debugPrint('[erreur] ${error is FirebaseException ? '${error.plugin}/${error.code}: ${error.message}' : error}');
    if (error is FirebaseFunctionsException) {
      final details = error.details;
      final reason = details is Map ? details['raison'] as String? : null;
      // Our functions always send a reason with a readable message; anything else is technical.
      if (reason != null) return Failure(error.message ?? _generic, reason: reason);
      return const Failure('Le service ne répond pas. Vérifie ta connexion et réessaie.', reason: 'service');
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' || 'unauthorized' => const Failure("Tu n'as pas accès à ce contenu.", reason: 'acces'),
        'unavailable' ||
        'network-request-failed' ||
        'retry-limit-exceeded' => const Failure('Pas de connexion. Vérifie ton réseau et réessaie.', reason: 'reseau'),
        _ => const Failure(_generic),
      };
    }
    return const Failure(_generic);
  }

  static const _generic = "Quelque chose n'a pas marché. Réessaie.";

  @override
  String toString() => 'Failure($reason): $message';
}
