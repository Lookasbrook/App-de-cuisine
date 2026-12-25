# API des Cloud Functions

Fonctions « callable » (2e génération), région `northamerica-northeast1`. Toutes exigent un compte connecté. Une erreur suit la forme `{code, message, details: {raison}}` ; `message` est en français et affichable tel quel.

## Erreurs communes

| Code | Raison | Cas |
| --- | --- | --- |
| `unauthenticated` | `non_connecte` | pas de compte |
| `permission-denied` | `role_requis` | rôle insuffisant, ou photo d'un autre |
| `invalid-argument` | `entree_invalide` | champ manquant, mauvais type, trop long |
| `not-found` | `introuvable` | photo, cuisine ou candidature absente |
| `resource-exhausted` | `quota_atteint` | limite du jour (heure de Montréal) |
| `unavailable` | `ia_indisponible` | Gemini en panne, délai dépassé ou réponse invalide |

| `unavailable` | `agent_coupe` | IA coupée à distance, ou plafond du jour atteint |

**Une seule porte vers l'IA** (`functions/src/quota.ts`), pour les cinq fonctions qui l'appellent :

1. `config/app.agentActif: false` coupe toute l'IA, sans nouvelle version. L'app reste utilisable (liste à cocher, plats, fiches).
2. `config/app.plafondIaParJour` (1500 par défaut) borne les appels de tous les comptes réunis, pour protéger le budget si quelqu'un crée des comptes en série. Les comptes de moins de 24 h n'en partagent que la moitié : des comptes créés en série ne coupent pas l'IA pour les autres. Journaux : `ia_plafond_proche` à 80 %, `ia_plafond_atteint` ensuite. La voix (`parlerTexte`) a son propre plafond, `config/app.plafondVoixParJour` (2000 par défaut), avec les mêmes règles : l'écoute ne coupe jamais le reste de l'IA (`voix: true` dans ces journaux). App Check refuse en plus tout appel qui ne vient pas de l'app (`docs/APP_CHECK.md`) : code `unauthenticated` sans `raison`.
3. Quota par personne et par jour. Un appel raté est rendu à la personne, 5 fois par jour au plus ; il reste compté dans le plafond commun, car il peut avoir été facturé.

| Appels par jour | Gratuit | Ribo+, admin, cuisinière |
| --- | --- | --- |
| `analyserPhoto` | 2 | 30 |
| `repondreQuestion` | 5 | 100 |
| `discuterAvecRibo` | 5 | 100 |
| `parlerTexte` | 50 | 300 |
| `assistantCuisine`, `structurerRecette`, `interviewerCuisiniere` | 40, 30, 80 | pareil |

Le statut est lu dans `users/{uid}` (`abonnement`, `roles`), dans la même transaction que le compteur (`functions/src/premium.ts`). Les plafonds communs valent pour tous, Ribo+ compris.

Un appel à Gemini dure 30 s au plus et 50 s avec la seconde tentative, faite seulement après une réponse illisible ou une panne passagère (429, 5xx). Chaque appel écrit ses jetons dans les journaux (`ia_appel`), jamais son contenu.

## `analyserPhoto`

Quota : 2 par jour, 30 avec Ribo+.

Entrée : `{"image": "<base64>"}` (JPEG, PNG ou WebP, 4 Mo encodés au plus) : la photo arrive avec l'appel et n'est jamais enregistrée. L'ancienne forme `{"photoPath": "photos/{uid}/{fichier}"}` reste acceptée. `{"reveil": true}` répond tout de suite, sans quota : l'app l'envoie à l'ouverture de l'écran pour réveiller le serveur.

```json
{"ingredients": [{"ingredientId": "tomate", "zone": "garde_manger", "confiance": 0.94}], "ignores": 2, "qualite": "sombre"}
```

- `mode` (facultatif) : `aliments` (par défaut) ou `facture` pour une facture d'épicerie. Même réponse, même liste fermée, même quota ; seule la consigne change. Toute autre valeur donne `entree_invalide`, sans consommer de quota.
- `qualite` : absent si la photo est bonne, sinon `sombre`, `floue` ou `sans_aliment`. Si rien n'est reconnu, l'app dit quoi changer.
- Sous 0,6 de confiance, l'app montre l'aliment « à vérifier », sans le cocher.

- Triés par confiance décroissante, sans doublon ; sous 0,3, écartés. `ignores` = nombre de réponses hors liste.
- Liste vide : réponse valide, pas une erreur. L'app propose la liste à cocher.
- Avec `photoPath`, la photo est supprimée avant la réponse, même en cas d'erreur ou de quota atteint. Si la suppression échoue, `purgerPhotos` s'en charge.
- `photoPath` doit être exactement `photos/{son uid}/{nom simple}` ; tout autre chemin donne `role_requis`.

## `proposerPlats`

Sans IA, sans quota. Entrée : `{"cuisineId": "senegal"}` ou `{"cuisineId": null}` pour « Surprends-moi ». Le contenu de la cuisine est lu côté serveur.

```json
{"plats": [{"recetteId": "yassa-poulet", "cuisineId": "senegal", "titre": "Yassa au poulet", "temps": 100, "niveau": "moyen",
  "faisabilite": 0.9, "score": 1.0, "aUtiliserVite": ["poulet_cuisses"],
  "manquants": ["moutarde"],
  "remplaces": [{"ingredientId": "citron", "par": "lime", "niveau": "equivalent"}],
  "fonctionsManquantes": []}],
 "aucuneRecettePourCuisine": false}
```

**Score**

1. Chaque ingrédient non optionnel vaut 1 s'il est là, sinon la valeur du meilleur substitut présent (`equivalent` 0,9 ; `proche` 0,7 ; `depannage` 0,4), sinon 0. Un article ne remplace qu'un seul ingrédient, et jamais s'il est déjà demandé par la recette. Les meilleurs niveaux sont attribués d'abord.
2. `faisabilite` = moyenne de ces valeurs.
3. Un article périmé (date avant aujourd'hui) compte comme absent.
4. Équipement déclaré et une fonction requise manque : `score` = `faisabilite` × 0,5. Équipement non déclaré : pas de pénalité.
5. Bonus de péremption : +0,1 par article utilisé qui périme dans 3 jours ou moins, 0,2 au plus. Il départage des plats proches ; il ne fait pas passer un plat infaisable devant un plat faisable.
6. Tri : score, puis moins d'ingrédients manquants, puis temps, puis id. 3 plats au plus.

« Aujourd'hui » est calculé à l'heure de Montréal.

**Cuisine vide (aucun article).** Pas de classement : 3 plats tirés au hasard parmi ceux que la personne peut manger, de pays variés quand `cuisineId` est `null`. Un plat qui demande un appareil absent passe en dernier ; en prise de masse, le tirage se fait parmi les plats les plus riches en protéines. Chaque appel donne un autre tirage. Le hasard s'injecte dans les tests (`random`).

Si la cuisine n'a aucune recette validée, `aucuneRecettePourCuisine` vaut `true` et `plats` contient la plus faisable des autres cuisines (0 ou 1 plat). Cuisine absente ou inactive : `not-found`.

## `structurerRecette`

Rôle ressource sur `cuisineId`, ou admin. Quota : 30 par jour. N'écrit rien.

Entrée : `{"cuisineId": "senegal", "texte": "…"}` (20 à 15 000 caractères).

```json
{"fiche": {"titre": "…", "portionsDeBase": 4, "temps": 90, "niveau": "moyen", "fonctionsRequises": ["mijoter"],
  "ingredients": [{"ingredientId": "oignon", "quantite": 5, "unite": "unite", "optionnel": false}],
  "etapes": [{"texte": "…", "minuteur": 1500}]},
 "aCompleter": ["portionsDeBase"], "nonReconnus": ["feuilles de baobab"]}
```

Un champ absent de l'explication n'est pas deviné : il vaut `null` et figure dans `aCompleter`. Un ingrédient hors liste va dans `nonReconnus`. La fiche s'ouvre dans l'éditeur, en brouillon.

## `assistantCuisine`

Sans mémoire : l'app renvoie à chaque tour l'étape et la réponse. N'écrit rien ; l'app enregistre après confirmation. L'IA n'intervient que pour l'appareil inconnu (texte ou photo) et la réponse libre. Quota : 40 appels IA par jour ; les choix tactiles sont gratuits.

Entrée :

```json
{"etape": "equipement", "reponse": {"choix": ["four", "autre"], "texte": null, "image": null},
 "installation": {"typeCuisine": "studio", "equipement": [], "appareilsPerso": [], "zones": []}, "appareilPropose": null}
```

`etape: "debut"` ouvre la conversation. `installation` (`zones` = ids) est l'état provisoire ; le serveur le revalide à chaque tour. `preselection` = choix déjà cochés. `image` : photo en base64, envoyée avec l'appel et jamais stockée. `appareilPropose` = l'appareil à confirmer, renvoyé tel quel par l'app.

Sortie :

```json
{"etape": "autre_appareil", "message": "Quel est cet appareil ?", "choix": [{"id": "passer", "libelle": "Passer"}], "preselection": [], "multiple": false,
 "texteLibre": true, "photoPermise": true, "appareilPropose": null, "installation": {"typeCuisine": "studio", "equipement": ["four"], "appareilsPerso": [], "zones": []}}
```

| Étape | Question | Suite |
| --- | --- | --- |
| `type_cuisine` | Comment est ta cuisine ? | `equipement` |
| `equipement` | Qu'est-ce que tu as comme appareils ? (multiple) | `zones`, ou `autre_appareil` si « Autre appareil » |
| `autre_appareil` | Nom ou photo | `confirmer_appareil` |
| `confirmer_appareil` | « C'est bien ça ? » : `oui`, `non` | `oui` → `encore_appareil` ; `non` → `autre_appareil` |
| `encore_appareil` | Un autre appareil ? | `autre_appareil` ou `zones` |
| `zones` | Zones proposées selon la disposition (multiple) | `verification` |
| `verification` | Récapitulatif, « J'enregistre ? » | `contenu` (l'app enregistre), ou `type_cuisine` |
| `contenu` | On remplit ta cuisine ? `photo`, `liste`, `plus_tard` | `fin`, avec le choix retenu : l'app ouvre l'écran |

- Réponse libre là où des choix existent : comparée d'abord aux libellés sans IA, puis par l'IA, qui ne peut rendre que des ids proposés. Rien de compris : la même question revient, avec « Je n'ai pas compris ».
- Appareil déjà au catalogue : son id est utilisé. Sinon, `perso_…` avec des fonctions de la liste fermée.
- Relancer le chat ne touche pas aux articles. Si une zone disparaît, l'app affiche ses articles dans la zone de repli ; ils reviennent si la zone est recréée.
- Frigo et garde-manger sont toujours présents. Un ingrédient dont la zone n'existe pas va au frigo (congélateur) ou au garde-manger (épices).

## `repondreQuestion` (après le MVP, demandée par Guy le 21 déc.)

L'agent pendant la cuisson. Compte requis, quota 5 par jour, 100 avec Ribo+.

Entrée : `{ recetteId, etape: entier | null, question: 3 à 300 caractères, langue: "fr" | "en", portions: 1 à 50 | null, historique: [{ question, reponse }] (3 derniers) }`. Une étape hors de la recette devient `null`.

Sortie : `{ questionId, reponse (600 caractères au plus), etape: index cité | null, horsFiche: booléen, notesUtilisees: ids, minuteur?: secondes (10 à 14 400) }`. L'app propose le minuteur ; il ne part qu'au toucher.

- Recette absente ou en brouillon : `introuvable`. Jamais de réponse sur un brouillon.
- Le modèle reçoit la fiche validée et les notes de la cuisinière (`recettes/{id}/notes`, les 30 plus récentes), comme données.
- Les quantités envoyées au modèle, y compris celles écrites dans les étapes (`etapes.ts`), sont déjà calculées pour `portions`. Les substituts sont ceux du catalogue, sans ceux que la personne ne peut pas manger ; ses allergies ne partent pas.
- Si la cuisine de la personne n'est pas vide, chaque ingrédient et chaque substitut porte `disponible` (un article périmé ou interdit ne compte pas).
- Une étape ou une note que le modèle invente est retirée de la sortie.
- La question et la réponse sont gardées dans `questionsAgent`, **sans l'uid de l'auteur**, 60 jours, pour la cuisinière.

## `discuterAvecRibo` (demandée par Guy le 22 déc.)

Quota : 5 par jour, 100 avec Ribo+, rendu en cas de panne.

Entrée : `{"message": "1 à 500 caractères", "historique": [{"role": "moi" | "ribo", "texte": "…", "plats": ["ids montrés"], "ingredients": ["ids vus sur une photo"]}], "langue": "fr" | "en"}` ou `{"reveil": true}`.

Sortie : `{message, plats (3 au plus, même forme que proposerPlats), actions (3 au plus), suggestions (3 au plus), demo}`.

| Action | Contenu |
| --- | --- |
| `ajouter_courses`, `ajouter_cuisine`, `retirer_cuisine`, `exclure` | `ids` d'ingrédients de la liste fermée |
| `allergie` | `ids` d'allergènes ; ajout seulement, retirer se fait dans le Profil |
| `regime`, `objectif` | `valeur` de la liste fermée |
| `ouvrir` | `valeur` : photo, cuisine, courses, explorer, profil, `pays:<id>` ou `cuisiner:<id de plat>` (ouvre la fiche, qui porte l'avertissement d'allergie) |
| `remplacer` | `valeur` : l'ingrédient ; `options` : `{ingredientId, niveau}[]` lues dans le catalogue par le serveur, sans ce que la personne évite |

Le modèle peut aussi demander `courses_plat` (un id de plat) : le serveur calcule ce qui manque et renvoie `ajouter_courses`.

- Le serveur **n'exécute rien** : l'app montre chaque action, la personne corrige et confirme.
- Seuls les plats validés et sans danger pour la personne sont envoyés au modèle ; sa réponse est filtrée de nouveau. Ses allergies et son régime ne sont jamais envoyés au modèle.
- Les mots de la conversation ne sont ni enregistrés ni journalisés.

## `noterReponse`

Une ressource de la cuisine, ou l'admin, note une réponse.

Entrée : `{ questionId, verdict: "juste" | "a_corriger", correction: 5 à 600 caractères (exigée si a_corriger) }`.

Sortie : `{ statut, noteId: id | null, testId }`.

- `a_corriger` : la correction devient une note de la recette ; l'agent la lit à chaque question suivante.
- Les deux verdicts ajoutent un cas à `testsAgent` (référence : la réponse juste, ou la correction).
- Erreurs : `role_requis` (autre cuisine), `deja_traitee` (déjà notée), `introuvable`, `entree_invalide`.

## File d'approbation : `enregistrerNoteRecette`, `soumettreRecette`, `traiterContribution`

- `enregistrerNoteRecette` : la note d'une cuisinière est enregistrée `en_attente`, avec une entrée `contributions/{noteId}` ; celle de l'admin est `approuvee` d'emblée. Sortie : `{ noteId, versionRecette, statut }`. L'IA ne lit que les notes `approuvee`, ou sans statut (anciennes notes).
- `soumettreRecette` : ressource de la cuisine, ou admin. Entrée : `{ recipeId }`. Sortie : `{ contributionId: "recette_<id>", statut: "en_attente" }`. Soumettre de nouveau remplace la demande précédente.
- `traiterContribution` : admin seulement. Entrée : `{ contributionId, decision: "approuver" | "refuser", texte?: 5 à 600 caractères, commentaire?: 1 à 400 caractères }`. `texte` remplace celui de la note ; les allergènes absents de la fiche sont revérifiés. `commentaire` : un mot pour la cuisinière, gardé seulement en cas de refus et jamais lu par l'IA. Sortie : `{ contributionId, statut: "approuvee" | "refusee" }`.
- Recette approuvée : publiée (`validee`), signée du nom de l'admin, `version` + 1 si elle était en brouillon. Fiche sans ingrédient ou sans étape : `entree_invalide`. Recette refusée : elle reste telle quelle.
- Erreurs : `role_requis`, `introuvable`, `deja_traitee`, `entree_invalide`.

## Liste de tests de l'agent : `npm run tests-agent`

Rejoue chaque cas de `testsAgent` avec les consignes et le modèle du moment, puis fait comparer chaque réponse à l'attendu (`juger_reponse`). Un échec est une régression. À lancer avant de changer une consigne ou le modèle. Sur l'émulateur : IA de démonstration, gratuite. Sur un vrai projet : `--confirmer` obligatoire, environ 2 appels payants par cas.

## `traiterCandidature` (hors liste de CLAUDE.md, exigée par la tâche 7)

Admin seulement. Entrée : `{"candidatureId": "uid", "decision": "accepter", "cuisineId": "senegal"}` ; ou, pour une cuisine nouvelle, `"nouvelleCuisine": {"nom": "…", "pays": "…", "drapeau": "…"}` à la place de `cuisineId` ; ou `"decision": "refuser"`.

Dans une transaction : statut, `roles.ressource`, `ressourcesIds` et `actif: true`. Sortie : `{"statut": "acceptee", "cuisineId": "senegal"}`. Déjà traitée : `failed-precondition`, raison `deja_traitee`.

## `lireTableauAdmin` et `reglerAgent` (espace admin, `docs/ADMIN_PLAN.md`)

Admin seulement (`role_requis` sinon). `lireTableauAdmin` : entrée `{}` ; renvoie les comptes (`count()` côté serveur) de candidatures `nouvelle`, contributions `en_attente` (`aApprouver`), signalements `nouveau`, recettes validées et brouillons, comptes, le détail par cuisine, l'état de l'IA (`agentActif`, `plafondIaParJour`, appels d'aujourd'hui et d'hier lus dans `quotas/__total_*`) et les 10 dernières lignes de `journalAdmin`. N'écrit rien.

`reglerAgent` : entrée `{"agentActif": false}` et/ou `{"plafondIaParJour": 800}` (entier de 0 à 100 000). Écrit `config/app` en fusion et une ligne de `journalAdmin` dans la même transaction ; renvoie l'état de l'IA. Effet au prochain appel de `consumeQuota`.

`modifierCuisine` : `{"cuisineId": "senegal", "actif": false}`. Afficher une cuisine sans cuisinière est refusé (`deja_traitee`). Écrit `cuisines/{id}.actif` et le journal.

`changerRessource` : `{"cuisineId": "senegal", "action": "ajouter", "courriel": "…"}` (compte trouvé dans Auth par son courriel, jamais créé ; il doit avoir un profil et un courriel vérifié, donc Google ou Apple : un compte par mot de passe passe par une candidature) ou `{"cuisineId": "senegal", "action": "retirer", "uid": "…"}`. Met à jour `users/{uid}.roles.ressource` et `cuisines/{id}.ressourcesIds` dans une transaction, avec le journal. Retirer la dernière cuisinière d'une cuisine visible est refusé. Le retrait marche même si le rôle n'existe que d'un côté ou si le profil a disparu. `supprimerCompte` masque une cuisine dont la dernière cuisinière part (ligne de journal « Automatique ») ; accepter une candidature n'affiche une cuisine existante que si elle n'avait aucune cuisinière. `lireTableauAdmin` renvoie les cuisinières de chaque cuisine (`personnes` : uid et nom).

`traiterCandidature` écrit aussi sa ligne de journal (`accepter_candidature`, `refuser_candidature`).

## `listerAppareilsInconnus` et `ajouterAppareil` (espace admin, lot 3)

Admin seulement (`role_requis` sinon). `listerAppareilsInconnus` : entrée `{}` ; lit `appareilsPerso` dans chaque `users/{uid}/cuisine/config` (`collectionGroup`), ignore ce que le catalogue a déjà (nom français ou anglais, sans accents ni casse), compte chaque personne une fois par appareil quelle que soit l'orthographe, et renvoie `{appareils: [{nom, personnes, type, fonctions}], cuisines}` : les 30 plus fréquents et le nombre de cuisines lues. Aucun uid ne sort. Lit toutes les cuisines à chaque ouverture de la page : à revoir au-delà de quelques milliers de comptes.

`ajouterAppareil` : `{"nom": "Couscoussier", "nom_en": "Couscous steamer", "type": "cuisson", "fonctions": ["mijoter"]}` (`nom_en` facultatif ; au moins une fonction de la liste fermée). Crée `appareils/{id}` (id tiré du nom, jamais `perso_…`) et une ligne `ajouter_appareil` au journal, dans une transaction. Refuse un appareil déjà au catalogue (`deja_traitee`). Les prochaines installations le proposent ; les cuisines qui l'avaient en `perso_…` le gardent tel quel.

## `supprimerCompte` (exigée par Apple et la Loi 25)

Entrée : rien. Sortie : `{"supprime": true}`. Appelée par le bouton « Supprimer mon compte » de l'accueil, après une confirmation.

Efface : `users/{uid}` et sa cuisine, `candidatures/{uid}`, les photos `photos/{uid}/`, puis le compte de connexion.
Garde, sans l'uid : les signalements envoyés (la recette reste à corriger) ; les recettes validées (`validee_par` passe à `null`, la signature `validee_par_nom` reste, choisie par la cuisinière pour la publication) ; la cuisine perd l'uid dans `ressourcesIds`. Les `quotas` restent jusqu'à leur TTL de 2 jours : les effacer remettrait le quota du jour à zéro.

Limites connues : un jeton déjà émis reste valable jusqu'à une heure après la suppression (Firebase ne vérifie pas la révocation par défaut) ; pas de reconnexion demandée avant de supprimer (à décider, voir DECISIONS.md).

## `webhookRevenueCat`

Appelée par les serveurs de RevenueCat, pas par l'app : simple adresse HTTPS, sans compte ni App Check. L'en-tête `Authorization: Bearer <REVENUECAT_WEBHOOK_SECRET>` est comparé en temps constant ; un secret de moins de 24 caractères refuse tout. Installation : `docs/PAYMENTS_SETUP.md`.

- Écrit `users/{uid}.abonnement`, et rien d'autre. Compte absent : rien n'est créé.
- L'accès suit la date de fin, pas le nom de l'événement : après une annulation, il reste jusqu'au bout de la période payée.
- Événement en double ou en retard : le plus récent gagne (`evenementLe`). La fin de l'ancienne formule ne ferme pas la nouvelle.
- `TRANSFER` (achats restaurés sur un autre compte) : l'abonnement passe d'un compte à l'autre.
- Réponses : `200` (`enregistre` ou `ignore`), `400`, `401`, `405`, et `500`, après quoi RevenueCat renvoie l'événement. Aucun uid dans les journaux.

## `purgerPhotos`

Tâche planifiée, chaque heure. Supprime les fichiers de `photos/` créés il y a plus de 23 h, pour tenir la promesse de 24 h.

## `trouverMagasins`

Magasins d'alimentation autour d'une position arrondie. Source : OpenStreetMap (service Overpass), gratuit, sans clé. Aucune IA.

- Entrée : `{ lat, lng }`. L'app arrondit au centième de degré (environ 1 km) avant l'envoi ; la fonction arrondit de nouveau.
- Sortie : `{ magasins: [{ id, nom, type, monde, lat, lng, adresse }] }`, 60 au plus. `type` : `supermarche`, `epicerie`, `boucherie`, `poissonnerie`, `primeur`. `monde` : épicerie de produits d'ailleurs, d'après son nom ou sa fiche ; c'est une supposition, pas un inventaire.
- Rayon de 4 km, puis 20 km s'il y a moins de 4 magasins.
- Mémoire `magasins/{lat_lng}` par kilomètre carré, 14 jours, partagée, sans aucun lien avec la personne. Personne ne la lit directement (règle par défaut : refusé).
- Limite : 40 recherches par personne et par jour, à part de l'IA.
- Erreurs : `non_connecte`, `entree_invalide`, `quota_atteint`, `carte_indisponible` (l'app propose alors la carte du téléphone). Une ancienne liste est rendue si le service est en panne.
- Obligation de la licence ODbL : « © contributeurs OpenStreetMap » affiché sous la liste.
- Le service public Overpass convient au développement et à une petite bêta. Avant un vrai lancement : héberger une copie ou prendre un fournisseur.
