# Modèle de données Firestore

Conventions : `?` = champ facultatif. Dates en `Timestamp`, sauf `peremption` (jour civil, `AAAA-MM-JJ`, sans fuseau). Les noms de champs suivent CLAUDE.md, donc `validee_par` et non `valideePar`. Les champs marqués ➕ ne sont pas dans CLAUDE.md ; la raison est donnée.

## `cuisines/{cuisineId}`

| Champ | Type | Note |
| --- | --- | --- |
| nom, pays, drapeau | string | drapeau = emoji |
| actif | bool | affichée dans l'app |
| ressourcesIds | string[] | uid ; tenu à jour par `traiterCandidature` |
| photo ➕ | string \| null | image de la cuisine |
| specialites ➕ | table[] | plats connus du pays : `id`, `nom`, `nom_en`, `ligne`, `ligne_en`, `photo`, `chaud`, `recetteId` (null : pas encore de recette, l'app dit « bientôt ») |

```json
{"nom": "Sénégal", "pays": "Sénégal", "drapeau": "🇸🇳", "actif": true, "ressourcesIds": ["uid1"]}
```

## `ingredients/{ingredientId}`

La liste fermée. L'identifiant est stable (`poulet_cuisses`) et sert partout.

| Champ | Type | Note |
| --- | --- | --- |
| nom | string | |
| synonymes | string[] | recherche et consigne de vision |
| rayon | `supermarche` \| `epicerie_specialisee` | |
| zoneParDefaut ➕ | `frigo` \| `congelateur` \| `garde_manger` \| `epices` | pour placer un ingrédient dans « la bonne zone » |
| ouTrouver, ouTrouver_en ➕ | string | facultatifs ; où l'acheter (type de magasin, rayon). Présents sur toutes les épices |
| substituts | {ingredientId, niveau}[] | niveau : `equivalent`, `proche`, `depannage` |
| allergenes ➕ | string[] | allergènes prioritaires ; liste vide si aucun. Absent ou inconnu : l'ingrédient est écarté pour qui a une restriction |
| animal ➕ | `viande` \| `porc` \| `poisson` \| `fruits_de_mer` \| null | pour les régimes ; la clé doit exister |

```json
{"nom": "Riz brisé", "synonymes": ["brisures de riz"], "rayon": "epicerie_specialisee", "zoneParDefaut": "garde_manger",
 "substituts": [{"ingredientId": "riz_long", "niveau": "proche"}]}
```

## `recettes/{recetteId}`

| Champ | Type | Note |
| --- | --- | --- |
| titre | string (1 à 120) | |
| cuisineId | string | ne change jamais après la création |
| portionsDeBase | int (1 à 50) | |
| temps | int (1 à 1440) | minutes |
| niveau | `facile` \| `moyen` \| `difficile` | |
| fonctionsRequises ➕ | string[] | ex. `cuire_four` ; pour tenir compte de l'équipement |
| ingredients | {ingredientId, quantite, unite, optionnel}[] | 60 au plus ; `optionnel` ➕ : son absence ne compte pas dans le score |
| description, description_en ➕ | string (1 à 400) | facultatifs ; ce qu'est le plat, son goût, son origine |
| titre_en, astuce, astuce_en ➕ | string (1 à 120, 400, 400) | facultatifs ; `astuce` = conseil de la cuisinière (à l'avance, conservation) |
| etapes | {texte, texte_en ➕, minuteur}[] | 40 au plus ; `texte_en` facultatif, effacé si le français change ; `minuteur` en secondes ou `null` |
| statut | `brouillon` \| `validee` | |
| validee_par | string \| null | uid de la dernière validation |
| validee_par_nom ➕ | string \| null | la fiche affiche le nom, et un utilisateur ne peut pas lire `users` |
| validee_le ➕ | Timestamp | posé par `traiterContribution` seulement |
| version | int | +1 à chaque écriture ; empêche deux personnes de s'écraser |
| modifieeLe ➕ | Timestamp | tri dans l'éditeur |

Unités : `g`, `ml`, `unite`, `c_a_soupe`, `c_a_the`, `pincee`.

Modifier une recette validée la fait repasser en `brouillon`, sauf si on la valide dans le même geste : ce que voit l'utilisateur a toujours été validé tel quel.

```json
{"titre": "Yassa au poulet", "cuisineId": "senegal", "portionsDeBase": 4, "temps": 100, "niveau": "moyen",
 "fonctionsRequises": ["cuire_plaque", "mijoter"],
 "ingredients": [{"ingredientId": "oignon", "quantite": 5, "unite": "unite", "optionnel": false}],
 "etapes": [{"texte": "Émince les oignons.", "minuteur": null}, {"texte": "Laisse mijoter.", "minuteur": 1500}],
 "statut": "validee", "validee_par": "uid1", "validee_par_nom": "Awa D.", "version": 3, "modifieeLe": "2026-12-21T02:00:00Z"}
```

## `appareils/{appareilId}`

`nom` (string), `type` (`cuisson` \| `preparation`), `fonctions` (string[] parmi `cuire_four`, `cuire_plaque`, `mijoter`, `rechauffer`, `frire_air`, `cuire_pression`, `cuire_riz`, `mixer`, `hacher`, `griller`). `nom_en` facultatif. L'admin en ajoute depuis `/admin/appareils` (`ajouterAppareil`), jamais l'app.

```json
{"nom": "Mijoteuse", "type": "cuisson", "fonctions": ["mijoter"]}
```

## `signalements/{auto}`

| Champ | Type | Note |
| --- | --- | --- |
| recetteId | string | |
| recetteTitre ➕ | string | affichage sans lecture de plus |
| cuisineId ➕ | string | route le signalement ; les règles vérifient qu'il est celui de la recette |
| etape | int \| null | index à partir de 0 |
| message | string (1 à 1000) | |
| auteurId | string | |
| statut | `nouveau` \| `resolu` | |
| creeLe ➕ | Timestamp | heure du serveur |

```json
{"recetteId": "yassa-poulet", "recetteTitre": "Yassa au poulet", "cuisineId": "senegal", "etape": 2,
 "message": "Le temps est trop court.", "auteurId": "uid9", "statut": "nouveau", "creeLe": "2026-12-21T02:00:00Z"}
```

## `candidatures/{uid}`

L'identifiant est l'uid du candidat : une seule candidature en attente par compte, ce qui limite l'abus. Une fois traitée, elle peut être remplacée par une nouvelle.

`nom`, `pays`, `cuisine` (1 à 80), `exempleDePlat` (1 à 1000), `statut` (`nouvelle` \| `acceptee` \| `refusee`), `auteurId` ➕, `creeLe` ➕, et `cuisineId` ➕ (posé par le serveur à l'acceptation).

```json
{"nom": "Awa D.", "pays": "Sénégal", "cuisine": "Sénégalaise", "exempleDePlat": "Thiéboudienne", "statut": "nouvelle",
 "auteurId": "uid1", "creeLe": "2026-12-21T02:00:00Z"}
```

## `users/{uid}`

| Champ | Type | Écrit par |
| --- | --- | --- |
| nom ➕ | string (0 à 80) | l'utilisateur ; sert de signature sur les fiches validées, obligatoire pour valider |
| preferences | voir ci-dessous ➕ | l'utilisateur |
| roles | {admin?: bool, ressource?: string[]} | le serveur seulement |
| abonnement ➕ | {actif, statut, produit, expireLe, evenementLe, majLe} | le serveur seulement (`webhookRevenueCat`) ; absent = gratuit |

`abonnement` : `actif` (bool), `statut` (`actif` \| `essai` \| `expire`), `produit` (string \| null), `expireLe` (Timestamp \| null : ne finit jamais), `evenementLe` (date de l'événement RevenueCat, pour écarter ceux qui arrivent en retard), `majLe` (heure du serveur). Ribo+ = `actif` et `expireLe` à venir, ou un rôle admin ou ressource.

```json
{"nom": "Awa D.", "preferences": {"cuisines": ["senegal"]}, "roles": {"ressource": ["senegal"]}}
```

`preferences` ➕ (conversation de bienvenue, écran Profil) : 12 clés au plus, types vérifiés par les règles.

| Clé | Type | Note |
| --- | --- | --- |
| allergies | string[] (15 au plus) | `arachides`, `fruits_a_coque`, `sesame`, `lait`, `oeufs`, `poisson`, `crustaces_mollusques`, `soja`, `ble`, `moutarde`, `sulfites` (allergènes prioritaires de Santé Canada) |
| regime | `tout` \| `sans_porc` \| `pescetarien` \| `vegetarien` | |
| exclus | string[] (60 au plus) | ids d'ingrédients que la personne ne mange pas ; filtrés comme une allergie |
| objectif | `equilibre` \| `prise_de_masse` | `prise_de_masse` : les plats riches en protéines passent devant |
| cuisines | string[] (30 au plus) | cuisines favorites, mises en avant |
| foyer | int (1 à 12) | portions proposées par défaut sur la fiche |
| niveau | `debutant` \| `aise` \| `passionne` \| null | |
| rappel | int (0 à 1439) \| null | minutes depuis minuit ; rappel « Qu'est-ce qu'on mange aujourd'hui ? » |
| alertesPeremption | bool | alerte la veille à 9 h |
| complet | bool | `false` : l'app ouvre la conversation de bienvenue |

Le serveur (`proposerPlats`) lit ces préférences. Un champ présent mais illisible compte comme le plus strict (toutes les allergies, végétarien) : jamais comme « aucune restriction ».

## `users/{uid}/cuisine/courses` et `users/{uid}/cuisine/favoris` ➕

`courses` : un champ `articles`, table `ingredientId → {fait, recetteId}`, 150 au plus. `favoris` : `recettes` (ids) et `envies` (ids de plats attendus), 300 au plus chacun. Lus et écrits par la personne seulement ; supprimés avec le compte.

## `users/{uid}/cuisine/config` et `users/{uid}/cuisine/articles`

Deux documents fixes. La cuisine entière se lit en deux lectures, au lieu d'une par article.

`config` :

| Champ | Type | Note |
| --- | --- | --- |
| typeCuisine ➕ | `studio` \| `en_l` \| `ilot` \| `partagee` | |
| zones | {id, nom, type, position, couleur}[] | 4 types fixes au MVP ; `couleur` = `null` |
| equipement | string[] | ids du catalogue ou ids `perso_…` |
| appareilsPerso ➕ | {id, nom, type, fonctions}[] | appareils inconnus du catalogue, pour cet utilisateur seulement |

`articles` : un champ `articles`, table `ingredientId → {zone, quantite, peremption}`. `quantite` est un texte libre facultatif (« un demi-sac »).

```json
{"articles": {"oignon": {"zone": "garde_manger", "quantite": null, "peremption": null},
              "poulet_cuisses": {"zone": "frigo", "quantite": "1 kg", "peremption": "2026-12-23"}}}
```

Limite acceptée : un ingrédient n'est que dans une zone à la fois. La liste fermée borne le document à 150 articles, loin de la limite de 1 Mo.

## `quotas/{uid}_{fonction}_{AAAA-MM-JJ}` ➕

`n` (int), `expireLe` (Timestamp, pour une règle TTL). Compte les appels IA par jour. Serveur seulement. `quotas/__total_{AAAA-MM-JJ}` compte ceux de tous les comptes (`n`) et ceux des comptes de moins de 24 h (`nouveaux`). La voix (`parlerTexte`) est comptée à part, de la même façon, dans `quotas/__total_voix_{AAAA-MM-JJ}`.

## `config/app` ➕

`agentActif` (bool, absent = actif), `plafondIaParJour` (nombre, 1500 si absent) et `plafondVoixParJour` (nombre, 2000 si absent). Modifié à la main dans la console, lu par le serveur seulement.

## `journalAdmin/{auto}` ➕

Actions de l'admin : `action`, `cible`, `details` (petite map), `personneId` (la personne concernée, s'il y en a une), `auteurId`, `auteurNom`, `creeLe`. `supprimerCompte` garde les lignes de la personne mais efface son uid et son nom (`personneId`, `cible`, `details.nom`, ou `auteurId` et `auteurNom` pour l'admin). Écrit par les fonctions admin seulement, dans la transaction de l'action ; lu par l'admin (F18). Sans TTL : peu de lignes.

## `questionsAgent/{auto}` ➕

Questions posées à l'agent, en attente de la cuisinière. Écrites par `repondreQuestion` seulement ; lues par la ressource de la cuisine et l'admin (F15). TTL : `expireLe`, 60 jours.

`recetteId`, `recetteTitre`, `cuisineId`, `etapeCourante` (int | null), `question`, `reponse`, `etapeCitee` (int | null), `horsFiche`, `notesUtilisees` (string[]), `langue`, `versionConsignes`, `statut` (`a_noter`, `juste`, `a_corriger`), `correction`, `noteePar` (uid, mis à null si le compte est supprimé), `noteeLe`, `creeLe`, `expireLe`. **Aucun uid de l'auteur de la question.**

```json
{"recetteId": "yassa-poulet", "cuisineId": "senegal", "question": "Combien de citrons ?", "reponse": "D'après l'étape 1 : …",
 "etapeCitee": 0, "horsFiche": false, "statut": "a_noter"}
```

## `recettes/{id}/notes/{auto}` ➕

Précisions de la cuisinière, lues par l'agent avant de répondre. Écrites par `noterReponse`, `enregistrerNoteRecette` et `traiterContribution` seulement.

`texte`, `etape` (int | null), `question` (celle qui l'a fait naître), `cuisineId`, `auteurId` (null après suppression du compte), `auteurNom`, `questionId`, `creeLe`, `statut` (`en_attente`, `approuvee`, `refusee` ; absent = approuvée), `approuveePar` (null après suppression du compte), `approuveeLe`.

## `recettes/{id}/avis/{uid}` ➕

La note d'une personne, une seule par recette : la suivante remplace la précédente. `note` (int, 1 à 5), `majLe` (heure du serveur). La moyenne et le nombre sont calculés à la lecture (agrégation), rien n'est recopié sur la recette. Effacée avec le compte.

## `contributions/{id}` ➕

Ce que les cuisinières envoient, en attente de l'admin (F18). Id : celui de la note, ou `recette_{recetteId}`.

`type` (`note`, `recette`), `recetteId`, `recetteTitre`, `cuisineId`, `auteurId` (null après suppression du compte), `auteurNom`, `statut` (`en_attente`, `approuvee`, `refusee`), `creeLe`, `traiteePar`, `traiteeLe`, `commentaire` (le mot de l'admin, seulement sur un refus) ; pour une note : `noteId`, `rubrique`, `question`, `texte`, `etape`, `versionRecette`.

## `testsAgent/{auto}` ➕

Liste de tests de l'agent, construite par les notations. `recetteId`, `cuisineId`, `question`, `etape`, `langue`, `attendu`, `reponseRefusee` (null si juste), `origine` (`juste`, `a_corriger`), `questionId`, `creeLe`.

## Index composites

| Collection | Champs | Usage |
| --- | --- | --- |
| signalements | cuisineId ↑, creeLe ↓ | file de la personne ressource |
| recettes | cuisineId ↑, modifieeLe ↓ | liste de l'éditeur |
| candidatures | statut ↑, creeLe ↑ | tableau de bord admin |
| contributions | statut ↑, creeLe ↓ | file d'approbation de l'admin |
| contributions | auteurId ↑, creeLe ↓ | envois d'une cuisinière |

`recettes` par `cuisineId` et `statut` (égalités seules) n'a pas besoin d'index composite.

Index ajoutés pour l'agent : `questionsAgent` (cuisineId, statut, creeLe desc) ; `notes.auteurId` en portée collection et groupe de collections (suppression de compte).
