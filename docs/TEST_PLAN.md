# Plan de tests

Commande unique : `tool/check.sh` (analyse, tests Flutter, compilation TypeScript, tests unitaires, tests dans l'émulateur).

| Niveau | Outil | Dépend de |
| --- | --- | --- |
| Logique et écrans | `flutter test` | rien (faux dépôts) |
| Logique serveur | `npm run test:unit` | rien (faux fournisseur IA) |
| Règles et fonctions | `npm run test:emulator` | émulateurs Firebase |
| Bout en bout | `flutter test integration_test` | un simulateur et les émulateurs |

## Par tâche

| # | Tests automatiques | Réussi quand | Reste à faire par Guy |
| --- | --- | --- | --- |
| 1 | L'app démarre ; une erreur non gérée atteint le service de plantage ; une version release sans configuration est refusée | L'app démarre sur simulateur iPhone et Android | Plantage de test visible dans la console Crashlytics ; appareils physiques |
| 2 | Garde du routeur pour chaque rôle, y compris pendant le chargement ; messages d'erreur de connexion ; annulation Google ou Apple | Sans rôle, `/ressource` renvoie à l'accueil **et** les règles refusent les données | Connexion Google et Apple réelles |
| 3 | Règles F1 à F14 et S1 à S4 ; cohérence des données de départ (150 ingrédients, substituts existants) | Un utilisateur ne lit pas un brouillon et n'écrit rien dans les données communes | |
| 4 | Validation de la fiche ; conflit de version ; écoute d'un utilisateur pendant une validation | La recette arrive en moins de 60 s chez l'utilisateur | Essai par une vraie personne ressource |
| 5 | Score : chaque règle de FUNCTIONS_API.md ; portions ; groupes d'ingrédients ; minuteur ; parcours complet | Avec les 5 recettes, le plat le plus faisable est premier | |
| 6 | Filtre de la liste fermée ; réponse illisible ; panne ; quota ; photo d'un autre ; photo supprimée après succès **et** après erreur ; chaque étape de l'assistant ; rien d'écrit avant confirmation | Les ingrédients vont dans la bonne zone après confirmation | Banc d'essai de 30 photos (F1 ≥ 0,80) |
| 7 | Un signalement est lu par la bonne ressource et pas par l'autre ; candidature, acceptation, rôle actif ; double traitement refusé | Le signalement et la candidature arrivent au bon endroit | |

## Cas limites à couvrir

- Cuisine vide : les plats sortent quand même, avec tout en manquant. → `functions/test/emulator/proposerPlats.test.ts`
- Article périmé hier, aujourd'hui, dans 3 jours, dans 4 jours ; passage de minuit à Montréal. → `functions/test/unit/score.test.ts`, `test/features/kitchen/kitchen_test.dart`
- Recette repassée en brouillon pendant qu'elle est ouverte. → `test/features/journey/journey_test.dart` (fiche et mode cuisine)
- Un même article demandé comme substitut par deux ingrédients. → `score.test.ts` « un article ne remplace qu'un ingrédient »
- Id d'ingrédient supprimé de la liste mais encore dans une cuisine. → `score.test.ts`, et l'éditeur des cuisinières le signale
- Portions : 5 oignons pour 4 → 1,25 pour 1, affiché « 1 ¼ ». → `journey_test.dart`, `recipe_test.dart`
- Suppression du compte : tout ce qui est à la personne part, le reste perd son uid. → `functions/test/emulator/compte.test.ts`, `test/features/home/delete_account_test.dart`
