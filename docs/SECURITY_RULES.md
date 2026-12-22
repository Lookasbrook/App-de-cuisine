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
| F9 | `users/{uid}` : lu par soi et l'admin ; créé et modifié par soi, sans jamais toucher `roles` | créer son profil ; changer ses préférences | créer avec `roles` ; ajouter `roles` ; lire un autre profil |
| F10 | `users/{uid}/cuisine` : soi seulement, documents `config` et `articles`, tailles bornées | écrire ses articles | lire ou écrire la cuisine d'un autre, même en admin ; autre nom de document |
| F11 | `signalements` : création en son nom, statut `nouveau`, recette validée, `cuisineId` et titre exacts, message de 1 à 1000 caractères, heure du serveur | signaler | au nom d'un autre ; mauvaise cuisine ; message vide ; brouillon |
| F12 | `signalements` : lus par la ressource de la cuisine et l'admin ; seul `statut` change | ressource du Sénégal lit et résout | ressource du Québec lit ; utilisateur lit ; ressource change le message |
| F13 | `candidatures/{uid}` : création par soi, statut `nouvelle` ; remplacement seulement si la précédente est traitée ; lue par soi et l'admin | candidater ; recommencer après un refus | se mettre `acceptee` ; remplacer une candidature en attente ; lire celle d'un autre |
| F14 | `quotas` et toute autre collection : refusé | | utilisateur lit ou remet à zéro son quota |
| F15 | `questionsAgent`, `testsAgent` et `recettes/{id}/notes` : lus par la ressource de la cuisine et l'admin ; écrits par les fonctions `repondreQuestion` et `noterReponse` seulement | ressource du Sénégal lit et liste les questions à noter | ressource du Québec ou utilisateur lit ; ressource note en écrivant directement le document |

## Storage

| # | Règle | Accepté | Refusé |
| --- | --- | --- | --- |
| S1 | `photos/{uid}/{fichier}` : création par soi | envoyer sa photo | dossier d'un autre ; visiteur |
| S2 | Image JPEG, PNG ou WebP, moins de 8 Mo | JPEG de 1 Mo | PDF ; 9 Mo |
| S3 | Aucune lecture, modification ni suppression depuis l'app | | relire sa photo ; l'écraser |
| S4 | Tout autre chemin | | écrire à la racine |

## Ce que les règles ne couvrent pas

- **Contenu des listes d'une recette.** Les règles ne peuvent pas parcourir une liste : elles vérifient sa taille, pas chaque élément. L'éditeur valide avant l'envoi et `proposerPlats` ignore une fiche malformée. Seule une personne ressource peut écrire ici.
- **Contenu de `articles`.** L'utilisateur ne peut nuire qu'à lui-même ; le serveur ignore tout id hors liste.
- **App Check** n'est pas activé : il demande une configuration dans la console et chez Apple. Sans lui, un script muni d'un compte peut appeler les fonctions, dans la limite des quotas par jour, et aussi envoyer des photos ou des signalements en série : les règles ne savent pas compter. À activer avant la bêta publique.
- **Nom affiché** : une personne ressource choisit le nom de son profil. Risque faible, compte accepté à la main.
- **`cuisines.ressourcesIds`** montre des uid à tout compte connecté. Un uid seul ne donne aucun accès.
