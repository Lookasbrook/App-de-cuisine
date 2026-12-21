# CLAUDE.md : App de cuisine IA (nom de travail : `app-cuisine`)

Ce fichier est la seule source d'instructions pour démarrer le projet. Lis-le en entier avant d'agir. Cahier des charges complet : https://claude.ai/artifact/AfBusWUxyUC2AQXHj4QwNk

## 1. Mission

Application mobile (iPhone, Android) et web (interface ressource) : l'utilisateur photographie ce qu'il a, choisit une cuisine du monde, et reçoit une recette validée par une vraie cuisinière, faisable avec ce qu'il a. Lancement : Canada (Québec, Montréal), en français.

Langue de travail avec le propriétaire (Guy) : français. Code, noms de fichiers et commits : anglais pour le code, français pour les textes affichés à l'utilisateur.

## 2. Étape 0 : créer le dossier (à faire en premier)

1. Va dans le dossier `05 dev/app` de l'ordinateur de Guy. S'il n'existe pas, ne le crée pas : demande à Guy où il se trouve.
2. Crée dans ce dossier un seul nouveau dossier : `app-cuisine`. S'il existe déjà, ne l'écrase pas : demande à Guy.
3. Dans `app-cuisine`, place ce fichier sous le nom `CLAUDE.md`, crée `docs/` et `git init`.
4. Ne touche à aucun autre dossier de `05 dev/app`.
5. Annonce à Guy le chemin exact créé, puis passe à l'étape 1.

## 3. Règles non négociables

- Aucune clé d'API dans l'app. Tout appel au modèle passe par une Cloud Function.
- Aucune recette en statut `brouillon` ne sort de Firestore vers un utilisateur.
- Le modèle de vision ne renvoie que des ingrédients de la liste fermée (environ 150) ; tout le reste est ignoré.
- L'IA n'invente jamais de recette. Sans recette validée, elle le dit et propose la plus proche.
- Chaque écran a un état de chargement, un état vide et un état d'erreur.
- Chaque étape du parcours envoie un événement Analytics.
- Rien n'est placé dans la cuisine numérique sans confirmation de l'utilisateur.
- Aucun secret ni fichier de configuration privé dans git (`.gitignore` dès le premier commit).
- Une tâche à la fois : termine, vérifie le critère, résume en 3 lignes, puis attends la validation de Guy avant la suivante.

## 4. Stack

- **App** : Flutter, une base de code pour iPhone, Android et web. Navigation `go_router`, état Riverpod.
- **Backend** : Firebase (Auth, Firestore, Cloud Storage, Cloud Functions en TypeScript).
- **IA** : Gemini, appelé depuis les Cloud Functions.
- **Qualité** : Crashlytics, Analytics, Remote Config.
- Deux environnements Firebase : `dev` et `prod`.

## 5. Structure du projet

```text
lib/
  main.dart
  app/            router.dart, theme.dart
  core/           firebase/, analytics/, widgets/
  features/
    auth/ kitchen_setup/ kitchen/ capture/ ingredients/
    cuisine_choice/ suggestions/ recipe/ cook_mode/
    report/ contribute/
    ressource/    recipe_editor/, review_queue/
functions/src/    analyserPhoto.ts, proposerPlats.ts, structurerRecette.ts,
                  assistantCuisine.ts, prompts/
test/features/
firestore.rules
storage.rules
docs/
```

Dans chaque dossier de `features/` : `data/` (lecture et écriture Firestore), `domain/` (modèles), `ui/` (écrans).

## 6. Modèle de données Firestore

| Collection | Champs |
| --- | --- |
| `cuisines` | nom, pays, drapeau, actif, ressourcesIds |
| `ingredients` | nom, synonymes, rayon (supermarche, epicerie_specialisee), substituts (niveau : equivalent, proche, depannage) |
| `recettes` | titre, cuisineId, portionsDeBase, temps, niveau, ingredients (id, quantite, unite), etapes (texte, minuteur), statut (brouillon, validee), validee_par, version |
| `appareils` | nom, type, fonctions de cuisson (catalogue) |
| `signalements` | recetteId, etape, message, auteurId, statut |
| `candidatures` | nom, pays, cuisine, exempleDePlat, statut |
| `users` | preferences de cuisine, roles |
| `users/{id}/cuisine` | zones (nom, type, position, couleur), equipement, articles (ingredientId, zone, quantite, peremption) |

Règles Firestore : lecture des seules recettes `validee` pour les utilisateurs ; écriture des recettes réservée aux comptes ayant le rôle ressource pour la cuisine concernée.

## 7. Fonctions serveur du MVP

- `analyserPhoto` : photo vers modèle de vision, liste fermée, JSON imposé.
- `proposerPlats` : score sans IA entre le contenu de la cuisine et les recettes validées de la cuisine choisie ; les ingrédients proches de leur péremption passent en premier.
- `structurerRecette` : explication de la personne ressource vers fiche structurée à corriger.
- `assistantCuisine` : chat d'installation de la cuisine numérique, par choix tactiles (type de cuisine, équipement, ajout d'un appareil, zones, contenu). Un appareil inconnu est créé pour cet utilisateur seulement.

## 8. Sprint 1 : tâches dans l'ordre

| # | Tâche | Critère de validation |
| --- | --- | --- |
| 1 | Créer le projet Flutter, brancher Firebase (dev et prod), Crashlytics et Analytics | L'app démarre sur iPhone et Android ; un plantage de test apparaît dans Crashlytics |
| 2 | Comptes : courriel, Apple, Google ; rôles utilisateur, ressource, admin | Un compte sans rôle ressource ne peut pas ouvrir `/ressource` |
| 3 | Modèle de données, règles Firestore, données de départ : 2 cuisines, 150 ingrédients, 5 recettes | Test dans l'émulateur : un utilisateur ne lit pas un brouillon et n'écrit rien |
| 4 | Interface web de la personne ressource : créer, modifier, valider une recette, sans IA | Une recette validée sur le web apparaît dans l'app en moins d'une minute |
| 5 | Parcours sans IA et « Ma cuisine » simple (zones fixes en listes, équipement) : liste à cocher, choix de la cuisine, 3 plats, fiche recette, mode cuisine | Avec les 5 recettes de départ, le plat le plus faisable sort en premier |
| 6 | `analyserPhoto` et `assistantCuisine` | Au moins 80 % de bonnes réponses sur 30 photos de test ; le chat place les ingrédients dans la bonne zone après confirmation |
| 7 | « Signaler une erreur » et « Ajoute les recettes de ton pays » | Un signalement arrive chez la bonne personne ressource ; une candidature arrive dans le tableau de bord admin |

Les tâches 1 à 5 se font sans IA ; si la vision déçoit, l'app marche avec la liste à cocher.

## 9. Ce que Claude ne fait pas sans Guy

- Créer les projets Firebase ou les comptes Apple et Google : donne à Guy les étapes exactes et attends qu'il confirme.
- Publier sur l'App Store ou Google Play.
- Choisir le nom définitif de l'app : utiliser `app-cuisine` comme nom de travail.
- Supprimer un fichier : le déplacer dans `_to_delete/` et le signaler.

## 10. Décisions ouvertes (ne bloquent pas la tâche 1)

- Les 2 cuisines du lancement : à fixer avant la tâche 4 (Québec plus Burkina Faso, Sénégal ou Côte d'Ivoire, selon la personne ressource prête).
- La première personne ressource : à nommer avant la tâche 4.
- Où appeler Gemini : Cloud Functions (par défaut) ou Firebase AI Logic ; à confirmer avant la tâche 6.
- Nom de l'app : à vérifier sur les stores et en nom de domaine.
- Budget du test de pub : après la bêta.

## 11. Après le MVP (ne pas construire maintenant)

Vue graphique de la cuisine numérique, lecture à voix haute, questions à l'agent pendant la cuisson, carnet de famille, notation des réponses de l'agent, abonnement, menus de la semaine, listes de courses, autres cuisines.

## 12. Première action

Exécute l'étape 0, puis la tâche 1, puis arrête-toi et résume à Guy ce qui a été fait et ce que tu attends de lui (par exemple le projet Firebase).
