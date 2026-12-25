# Règles de sécurité

Principe : tout est refusé sauf ce qui est écrit ici. Les tests sont dans `functions/test/rules.test.ts` et tournent dans l'émulateur.

## Firestore

| # | Règle | Cas de test : accepté | Cas de test : refusé |
| --- | --- | --- | --- |
| F1 | Sans compte, aucune lecture ni écriture | | visiteur lit une recette validée |
| F2 | `recettes` : tout compte lit une recette `validee` | utilisateur lit `validee` ; requête filtrée sur `statut == validee` | requête sans filtre de statut |
| F3 | `recettes` : un `brouillon` est lu par la ressource de cette cuisine et l'admin | ressource Sénégal lit son brouillon | utilisateur lit un brouillon ; ressource Québec lit un brouillon du Sénégal |
| F4 | `recettes` : création par la ressource de la cuisine ou l'admin, `version == 1` | ressource crée dans sa cuisine | utilisateur crée ; ressource crée ailleurs |
| F5 | `recettes` : modification, même cuisine, `version` = ancienne + 1 | mise à jour correcte | changer `cuisineId` ; version périmée ; utilisateur modifie |
| F6 | `recettes` : forme contrôlée ; `validee` exige au moins 1 ingrédient, 1 étape `validee_par` = soi et `validee_par_nom` = le nom de son profil, non vide ; `brouillon` exige `validee_par == null` | valider en son nom | valider au nom d'une autre ; signer d'un autre nom ; valider une fiche vide ; champ inconnu |
| F7 | Rien ne se supprime depuis l'app | | ressource supprime sa recette |
| F8 | `cuisines`, `ingredients`, `appareils` : lecture avec compte, écriture serveur seulement | utilisateur lit | utilisateur, ressource et admin écrivent |
| F9 | `users/{uid}` : lu par soi et l'admin ; créé et modifié par soi, sans jamais toucher `roles` ni `abonnement` | créer son profil ; changer ses préférences | créer avec `roles` ou `abonnement` ; ajouter, changer ou effacer l'un des deux ; lire un autre profil |
| F10 | `users/{uid}/cuisine` : soi seulement, documents `config` et `articles`, tailles bornées | écrire ses articles | lire ou écrire la cuisine d'un autre, même en admin ; autre nom de document |
| F11 | `signalements` : création en son nom, statut `nouveau`, recette validée, `cuisineId` et titre exacts, message de 1 à 1000 caractères, heure du serveur | signaler | au nom d'un autre ; mauvaise cuisine ; message vide ; brouillon |
| F12 | `signalements` : lus par la ressource de la cuisine et l'admin ; seul `statut` change | ressource du Sénégal lit et résout | ressource du Québec lit ; utilisateur lit ; ressource change le message |
| F13 | `candidatures/{uid}` : création par soi, statut `nouvelle` ; remplacement seulement si la précédente est traitée ; lue par soi et l'admin | candidater ; recommencer après un refus | se mettre `acceptee` ; remplacer une candidature en attente ; lire celle d'un autre |
| F14 | `quotas` et toute autre collection : refusé | | utilisateur lit ou remet à zéro son quota |
| F15 | `questionsAgent`, `testsAgent` et `recettes/{id}/notes` : lus par la ressource de la cuisine et l'admin ; écrits par les fonctions `repondreQuestion` et `noterReponse` seulement | ressource du Sénégal lit et liste les questions à noter | ressource du Québec ou utilisateur lit ; ressource note en écrivant directement le document |
| F16 | `users/{uid}/cuisine/courses` et `favoris` : soi seulement, tailles bornées | écrire sa liste | lire celle d'un autre, même en admin ; plus de 150 articles |
| F17 | `users/{uid}/usage/{jour}` : secondes et visites par section connue, valeurs bornées, jour d'il y a 8 jours au plus et jamais futur, effacé après 90 jours ; refusé si la personne a dit non ; lu par soi et l'admin | ajouter son temps du jour ; effacer | écrire pour un autre ; valeur non entière ; jour futur ; section inconnue ; écrire après un refus |
| F18 | `contributions` : lues par l'admin et leur auteur ; écrites par les fonctions `enregistrerNoteRecette`, `soumettreRecette` et `traiterContribution` seulement | admin liste la file ; cuisinière liste ses envois | autre cuisinière ou utilisateur lit ; cuisinière ou admin écrit directement |
| F19 | `recettes/{id}/avis/{uid}` : lus par tout compte ; écrit et effacé par soi seulement, note entière de 1 à 5, heure du serveur, recette validée | noter ; changer sa note ; l'effacer | noter pour un autre ; 0, 6 ou 4,5 ; champ en trop ; noter un brouillon ; sans compte |
| F20 | `journalAdmin` : lu par l'admin ; écrit par les fonctions admin seulement, dans la transaction de l'action. `config` reste illisible et inécrivable depuis l'app, même pour l'admin | l'admin lit le journal ; une cuisinière retirée par `changerRessource` ne lit plus les brouillons de la cuisine (test `admin.test.ts`) | utilisateur ou ressource lit ; admin écrit ou efface une ligne ; admin écrit `config/app` directement |

## Storage

| # | Règle | Accepté | Refusé |
| --- | --- | --- | --- |
| S1 | Tout est fermé : les photos partent avec l'appel et ne sont jamais stockées | | envoyer ou lire un fichier, même dans son dossier |

## Ce que les règles ne couvrent pas

- **Contenu des listes d'une recette.** Les règles ne peuvent pas parcourir une liste : elles vérifient sa taille, pas chaque élément. L'éditeur valide avant l'envoi et `proposerPlats` ignore une fiche malformée. Seule une personne ressource peut écrire ici.
- **Contenu de `articles`.** L'utilisateur ne peut nuire qu'à lui-même ; le serveur ignore tout id hors liste.
- **App Check** est exigé par les 9 fonctions appelables (`CALLABLE` dans `functions/src/common.ts`), sauf dans l'émulateur. Un script muni d'un compte est refusé avant que notre code tourne. Firestore ne l'exige pas encore : ses règles le protègent. Installation et passage en production : `docs/APP_CHECK.md`.
- **Nom affiché** : une personne ressource choisit le nom de son profil. Risque faible, compte accepté à la main.
- **`cuisines.ressourcesIds`** montre des uid à tout compte connecté. Un uid seul ne donne aucun accès.
- **`recettes/{id}/avis`** montre de même l'uid de chaque personne à côté de sa note, à tout compte connecté : la moyenne se calcule dans l'app.
