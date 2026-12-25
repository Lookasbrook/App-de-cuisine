import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';

import '../app/l10n/lang.dart';

/// An error whose message can be shown to the user as is.
class Failure implements Exception {
  const Failure(this.message, {this.reason = 'inconnue', this.en});

  /// In French; [en] is the English version (null for messages written by the server, still French only).
  final String message;
  final String? en;

  String messageIn(Lang lang) => lang == Lang.en ? (en ?? message) : message;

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
      if (reason != null) return Failure(error.message ?? _generic, reason: reason, en: serverEnglish[error.message]);
      // Refused before our code runs: App Check did not recognise the app, or the session is no longer valid.
      if (error.code == 'unauthenticated') {
        return const Failure(
          'L’app n’a pas pu être vérifiée. Ferme-la, rouvre-la, puis réessaie.',
          en: 'The app couldn’t be verified. Close it, open it again, then try again.',
          reason: 'app_non_verifiee',
        );
      }
      return const Failure(
        'Le service ne répond pas. Vérifie ta connexion et réessaie.',
        en: 'The service isn’t responding. Check your connection and try again.',
        reason: 'service',
      );
    }
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' || 'unauthorized' => const Failure(
          'Tu n’as pas accès à ce contenu.',
          en: 'You don’t have access to this content.',
          reason: 'acces',
        ),
        'unavailable' || 'network-request-failed' || 'retry-limit-exceeded' => const Failure(
          'Pas de connexion. Vérifie ton réseau et réessaie.',
          en: 'No connection. Check your network and try again.',
          reason: 'reseau',
        ),
        _ => const Failure(_generic, en: _genericEn),
      };
    }
    return const Failure(_generic, en: _genericEn);
  }

  /// English for the messages our functions write in French (functions/src). Others fall back to French.
  static const serverEnglish = {
    "L'assistant fait une pause. La recette reste complète : suis les étapes.":
        'The assistant is taking a break. The recipe is complete: follow the steps.',
    'La lecture de photo fait une pause. Coche tes ingrédients dans la liste.':
        'Photo reading is taking a break. Check your ingredients in the list.',
    "L'aide à la rédaction fait une pause. Remplis la fiche à la main.":
        'Writing help is taking a break. Fill in the recipe by hand.',
    'La reconnaissance fait une pause. Choisis une réponse proposée.':
        'Recognition is taking a break. Pick one of the answers.',
    'La recherche fait une pause. Tu peux toujours explorer les plats.':
        'Search is taking a break. You can still explore the dishes.',
    'Photo illisible. Reprends-la.': 'The photo can’t be read. Take it again.',
    "Ce format d'image n'est pas pris en charge.": 'This image format isn’t supported.',
    'Champ invalide : message.': 'Your search must be 1 to 500 characters long.',
    'Cette candidature est déjà traitée.': 'This application has already been handled.',
    'Décision invalide.': 'Invalid decision.',
    'Étape inconnue.': 'Unknown step.',
    'Verdict inconnu.': 'Unknown verdict.',
    "La réponse est illisible. Réessaie, ou continue sans l'assistant.":
        'The answer can’t be read. Try again, or continue without the assistant.',
    "L'assistant ne répond pas en ce moment. Réessaie, ou continue sans lui.":
        'The assistant isn’t answering right now. Try again, or continue without it.',
    'Candidature introuvable.': 'Application not found.',
    "Réservé à l'administrateur.": 'For the administrator only.',
    'Champ invalide : agentActif.': 'Invalid value for the AI switch.',
    'Rien à changer.': 'Nothing to change.',
    "Le courriel de ce compte n'est pas vérifié : la personne peut candidater depuis l'app.":
        'This account’s email isn’t verified: they can apply from the app.',
    "Champ invalide : actif.": 'Invalid value for the visibility.',
    "Une cuisine visible doit avoir au moins une cuisinière.": 'A visible cuisine needs at least one cook.',
    "Champ invalide : action.": 'Invalid action.',
    "Champ invalide : courriel.": 'This email address isn’t valid.',
    "Aucun compte avec ce courriel.": 'No account uses this email.',
    "Ce compte n'a pas encore ouvert l'app.": 'This account hasn’t opened the app yet.',
    "Cette personne cuisine déjà pour cette cuisine.": 'This person already cooks for this cuisine.',
    "Cette personne ne cuisine pas pour cette cuisine.": 'This person doesn’t cook for this cuisine.',
    "Masque d'abord la cuisine : elle n'aurait plus de cuisinière.": 'Hide the cuisine first: it would have no cook left.',
    "Type d'appareil invalide.": 'Invalid appliance type.',
    'Choisis au moins une fonction de cuisson.': 'Choose at least one cooking function.',
    "Nom d'appareil invalide.": 'Invalid appliance name.',
    'Cet appareil est déjà au catalogue.': 'This appliance is already in the catalogue.',
    'Réservé à la personne ressource de cette cuisine.': 'For this cuisine’s cook only.',
    "Tu as atteint la limite d'aujourd'hui. Reviens demain, ou continue sans l'assistant.":
        'You’ve reached today’s limit. Come back tomorrow, or continue without the assistant.',
    'Connecte-toi pour continuer.': 'Sign in to continue.',
    'Photo introuvable. Reprends-la.': 'Photo not found. Take it again.',
    "Cette photo n'est pas la tienne.": 'This photo isn’t yours.',
    'Photo manquante.': 'Photo missing.',
    "Cette cuisine n'est pas disponible.": 'This cuisine isn’t available.',
    'Cette cuisine existe déjà : choisis-la dans la liste.': 'This cuisine already exists: choose it from the list.',
    'Cuisine introuvable.': 'Cuisine not found.',
    'La liste des magasins ne répond pas. Réessaie, ou cherche sur la carte de ton téléphone.':
        'The shop list isn’t responding. Try again, or search on your phone’s map.',
    "Tu as fait beaucoup de recherches aujourd'hui. Cherche sur la carte de ton téléphone, ou reviens demain.":
        'You’ve searched a lot today. Search on your phone’s map, or come back tomorrow.',
    'Position invalide.': 'Invalid position.',
    'Demande invalide.': 'Invalid request.',
    "Cette recette n'existe plus.": 'This recipe no longer exists.',
    'Champ invalide : question.': 'Your question must be 3 to 300 characters long.',
    'Champ invalide : correction.': 'The correction must be 5 to 600 characters long.',
    "Cette question n'existe plus.": 'This question no longer exists.',
    'Cette réponse a déjà été notée.': 'This answer has already been rated.',
    'Seule une personne ressource de cette cuisine peut noter cette réponse.':
        'Only a cook of this cuisine can rate this answer.',
    'Liste de cuisines invalide.': 'Invalid cuisines list.',
    'Compte introuvable.': 'Account not found.',
    "Ce compte n'a pas encore vérifié son courriel.": 'This account has not verified its email yet.',
    'Aucun compte trouvé avec ce courriel.': 'No account found with this email.',
    "L'entretien IA fait une pause. Tu peux réessayer plus tard.":
        'The AI interview is taking a break. You can try again later.',
    'Rubrique invalide.': 'Invalid topic.',
    'Publie d’abord cette recette avant de l’affiner avec l’IA.':
        'Publish this recipe first before refining it with AI.',
    'Seule une cuisinière de cette cuisine peut affiner cette recette.':
        'Only a cook of this cuisine can refine this recipe.',
    'Étape invalide.': 'Invalid step.',
    'Cette recette n’est plus publiée.': 'This recipe is no longer published.',
    'Seule une cuisinière de cette cuisine peut documenter cette recette.':
        'Only a cook of this cuisine can document this recipe.',
    'La recette a été modifiée pendant l’entretien. Rouvre l’entretien pour enregistrer sur la nouvelle version.':
        'The recipe was edited during the interview. Reopen the interview to save on the new version.',
    'Cette note mentionne un ingrédient allergène absent de la fiche : ajoute-le dans la recette.':
        'This note mentions an allergen ingredient not listed in the recipe: add it to the recipe first.',
    'Seule une cuisinière de cette cuisine peut soumettre cette recette.':
        'Only a cook of this cuisine can submit this recipe.',
    "Cette contribution n'existe plus.": 'This contribution no longer exists.',
    'Cette contribution est déjà traitée.': 'This contribution has already been handled.',
    'Contribution invalide.': 'Invalid contribution.',
    "Cette note n'existe plus.": 'This note no longer exists.',
    'Cette fiche est incomplète : il faut au moins un ingrédient et une étape.':
        'This recipe is incomplete: it needs at least one ingredient and one step.',
    'La voix naturelle fait une pause. La voix de ton téléphone prend le relais.':
        'The natural voice is taking a break. Your phone’s voice takes over.',
  };

  static const _generic = 'Quelque chose n’a pas marché. Réessaie.';
  static const _genericEn = 'Something went wrong. Try again.';

  @override
  String toString() => 'Failure($reason): $message';
}

/// The sentence to show for [error], in the person's language.
String failureText(BuildContext context, Object error) => Failure.from(error).messageIn(context.lang);
