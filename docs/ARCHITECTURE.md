# Architecture

## Composants

| Composant | Rôle | Ne fait pas |
| --- | --- | --- |
| App Flutter (`lib/`) | Parcours utilisateur (iPhone, Android) ; `/ressource` et `/admin` (web, mais accessibles partout si le rôle existe) | N'appelle jamais Gemini. Ne calcule pas le score des plats. |
| Firebase Auth | Courriel, Google, Apple | Ne porte pas les rôles : ils sont dans `users/{uid}.roles`. |
| Firestore | Données, lues en temps réel par l'app | |
| Cloud Storage | `photos/{uid}/{fichier}`, le temps de l'analyse | Aucune lecture depuis l'app |
| Cloud Functions (TypeScript, 2e génération, `northamerica-northeast1`) | Score, IA, acceptation des candidatures, purge des photos | N'écrivent jamais dans la cuisine de l'utilisateur |
| Gemini | Vision, reconnaissance d'un appareil, mise en fiche | N'est appelé que par `functions/src/ia/gemini.ts` |
| Crashlytics, Analytics, Remote Config | Plantages, événements, interrupteur `photo_active` | |

## Flux principal

```text
Photo ──upload──> Storage ──analyserPhoto──> Gemini ──> filtre liste fermée ──> photo supprimée
  │                                                              │
  └── ou liste à cocher ───────────────┐                         │
                                       v                         v
                          Écran Ingrédients : l'utilisateur corrige et confirme
                                       │  (seule écriture : l'app, après confirmation)
                                       v
                        users/{uid}/cuisine/articles
                                       │
Choix de la cuisine ──proposerPlats──> lit la cuisine + les recettes `validee` ──> 3 plats au plus
                                       │
                                       v
                Recette (lecture directe Firestore) ──> Mode cuisine ──> retrait des articles utilisés
```

1. **Photo.** L'app compresse l'image (1600 px, JPEG), l'envoie dans `photos/{uid}/`, puis appelle `analyserPhoto`. La fonction supprime la photo dans tous les cas, succès ou erreur. `purgerPhotos` supprime chaque heure celles qui restent depuis plus de 23 h (app fermée avant l'appel).
2. **Ingrédients.** Le résultat arrive précoché dans la même liste que la saisie manuelle. Rien n'est enregistré avant « Ajouter à ma cuisine ».
3. **Cuisine.** Seules les cuisines `actif == true` avec au moins une personne ressource sont affichées, plus « Surprends-moi ».
4. **3 plats.** Score sans IA, côté serveur (formule dans FUNCTIONS_API.md).
5. **Recette.** Lecture directe avec écoute en temps réel : une recette validée sur le web apparaît sans rechargement ; une recette repassée en brouillon disparaît (Firestore coupe l'écoute avec `permission-denied`, que l'app affiche comme « plus disponible »).
6. **Mode cuisine.** Une étape à la fois. La cuisson (étape, portions, ingrédients sortis, minuteurs) vit dans `cookingProvider` et sur le téléphone, liée au compte. Un minuteur garde son heure de fin et sonne app fermée : service au premier plan sur Android (`CookingTimers.kt`), AlarmKit ou notification sur iPhone (`AppDelegate.swift`).

## Rôles

| Rôle | Stockage | Droits |
| --- | --- | --- |
| Utilisateur | aucun champ | Sa cuisine, les recettes validées, signaler, candidater |
| Ressource | `roles.ressource: ["senegal"]` | Recettes et signalements de ces cuisines |
| Admin | `roles.admin: true` | Tout lire, gérer les candidatures ; écrire dans toutes les recettes |

Les rôles sont dans Firestore, et non dans les jetons Auth : un retrait prend effet tout de suite, alors qu'un jeton reste valable jusqu'à une heure. Coût : une lecture facturée de plus par requête protégée. L'app ne peut pas écrire `roles` ; seule `traiterCandidature` le fait. Le premier admin est créé à la main dans la console Firebase.

Le contrôle dans le routeur (`/ressource`, `/admin`) sert au confort. La sécurité vient des règles Firestore et des vérifications dans chaque fonction.

## Couches de l'app

`ui/` (écrans) → fournisseurs Riverpod → `domain/` (modèles, interfaces) ← `data/` (implémentations Firebase). Les tests d'écran remplacent les implémentations par des faux ; aucun test Flutter unitaire ne dépend de Firebase.

## Environnements

| | émulateur | dev | prod |
| --- | --- | --- | --- |
| Projet | `demo-app-cuisine` (aucun accès réseau réel) | à créer par Guy | à créer par Guy |
| Configuration de l'app | valeurs par défaut du code | `config/dev.json` | `config/prod.json` |
| IA | faux fournisseur | Gemini | Gemini |
| Recettes de départ | validées, « Fiche de démonstration » | brouillons | brouillons |
| Lancement | `flutter run` | `flutter run --dart-define-from-file=config/dev.json` | `flutter build … --dart-define-from-file=config/prod.json` |

- Les options Firebase passent par `--dart-define-from-file`, donc aucun `firebase_options.dart` n'est nécessaire. `config/example.json` liste les clés ; les vrais fichiers sont ignorés par git.
- Sans configuration, l'app vise l'émulateur, jamais un vrai projet. Une version *release* sans configuration refuse de démarrer.
- Le même identifiant d'app sert à dev et prod : on ne peut pas installer les deux côte à côte. C'est le prix pour éviter les « flavors » iOS et Android au MVP.
- `tool/use_env.sh dev|prod` copie les fichiers natifs dont Crashlytics a besoin.

## Pannes prévues

| Panne | Comportement |
| --- | --- |
| Gemini en panne, quota atteint, réponse illisible | Message clair et bouton vers la liste à cocher |
| Vision décevante | `photo_active = false` dans Remote Config masque la photo sans mise à jour |
| Pas de réseau | Firestore sert son cache ; `proposerPlats` échoue avec « Réessayer » |
| Aucune recette validée dans la cuisine | L'app le dit et montre la plus proche d'une autre cuisine |
