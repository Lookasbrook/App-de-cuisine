# Décisions

## Ouvertes : à trancher par Guy

| Décision | Suggestion | Raison | Hypothèse prise cette nuit |
| --- | --- | --- | --- |
| Les 2 cuisines du lancement | Québec, et celle dont la personne ressource est prête en premier | Sans personne ressource, la cuisine n'apparaît pas : la disponibilité compte plus que le choix du pays | Québec et Sénégal, seulement comme données de test. Changer = modifier `seed/`. |
| La première personne ressource | La nommer avant d'inviter des testeurs, une par cuisine | Les 5 recettes de départ ne sont validées par personne ; sans elle, l'app en prod est vide | Comptes fictifs dans l'émulateur |
| Où appeler Gemini | Cloud Functions | Consignes, liste fermée, quotas et suppression de la photo restent côté serveur | Cloud Functions, derrière une interface |
| Nom de l'app | Vérifier 3 noms (App Store, Google Play, domaine, registre des marques du Canada) avant de créer les fiches des stores | L'identifiant de l'app ne change plus après la première publication | `app-cuisine`, identifiant `com.example.appcuisine` **à remplacer** |
| Budget du test de pub | Attendre la bêta ; fixer d'abord le seuil de rétention qui justifie de payer | Payer avant de savoir si les gens reviennent n'apprend rien | Rien |

## Nouvelles questions apparues cette nuit

| Question | Suggestion | Raison |
| --- | --- | --- |
| Que veut dire « 80 % de bonnes réponses » ? | F1 ≥ 0,80 sur les 30 photos | Pénalise autant les oublis que les ingrédients inventés |
| Allergènes | Ajouter un champ `allergenes` aux ingrédients avant la bêta | L'app propose des plats aux arachides et des substituts, sans avertir. Hors du cahier des charges, donc pas construit. |
| Régimes (halal, sans porc) | Même mécanisme que les allergènes | Le porc haché est proposé comme substitut du bœuf haché |
| Suppression du compte dans l'app | **Faite le 21 déc.** (`supprimerCompte`) | Reste à trancher par Guy : la signature d'une cuisinière supprimée reste-t-elle sur ses recettes publiées ? Pour l'instant oui (seul l'uid part). Aussi à décider : demander de se reconnecter juste avant de supprimer (Apple le recommande, coûte un écran de plus). |
| Accord avec les personnes ressources | À rédiger avant la première validation publique | Les recettes portent leur nom |
| Confidentialité (Loi 25, Québec) | Politique de confidentialité avant la bêta ; y nommer Google comme sous-traitant | Les données Firebase peuvent rester à Montréal ; le lieu de traitement de Gemini est à vérifier, et le consentement à Analytics aussi |

## Prises cette nuit

| Décision | Raison |
| --- | --- |
| Rôles dans `users/{uid}.roles`, pas dans les jetons Auth | Un retrait prend effet tout de suite |
| Région `northamerica-northeast1` (Montréal) | Proche des utilisateurs. **Irréversible pour Firestore** : à confirmer en créant le projet. |
| Modifier une recette validée la remet en brouillon, sauf revalidation | Aucun texte non validé n'atteint un utilisateur |
| Cuisine de l'utilisateur en 2 documents | 2 lectures au lieu de 150 |
| Pas de « flavors » ; options par `--dart-define-from-file` | Moins de configuration native à maintenir |
| Écran de `structurerRecette` limité à un champ « Coller mon explication » | Fonction du MVP selon CLAUDE.md §7, mais absente des 7 tâches |
| Zones : les 4 fixes seulement | Le cahier réserve les zones libres à l'après-MVP |

## Projet Firebase de développement (21 déc., à la demande de Guy)

| Décision | Raison |
| --- | --- |
| Projet `app-cuisine-dev-4c96`, Firestore et Storage à Montréal (`northamerica-northeast1`) | Tester sur un vrai iPhone : le SDK iOS refuse d'envoyer le jeton en HTTP vers l'émulateur du Mac |
| Facturation : le compte qui paie l'app de sport, choisi par Guy ; alerte de budget 10 $ CA (50, 90, 100 %) | Blaze est obligatoire pour les fonctions et le stockage |
| Fonctions déployées : `proposerPlats`, `supprimerCompte`, `traiterCandidature`, `purgerPhotos`. Pas les trois fonctions IA | Pas encore de clé Gemini. Le secret `GEMINI_API_KEY` existe avec une valeur factice (`pas-encore-de-cle`), à remplacer par `firebase functions:secrets:set GEMINI_API_KEY --project dev` |
| Les 5 recettes de démo y sont « validées » (signées « Fiche de démonstration ») ; `seed.js --recettes-demo` refuse tout projet sans `-dev` | Tester les plats sans cuisinière réelle ; jamais en production |
| Un compte de test `testeur@app-cuisine.test`, mot de passe aléatoire donné à Guy, hors de git | `demo-1234` serait public sur un projet en ligne |
| Configuration de l'app : `config/dev.json` (ignoré par git) ; `.firebaserc` porte l'alias `dev` | Les clés d'API Firebase identifient le projet ; elles ne sont pas des secrets, mais restent hors de git par règle du projet |

## Agent pendant la cuisson, voix et notation (21 déc., à la demande de Guy)

Guy a demandé ces fonctions maintenant ; CLAUDE.md §11 les plaçait après le MVP. Sa demande lève cette limite pour elles.

| Décision | Raison |
| --- | --- |
| L'agent progresse par les cuisinières, pas par réentraînement : une correction devient une note de la recette, chaque réponse notée un cas de test | Choix de Guy (« avec les cuisinières »). Reste fidèle à « l'IA n'invente jamais » : il ne sait que ce qu'une cuisinière a validé |
| Questions gardées 60 jours sans l'uid de l'auteur ; l'écran le dit à l'utilisateur | La cuisinière juge la réponse, pas la personne ; Loi 25 |
| Lecture à voix haute et dictée avec `flutter_tts` 4.2.5 et `speech_to_text` 7.5.0 (validés par Guy, documentation lue) | Voix du téléphone : gratuit, sans serveur |
| Une question dictée reçoit sa réponse lue à voix haute ; une question écrite non | Les mains sont prises quand on dicte |
| Interrupteur à distance `agent_actif` (Remote Config) | Couper l'agent sans nouvelle version si les réponses ou le coût posent problème |
| Sur le projet dev, IA de démonstration tant que la clé Gemini manque | Tester tout le parcours sur l'iPhone sans clé ni frais ; jamais en production |


## Ribo : profil, allergies, rappels, courses, monde (21-22 déc., à la demande de Guy)

Guy a demandé ces fonctions maintenant (« je veux voir tous les écrans », allergies, rappels, autres pays) ; CLAUDE.md §11 plaçait listes de courses et autres cuisines après le MVP. Sa demande lève cette limite pour elles.

| Décision | Raison |
| --- | --- |
| Nom provisoire « Ribo » (« nourriture » en mooré), choisi par Guy ; pas le nom définitif | CLAUDE.md §9 : le nom final reste à Guy |
| Profil recueilli par une conversation à choix tactiles avec Ribo (prénom, cuisines, allergies, régime, foyer, niveau, rappel), « Plus tard » toujours possible | Plus engageant qu'un formulaire ; aucune donnée obligatoire |
| Filtre allergies et régime **fermé en cas de doute**, au serveur et dans l'app : ingrédient sans étiquettes, étiquette inconnue ou préférence illisible = écarté | Une erreur d'allergie est grave ; mieux vaut un plat de moins |
| Un plat dont un ingrédient obligatoire est interdit n'est jamais proposé ; un ingrédient facultatif interdit est signalé « Sans X, pour toi » ; un substitut interdit n'est jamais proposé | Même règle partout, testée dans l'émulateur |
| Rappels natifs (AlarmManager, UNUserNotificationCenter) par un canal de méthode, sans paquet | Pas de paquet non validé par Guy ; inexact sur Android pour ne pas demander l'alarme exacte |
| Le rappel du jour garde un texte général ; chaque ingrédient qui va se perdre a sa propre alerte datée | Une notification répétée ne doit pas nommer un ingrédient qui n'est plus là |
| « Non merci » au rappel = aucune notification, alertes de péremption comprises ; on peut les activer dans le Profil | Respecter le refus ; la permission n'est demandée qu'avec un choix explicite |
| Ranger les courses : un article déjà en cuisine garde sa date ; un périmé est remplacé | Ne jamais effacer une date de péremption sans raison |
| 12 cuisines, 168 ingrédients, 56 recettes de démonstration (`seed/recettes.json`) | Demande de Guy ; chaque recette reste à valider par une vraie cuisinière |
| Sur le projet dev, les fiches de démonstration portent un bandeau « une cuisinière doit encore la valider » | Honnête : elles ne sont pas validées par une personne |

## Ribo qui agit, pays et plats (22 déc., à la demande de Guy)

| Décision | Raison |
| --- | --- |
| Ribo devient l'onglet du milieu ; le Profil passe derrière l'avatar de l'accueil | Guy ne voyait pas l'IA ; cinq onglets restent le maximum lisible |
| Ribo prépare, la personne confirme : chaque action est une carte qu'on peut corriger | « Rien n'est placé sans confirmation » (CLAUDE.md §3) |
| Ribo ajoute une allergie mais n'en retire jamais | Une phrase mal comprise ne doit pas rendre un plat dangereux |
| Les plats connus d'un pays sont visibles même sans recette, avec « bientôt » et « Je le veux » | Demande de Guy ; aucune recette n'est inventée pour autant |
| Photo envoyée dans l'appel, plus petite (1280 px), sans passer par le stockage | Un aller-retour au lieu de trois, et rien à supprimer ensuite |
| Les suggestions se recalculent dès qu'une allergie, le régime, l'objectif ou la cuisine change | Avant, l'accueil pouvait garder un plat devenu interdit |
| Prise de masse : estimation « environ X g de protéines », jamais de conseil médical | Quantités de démonstration, à valider par une cuisinière |
| La langue se change seulement dans le Profil | Demande de Guy |

## Position et magasins (22 décembre 2026)

- Accord de Guy : `geolocator` et `url_launcher`. Position facultative, demandée seulement au toucher de « Utiliser ma position », jamais au démarrage ni en arrière-plan.
- Android : position approximative seulement (`ACCESS_COARSE_LOCATION`). iPhone : « pendant l'utilisation » ; construire avec `BYPASS_PERMISSION_LOCATION_ALWAYS=1` pour que le paquet ne réclame pas la position permanente.
- Sans position, tout marche : « Chercher sur la carte » ouvre l'app de cartes avec les bons mots.
- « À racheter bientôt » (Courses) vient des dates de la cuisine de la personne ; rien n'est ajouté sans un toucher.
- Le stock n'est jamais promis : aucune source gratuite ne le donne, et l'écran le dit.

## Suites de la QA externe (22 décembre 2026, accord de Guy)

| Décision | Raison |
| --- | --- |
| Catalogue gardé en mémoire par le serveur : recettes 1 minute, ingrédients et appareils 5 minutes | Le relire en entier à chaque message coûtait cher |
| Les plats proposés, leur pays et leurs ingrédients sont comparés à Firestore juste avant la réponse ; au moindre changement, tout est relu | Une recette retirée ou un allergène corrigé compte tout de suite |
| Liste numérotée du modèle acceptée seulement si chaque ligne est le nom d'un plat proposable ; quantités toujours refusées | Une liste de plats était prise pour une recette inventée |
| Recherche de magasins : seule une demande au service de cartes compte dans la limite du jour | Le même quartier est déjà en mémoire |
| Arrivée : présentation en 2 pages, 5 étapes de questions au lieu de 6 ; « Ton niveau » n'est plus demandé | Le niveau ne changeait aucun résultat |
| Après les questions, la page demandée au départ s'ouvre | Elle était perdue |
| Un test qui touche à côté d'un bouton échoue | Il ne prouvait rien |
| Non retenu : compteur d'IA en plusieurs morceaux, personnage remplacé par des photos, serveur de cartes de secours, découpage des gros écrans | Voir le plan : plafond moins strict, demande de Guy, serveur en panne à l'essai, rien d'urgent |

## Recettes, outils de l'IA et photos (22 décembre 2026, à la demande de Guy)

| Décision | Raison |
| --- | --- |
| `seed/recettes.json` est la seule source des 56 fiches | `tool/seed_world.py` en gardait une vieille copie et l'aurait remise |
| Les textes anglais sont écrits d'avance, pas traduits à la volée | Une traduction automatique pourrait changer une quantité ou une cuisson ; à relire par les cuisinières |
| Une cuisinière qui change une étape efface son anglais ; l'app remontre alors l'avis « recette en français » | Un ancien texte anglais ne doit pas contredire la fiche |
| Les quantités écrites dans les étapes suivent les portions ; les temps, non | Avant, la liste disait 8 portions et l'étape 4 |
| Avant de publier, l'éditeur avertit (minuteurs plus longs que le temps, viande sans température) sans bloquer | La cuisinière décide |
| Remplacements et courses d'un plat : le modèle nomme, le serveur remplit depuis le catalogue | L'IA n'invente rien et une allergie est toujours respectée |
| Photo : aliment douteux montré mais pas coché ; on peut ajouter plusieurs photos | Rien n'est placé sans confirmation |

## Cuisiner téléphone à la main, mains sales (22 décembre 2026, à la demande de Guy)

| Décision | Raison |
| --- | --- |
| Android : service au premier plan, pas une alarme système | Sans l'autorisation « alarmes exactes », Android peut sonner plusieurs minutes trop tard. À déclarer dans la Play Console avant publication |
| iPhone : AlarmKit dès iOS 26, sinon notification | Seule une vraie alarme s'entend en mode silencieux |
| La cuisson en cours est liée au compte et effacée à la déconnexion | Les allergies d'une personne ne valent pas pour une autre |
| Les ingrédients se cochent dans la feuille existante, pas dans un écran avant l'étape 1 | Un écran de plus ralentit les recettes simples |
| Pas de glissement pour changer d'étape | Il se confond avec le retour du téléphone et avec les lecteurs d'écran |
| Commande vocale : une écoute après chaque lecture, jamais en continu | L'écoute continue coupe, bipe et s'entend elle-même |
| Cinq commandes reconnues par des mots fixes, sans IA | Une phrase dite à quelqu'un d'autre ne doit rien déclencher |

Détail du tri : `docs/reviews/cuisson-gemini.md`.

## Cuisinières, classiques de la diaspora et idées au hasard (23 décembre 2026, à la demande de Guy)

| Décision | Raison |
| --- | --- |
| Cuisine vide : trois plats tirés au hasard par le serveur, de pays variés, sans badge « Le plus faisable » | Un classement sans ingrédients ne veut rien dire ; allergies, régime et exclusions filtrent avant le tirage |
| « Tous les pays d'Afrique » se lit sur le drapeau (54 pays), sans liste d'ids | Un pays ajouté à la base compte tout de suite. Haïti n'en fait pas partie |
| Ce bouton ajoute seulement ; un pays se retire un par un | Ne pas retirer un accès par erreur |
| L'entretien cherche la préparation et l'assaisonnement, sans mesures exigées ni adaptation demandée | La cuisinière raconte comme chez elle ; c'est l'app qui adapte à chaque cuisine |
| L'assistant de cuisson sait ce que la personne a (`disponible`), et n'adapte qu'avec les substituts du catalogue et les notes approuvées | Il n'invente jamais de substitut |
| Les réponses de l'assistant et les signalements passent en bas du Studio, avec des mots, au lieu de deux icônes | Une icône sans libellé se devine ; un signalement doit quand même arriver à la cuisinière |
| Une recette pas encore dans l'app s'envoie, elle ne s'explique pas en entretien | Le serveur ne pose des questions que sur une recette validée |
| Le mot de l'admin sur un refus est facultatif, et reste sur la contribution | Il parle à la cuisinière ; l'IA ne doit jamais le lire |

## Espace admin et rapport QA (25 décembre 2026, recommandations de Claude, feu vert de Guy)

- **Compteur global des appels IA (P1.2 du rapport QA)** : un seul document par jour jusqu'à la bêta. Le blocage n'apparaît qu'avec beaucoup d'appels simultanés ; les transactions réessaient. À répartir sur plusieurs documents si `ia_plafond` ou des échecs de transaction apparaissent dans les journaux.
- **Serveur de carte de secours (P1.5)** : non. Il recevrait la position arrondie des gens ; la liste gardée en mémoire 14 jours sert déjà de secours.
- **Accueil plus court (P2.4) et illustration animée (P2.5)** : gardés tels quels jusqu'au retour de Guy après un essai sur téléphone.
- **Gestion des cuisinières** : une seule, `/admin/cuisines` avec `changerRessource` (journalisée, une cuisine visible garde toujours une cuisinière). `gererRoleCuisiniere` et `listerCuisinieres` restent déployées sur dev, sans appel, jusqu'à ce que Guy demande de les retirer.
