# Écrans

Règle : chaque écran a les états chargement, vide et erreur. L'erreur dit ce qui s'est passé et offre « Réessayer » ou une autre voie. Chaque étape envoie un événement Analytics, sans donnée personnelle (ni message, ni nom, ni courriel).

| Écran | Route | Accès |
| --- | --- | --- |
| Connexion | `/connexion` | visiteur |
| Accueil | `/` | compte |
| Installation (assistant) | `/installation` | compte |
| Ma cuisine | `/ma-cuisine` | compte |
| Photo | `/photo` (`?mode=facture` pour une facture d'épicerie) | compte |
| Ingrédients | `/ingredients` | compte |
| Choix de la cuisine | `/cuisines` | compte |
| Trois plats | `/plats?cuisine=…` | compte |
| Recette | `/recette/:id` | compte |
| Mode cuisine | `/recette/:id/cuisiner` | compte |
| Candidature | `/contribuer` | compte |
| Recettes de la ressource | `/ressource` | ressource, admin |
| Éditeur | `/ressource/recette/:id` (`nouvelle` pour créer) | ressource, admin |
| Signalements | `/ressource/signalements` | ressource, admin |
| Tableau de bord | `/admin` | admin |
| Candidatures | `/admin/candidatures` | admin |
| À approuver | `/admin/approbations` (`/admin?onglet=approuver` y mène) | admin |
| Cuisines et cuisinières | `/admin/cuisines` | admin |
| Appareils | `/admin/appareils` | admin |
| Intelligence artificielle | `/admin/ia` | admin |
| Créer un compte ➕ | `/creer-compte` | public ; Google, Apple (iPhone) ou courriel en 3 étapes, puis « Ton compte est prêt » |
| Bienvenue (six questions) ➕ | `/bienvenue` | compte, tant que le profil n'est pas complet |
| Explorer ➕ | `/explorer` (onglet) | compte |
| Courses ➕ | `/courses` (onglet) | compte |
| Cuisiner ➕ | `/ribo` (onglet du milieu) | compte |
| Un pays et ses plats ➕ | `/cuisine/:id` | compte |
| Profil ➕ | `/profil` (avatar de l'accueil) | compte |
| Crédits des photos ➕ | `/credits` | compte |
| Ribo+ ➕ | `/abonnement` | compte, sauf cuisinière (renvoyée à son Studio) |

Barre d'onglets ➕ : Accueil, Explorer, Cuisiner, Ma cuisine, Courses (pastille du nombre à acheter). `/bienvenue?refaire=1` relance les questions d'accueil depuis le Profil. Toucher l'onglet ouvert le ramène à son début.

Sans le rôle, `/ressource` et `/admin` renvoient à l'accueil. Pendant le chargement des rôles, un écran d'attente s'affiche : ni l'écran protégé, ni une redirection trop tôt.

## États et événements

| Écran | Chargement | Vide | Erreur | Événements |
| --- | --- | --- | --- | --- |
| Connexion | bouton inactif avec indicateur | formulaire | message par cas (mot de passe faux, courriel déjà utilisé, réseau) ; fermer la fenêtre Google ou Apple n'est pas une erreur | `connexion_reussie` (methode), `inscription_reussie` (methode) |
| Accueil | indicateur dans la carte « Ma cuisine » | « Ta cuisine est vide » et bouton d'installation | carte d'erreur, le reste marche | `accueil_vu` |
| Installation | bulle d'attente | première question | « Je n'arrive pas à répondre », réessayer ou remplir à la main | `installation_commencee`, `installation_etape` (etape), `installation_confirmee`, `appareil_ajoute` (perso) |
| Ma cuisine | indicateur | par zone : « Rien ici » ; aucune config : proposer l'installation | réessayer | `ma_cuisine_vue` (articles), `article_retire`, `equipement_modifie` |
| Photo (l'appareil s'ouvre tout de suite) | aperçu balayé par une lumière et « Je regarde ta photo… » | choix appareil photo ou galerie | selon la cause (accès refusé, réseau, IA, quota) et toujours « Utiliser la liste » | `photo_prise`, `photo_analysee` (nb, doutes, ignores), `photo_echouee` (raison) ; pour une facture : `facture_analysee` (nb, doutes, ignores), et `mode` = `facture` sur `photo_prise` et `photo_echouee` |
| Cuisiner | « Recherche en cours… », « Analyse de la photo… » | trois façons de commencer et quatre idées | message gardé et « Réessayer » | `ribo_message` (longueur), `ribo_reponse` (plats, actions), `ribo_action` (type, nb), `ribo_echec` (raison) |
| Ingrédients | indicateur | recherche sans résultat ; photo sans aliment : message et liste | réessayer | `ingredients_confirmes` (nb, source, corriges) ; après une facture, à la place : `facture_confirmee` (nb achetés, ajoutes, corriges, courses retirées de la liste) |
| Choix de la cuisine | indicateur | « Aucune cuisine n'est prête » | réessayer | `cuisine_choisie` (cuisine) |
| Trois plats | indicateur | « Aucune recette validée pour l'instant » ; si une autre cuisine a une recette proche, l'app le dit et la montre | réessayer ; « D'autres idées » en échec : les plats restent | `plats_proposes` (nb, cuisine), `plat_choisi` (recette, rang), `autres_idees` (cuisine) |
| Recette | indicateur | « Cette recette n'est plus disponible » | réessayer | `recette_ouverte` (recette), `portions_modifiees` (portions), `epices_vues` (recette, nb), `recette_notee` (recette, note) |
| Mode cuisine | indicateur | recette retirée | réessayer | `cuisson_commencee`, `cuisson_etape` (etape), `cuisson_ingredients_vus`, `cuisson_reprise` (etape), `commande_voix` (commande), `minuteur_lance`, `minuteur_prolonge`, `cuisson_terminee`, `articles_consommes` (nb), `recette_notee` (recette, note) |
| Signaler (feuille) | bouton inactif | champ vide : envoi impossible | le message écrit est gardé | `signalement_envoye` (recette) |
| Candidature | bouton inactif | formulaire ; candidature en attente : son état | saisie gardée | `candidature_envoyee` |
| Studio Cuisinière | indicateur | « Aucune recette » et bouton « Écrire une recette » ; rien d'envoyé : la section est cachée | réessayer | `ressource_ouverte`, `recette_soumise` |
| Éditeur | indicateur | fiche vierge | saisie gardée ; conflit de version expliqué | `recette_enregistree`, `recette_validee`, `recette_soumise`, `recette_dictee` |
| Entretien (`/ressource/recette/:id/affiner`) | « Je prépare ma question… » | « Merci, tu as tout dit là-dessus » | réponse et note gardées, réessayer ; l'enregistrement s'arrête seul : le texte reste | `interview_cuisiniere_ouverte`, `interview_dictee`, `interview_question_passee`, `interview_note_enregistree` (rubrique) |
| Signalements | indicateur | « Aucun signalement » | réessayer | `signalement_resolu` |
| Tableau de bord | indicateur | « Aucune cuisine », « Aucune action » | réessayer | `admin_page_ouverte` (page), à chaque page admin |
| Candidatures | indicateur | « Aucune candidature » | réessayer | `candidature_traitee` (decision) |
| Cuisines et cuisinières | indicateur | « Aucune cuisine » | réessayer | `admin_cuisine_masquee`, `admin_cuisine_affichee`, `admin_ressource_ajoutee`, `admin_ressource_retiree` (cuisine) |
| Intelligence artificielle | indicateur | (toujours un état) | réessayer | `admin_ia_reglee` (agent_actif, plafond) |
| Appareils (`/admin/appareils`) | indicateur | « Aucun appareil inconnu pour l’instant » | réessayer | `admin_page_ouverte` (page), `admin_appareil_ajoute` (type) |
| À approuver (`/admin/approbations`) | indicateur | « Rien à approuver pour l’instant. » | réessayer | `admin_page_ouverte` (page), `contribution_traitee` (type, decision) |
| Ribo+ | indicateur à la place des formules | aucune offre : traité comme une erreur ; déjà abonné : statut et « Gérer mon abonnement » | réessayer ; un achat refusé dit pourquoi ; fermer la fenêtre de paiement n'est pas une erreur | `abonnement_vu`, `abonnement_formule` (formule), `achat_lance` (formule), `achat_reussi` (formule), `achat_annule` (formule), `achat_echoue` (raison), `achats_restaures` (trouve), `abonnement_gere` |

Indicateurs de succès : « ouvrent une recette » = `recette_ouverte` ; « lancent le mode cuisine » = `cuisson_commencee` ; le retour la semaine suivante vient de la rétention d'Analytics ; `ma_cuisine_vue` (articles ≥ 5) mesure l'intérêt de la vue graphique.

## Précisions

- **Ingrédients.** Un seul écran pour la photo et la liste. Les ingrédients vus sont cochés et regroupés en haut. Le contenu actuel de la cuisine est coché ; décocher le retire. Le bouton annonce ce qu'il fera (« Ajouter 6 et retirer 1 »).
- **Facture d'épicerie.** Même écran de confirmation que la photo. Si des aliments achetés sont sur la liste de courses, « Retirer aussi de ma liste de courses » est coché d'avance. Un aliment racheté remplace celui qui est périmé. Décocher une ligne lue veut dire « pas acheté » : ce qui est déjà dans la cuisine y reste. Un aliment sur lequel l'IA hésite ne quitte jamais la liste sans qu'on l'ait coché.
- **Recette.** Trois groupes : « Tu l'as », « Supermarché », « Épicerie spécialisée ». Un ingrédient manquant montre ses substituts et signale ceux que l'utilisateur possède. Portions de 1 à 20. Les minuteurs et le temps ne changent pas avec les portions, et l'écran le dit. Nom de la personne qui a validé la fiche.
- **Mode cuisine.** « Tout sortir d'abord » ouvre la liste à cocher. Plusieurs minuteurs peuvent tourner ; ils restent visibles d'une étape à l'autre et sur l'accueil, où une carte propose de reprendre. Avec « Lire », on peut commander à la voix : le micro s'ouvre une fois après chaque lecture. À la fin, les ingrédients utilisés sont proposés, décochés par défaut : on a rarement fini le sac de riz.
- **Trois plats, cuisine vide.** Des idées au hasard, sans classement. « D'autres idées », ou tirer l'écran vers le bas, en propose trois nouvelles.
- **Studio Cuisinière.** Aucun mot technique. En haut, ce qui est envoyé : « En attente de validation », « Validé et ajouté » ou « À revoir » avec le mot de l'admin. Puis deux gestes : choisir le pays, toucher « Raconter une nouvelle recette (à la voix) ». Zones tactiles de 56 dp au moins.
- **Limite gratuite du jour.** Dans Cuisiner, Photo et l'assistant de cuisson, le message est suivi de « Passer à Ribo+ », jamais montré à qui l'a déjà, à l'admin ou à une cuisinière.
- **Entretien.** Un gros micro au centre : « Appuyer pour parler », « Appuyer quand j'ai fini », puis « Envoyer ma réponse ». Après l'envoi, une confirmation ramène au Studio.
- **Éditeur.** « Garder pour plus tard », « Envoyer ma recette » et « Valider et publier » sont des boutons distincts. Quitter avec des changements demande une confirmation. Une explication dictée est gardée si le réseau échoue.
