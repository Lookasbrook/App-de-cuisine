# Espace admin : plan

Statut : proposé le 23 décembre 2026, relu par Claude (Gemini CLI non connecté), à valider par Guy.

## Ce qui existait avant ce plan

(Depuis le lot 1, `/admin` est le tableau de bord et les candidatures sont à `/admin/candidatures`.)

- `/admin` : candidatures en attente (accepter, refuser) via `traiterCandidature`.
- `/admin/temps` : temps par section (lecture `usage` réservée à l'admin).
- L'admin ouvre `/ressource` pour toutes les cuisines (recettes, signalements, réponses de l'agent).
- Garde du routeur (confort) + règles Firestore (`isAdmin()`, lecture de `roles` dans `users/{uid}`).

## Ce qui manque (fait aujourd'hui à la main dans la console Firebase)

1. Une vue d'ensemble : combien de candidatures, de signalements ouverts, de brouillons, de comptes, d'appels IA aujourd'hui.
2. Couper ou rallumer l'IA (`config/app.agentActif`) et régler le plafond du jour (`config/app.plafondIaParJour`).
3. Voir et retirer les rôles ressource ; donner le rôle à un compte existant sans passer par une candidature.
4. Masquer ou afficher une cuisine (`cuisines.actif`).
5. Savoir qui a fait quoi : aucune trace des actions admin.
6. Appareils inconnus fréquents à ajouter au catalogue (cahier des charges).

## Principes

- Aucune écriture admin directe depuis l'app : `cuisines`, `config`, `roles`, `quotas` restent écrits par le serveur seulement. Chaque action passe par une Cloud Function qui relit `roles.admin` dans Firestore.
- Chaque action admin écrit une ligne dans `journalAdmin` (serveur seulement, lu par l'admin), dans la même transaction que l'action.
- L'admin ne peut pas se retirer son propre rôle admin, ni le donner à quelqu'un d'autre depuis l'app (reste manuel dans la console : un seul fondateur).
- Les chiffres sont calculés côté serveur avec des agrégations `count()` (une lecture facturée par tranche de 1 000 documents), jamais en lisant toutes les collections depuis l'app.
- Chaque écran : chargement, vide, erreur ; chaque action : un événement Analytics ; toute action qui retire ou coupe demande confirmation.
- Écrans en français et en anglais (`context.t`), comme les autres écrans admin.
- Deux interrupteurs existent : Remote Config `agent_actif` (cache les boutons IA dans l'app, change à la publication suivante du modèle) et `config/app.agentActif` (lu par `consumeQuota` à chaque appel, effet immédiat). `/admin/ia` règle le second, celui qui protège le coût ; l'écran le dit.
- Une cuisine active garde toujours au moins une personne ressource (cahier des charges) : retirer la dernière ressource d'une cuisine active est refusé ; il faut d'abord la masquer.
- La cuisine numérique des personnes reste privée : la liste des appareils inconnus ne renvoie que des noms et des comptes, jamais qui les possède.

## Écrans

| Route | Contenu |
| --- | --- |
| `/admin` | Tableau de bord : tuiles chiffrées (candidatures en attente, signalements ouverts, brouillons, recettes validées, comptes, appels IA du jour / plafond, état de l'agent), chacune mène à sa page ; 10 dernières actions du journal |
| `/admin/candidatures` | L'écran actuel de `/admin`, déplacé tel quel |
| `/admin/approbations` | La file d'approbation des contributions (notes et recettes des cuisinières), venue de la branche `nuit` ; `/admin?onglet=approuver` y mène |
| `/admin/ia` | Interrupteur de l'agent, plafond du jour, consommation du jour et de la veille (lue dans `quotas/__total_*`) |
| `/admin/cuisines` | Liste des cuisines : drapeau, actif, nombre de recettes validées et de brouillons, personnes ressources (nom) ; afficher ou masquer ; retirer une ressource ; ajouter une ressource par courriel |
| `/admin/appareils` | Lot 3 : appareils inconnus les plus fréquents, ajout au catalogue |
| `/admin/temps` | Inchangé |

Les signalements et les recettes restent dans `/ressource` (l'admin y voit déjà tout) : le tableau de bord y renvoie.

## Fonctions serveur

| Fonction | Entrée | Effet |
| --- | --- | --- |
| `lireTableauAdmin` | `{}` | Renvoie les chiffres et l'état de l'IA ; n'écrit rien |
| `reglerAgent` | `{agentActif?: bool, plafondIaParJour?: int 0..100000}` | Écrit `config/app` (merge) + journal |
| `modifierCuisine` | `{cuisineId, actif: bool}` | Écrit `cuisines/{id}.actif` + journal ; refuse de rendre active une cuisine sans ressource |
| `changerRessource` | `{cuisineId, action: "ajouter" \| "retirer", uid? , courriel?}` | Met à jour `users/{uid}.roles.ressource` et `cuisines/{id}.ressourcesIds` ensemble, dans une transaction + journal. `courriel` : recherche du compte dans Auth (`getUserByEmail`) ; compte inconnu = erreur claire, aucune création |
| `listerAppareilsInconnus` (lot 3) | `{}` | Requête `collectionGroup('cuisine')` sur les documents `config`, compte les noms normalisés de `appareilsPerso` ; renvoie les 30 plus fréquents, sans uid |
| `ajouterAppareil` (lot 3) | `{nom, type, fonctions}` | Crée `appareils/{id}` + journal |

Toutes : `CALLABLE` (App Check), `requireUid`, `readRoles(...).admin` sinon `role_requis`, entrées validées avec `asText`/`asId`.

## Données

- `journalAdmin/{auto}` : `{action, cible, details (map courte), auteurId, auteurNom, creeLe}`. Règle : lecture `isAdmin()`, écriture refusée. Index `creeLe ↓`. Pas de TTL (volume faible).
- `config/app` : inchangé (`agentActif`, `plafondIaParJour`) ; toujours illisible pour l'app, lu via `lireTableauAdmin`.
- Nouvelle règle numérotée F18 dans `docs/SECURITY_RULES.md`, testée dans `functions/test/emulator/rules.test.ts`.

## Code Flutter

```text
lib/features/admin/
  data/admin_repository.dart      appels des fonctions, flux du journal
  domain/admin_dashboard.dart     modèles (chiffres, état IA, entrée du journal)
  ui/admin_screen.dart            tableau de bord (nouveau)
  ui/applications_screen.dart     ancien admin_screen, déplacé
  ui/ai_settings_screen.dart
  ui/cuisines_admin_screen.dart
```

Routeur : `/admin` (tableau de bord) avec enfants `candidatures`, `ia`, `cuisines`, `temps`. La garde actuelle couvre déjà `/admin/*`. Le profil garde un seul lien « Espace admin ».

## Lots (un à la fois, validé par Guy avant le suivant)

| Lot | Contenu | Critère de validation |
| --- | --- | --- |
| 1 | `journalAdmin` + règle ; `lireTableauAdmin`, `reglerAgent` ; tableau de bord, `/admin/candidatures`, `/admin/ia` ; `traiterCandidature` écrit aussi au journal | Dans l'émulateur : un compte non admin reçoit `role_requis` sur chaque fonction et ne lit pas le journal ; couper l'agent depuis `/admin/ia` fait échouer le prochain appel IA avec `agent_coupe` ; le tableau de bord affiche les bons chiffres sur les données de démo |
| 2 | `modifierCuisine`, `changerRessource` ; `/admin/cuisines` | Retirer une ressource lui ferme `/ressource` pour cette cuisine tout de suite (règles) ; une cuisine sans ressource ne peut pas être activée ; chaque action apparaît au journal |
| 3 | Appareils inconnus fréquents, ajout au catalogue (fait le 25 déc.) | Un appareil ajouté par 3 comptes de démo apparaît avec le compte 3, sans uid ; une fois ajouté, il est proposé dans le chat d'installation (vérifié dans `appareils_admin.test.ts`) |

## Tests

- Unitaires serveur (vitest) : validation des entrées, calcul des chiffres.
- Émulateur : rôles (non admin refusé partout), transactions rôle + cuisine, journal écrit, règle F20.
- Flutter : garde (déjà), écrans avec dépôt factice (chargement, vide, erreur, données), confirmation avant de couper l'agent.

## Hors périmètre

Funnel Analytics dans l'app (lire GA demande BigQuery : rester sur la console Analytics), gestion des comptes utilisateurs (suppression, blocage), modération du contenu libre, notifications à l'admin, multi-admin.
