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
| Facturation : le compte qui paie l'app de sport (projet `nabtrack-4cc70`), choisi par Guy ; alerte de budget 10 $ CA (50, 90, 100 %) | Blaze est obligatoire pour les fonctions et le stockage |
| Fonctions déployées : `proposerPlats`, `supprimerCompte`, `traiterCandidature`, `purgerPhotos`. Pas les trois fonctions IA | Pas encore de clé Gemini. Le secret `GEMINI_API_KEY` existe avec une valeur factice (`pas-encore-de-cle`), à remplacer par `firebase functions:secrets:set GEMINI_API_KEY --project dev` |
| Les 5 recettes de démo y sont « validées » (signées « Fiche de démonstration ») ; `seed.js --recettes-demo` refuse tout projet sans `-dev` | Tester les plats sans cuisinière réelle ; jamais en production |
| Un compte de test `testeur@app-cuisine.test`, mot de passe aléatoire donné à Guy, hors de git | `demo-1234` serait public sur un projet en ligne |
| Configuration de l'app : `config/dev.json` (ignoré par git) ; `.firebaserc` porte l'alias `dev` | Les clés d'API Firebase identifient le projet ; elles ne sont pas des secrets, mais restent hors de git par règle du projet |

