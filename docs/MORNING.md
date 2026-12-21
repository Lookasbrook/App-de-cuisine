# Au réveil

**Les tâches 1 à 7 sont codées et fusionnées dans `main`. Deux critères ne sont pas atteints : la relecture par Gemini et les 80 % sur 30 photos.**

## Ce qui marche
Joué à l'écran sur l'émulateur Android, avec les émulateurs Firebase et une fausse IA : connexion, assistant d'installation, liste, 3 plats, fiche, début du mode cuisine, photo (supprimée après analyse), signalement reçu par la bonne ressource, recette mise en fiche puis publiée, candidature acceptée par l'admin, minuteur qui sonne.

## Ce qui est testé
`flutter analyze` propre, 56 tests Flutter, 36 tests serveur, 54 tests dans l'émulateur Firebase, dont les règles.

## Pas vérifié
iPhone (build bloqué par macOS, voir le point 1), Crashlytics, connexion Google et Apple, vrai Gemini.

## Ce que tu dois faire
1. **Redémarrer le Mac** : deux services de fichiers de macOS sont figés. Ils bloquent `flutter analyze` et Xcode. Puis `flutter build ios --simulator --debug`.
2. **Firebase** : créer les projets dev et prod. La région Firestore ne se change plus ensuite ; je suggère Montréal. Remplir `config/dev.json` d'après `config/example.json`.
3. **Premier admin** : mettre `roles.admin` à `true` dans `users/{ton uid}`.
4. **Clé Gemini** : projet avec facturation et alerte de budget, puis `firebase functions:secrets:set GEMINI_API_KEY`.
5. **Comptes Apple et Google** : connexions, et identifiant définitif à la place de `com.example.appcuisine`.
6. **30 photos** : suivre `banc_essai/LISEZMOI.md`.
7. **CLI Gemini** : le connecter pour obtenir la relecture demandée.

## Les 3 points les plus risqués
Relevés par Claude, pas par Gemini.
1. **Le vrai Gemini n'a jamais été appelé.** Format des appels et qualité restent à prouver.
2. **Aucune vraie cuisinière n'a validé les 5 recettes.** Allergènes et régimes ne sont pas gérés.
3. **Avant la bêta** : App Check (sinon des comptes multiples font monter la facture IA), suppression de compte (exigée par Apple), Loi 25.

## Prochaine commande
```
tool/check.sh
```


## Refonte visuelle (21 déc.)

Tous les écrans ont été repris : voir `docs/DESIGN.md` pour les couleurs, les polices et les règles. Deux ajouts techniques :
- `assets/fonts/` : Bricolage Grotesque et DM Sans, avec leur licence OFL ;
- `test/flutter_test_config.dart` : les tests de widgets tournent à la taille d'un téléphone.
