# Journal de la nuit du 20 au 21 décembre 2026

| Heure | Fait | Décision et raison | Bloqué |
| --- | --- | --- | --- |
| 23:13 | Lecture de CLAUDE.md et du cahier des charges. | La session a démarré dans le dossier personnel, pas dans le projet : j'ai travaillé dans `~/05_Dev/apps/app-cuisine`, seul dossier `app-cuisine` trouvé. Branche `master` (vide) renommée `main`. | |
| 23:13 | Test du CLI Gemini : échec, code 41 (« Please set an Auth method »). | Relecture adverse faite par Claude, comme prévu en repli. Je n'ai pas cherché de clé ni changé `~/.gemini` (hors du dossier). | **Aucune relecture Gemini cette nuit.** Guy doit connecter le CLI. |
| 23:16 | 9 documents techniques écrits, relus, corrigés. | Relecture faite en lot, pas un document à la fois : les défauts trouvés étaient surtout des contradictions **entre** documents. Critiques dans `docs/reviews/`. | Relecture Gemini. |
| 23:16 | Données de départ : 150 ingrédients, 10 appareils, 2 cuisines, 5 recettes. | Québec et Sénégal par hypothèse. Recettes écrites par Claude, donc jamais `validee` hors émulateur. | Validation par une vraie cuisinière. |
| 23:35 | `flutter analyze` restait bloqué sans fin. Cause : la surveillance de fichiers de macOS (`fseventsd`) est figée sur ce Mac ; même `Directory.watch` bloque. | Analyseur lancé dans un bac à sable sans accès à ce service : il marche normalement. Je n'ai pas relancé de service système. | Guy : redémarrer le Mac. |
| 23:41 | Compilation Android bloquée deux fois. | Gradle attendait aussi `fseventsd` : surveillance coupée avec `GRADLE_OPTS=-Dorg.gradle.vfs.watch=false`. NDK 28 absent et impossible à installer (espace dans « Z Slim ») : NDK 27 déjà présent, l'app n'a pas de code natif à elle. |  |
| 23:48 | Tâche 1 : app Flutter, Firebase, Crashlytics, Analytics. L'app démarre sur l'émulateur Android (vérifié par capture). | Fusionnée malgré un critère incomplet : ce qui manque dépend seulement de Guy. | **iPhone** : Xcode attend son premier lancement (mot de passe administrateur). **Crashlytics** : exige un vrai projet Firebase. |
| 23:51 | Tâche 2 : courriel, Google, Apple, rôles, garde de `/ressource` et `/admin`. 18 tests Flutter. | Rôles lus en direct dans `users/{uid}`. | Google et Apple réels : comptes et identifiants à créer par Guy. |
| 23:51 | Tâche 3 : règles Firestore et Storage, index, modèle Dart et TypeScript, chargement des données. 23 tests de règles et 2 tests de chargement dans l'émulateur. | `resource == null` ajouté : l'émulateur laissait écraser une photo. |  |
