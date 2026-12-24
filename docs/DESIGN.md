# Système visuel

Source dans le code : `lib/app/theme.dart` (couleurs, typographie, composants) et `lib/core/widgets/ui.dart` (petits blocs réutilisables). Ce fichier explique les choix ; le code fait foi.

## Intention

Une cuisine claire et chaleureuse, pas un tableau de bord. On lit l'app avec des mains occupées : textes grands, une seule action principale par écran, toujours en bas et à portée du pouce.

## Couleurs (`Palette`)

| Nom | Valeur | Usage |
| --- | --- | --- |
| leaf | `#1E5B45` | couleur principale : boutons, liens, coches |
| leafDeep | `#123D2E` | texte sur fond vert clair, minuteur en cours |
| leafSoft | `#DCEBE3` | fonds de confirmation (« Validée par », photo analysée) |
| mango | `#F0A030` | appel principal de l'accueil, « C'est prêt », minuteur sonné |
| mangoSoft / mangoInk | `#FCEBCB` / `#7A4600` | urgence douce : à utiliser vite, il te faudrait, brouillon |
| chili | `#B3372B` | erreurs et produits périmés seulement |
| ink / muted | `#17211D` / `#56645E` | texte / texte secondaire |
| line | `#E6DFD3` | bordures décoratives, séparateurs |
| control | `#76847E` | contours qui portent un état (cases à cocher, « pas encore à toi ») : 3:1 ou plus sur tous les fonds |
| ground / sunken / card | `#F4F5F2` / `#E9EDE7` / blanc | fond d'écran (blanc neutre) / zones en creux / cartes |

Règle : le rouge ne sert jamais à dire « il manque quelque chose ». Un manque, c'est de la mangue ; le rouge, c'est une erreur ou un produit périmé.

Couleurs des zones (`ZoneLook`) : frigo bleu, congélateur indigo, garde-manger sable, épices terre cuite. Elles servent d'icône ou de point, jamais de fond de pastille.

### Pas de mode sombre

Décidé avec Guy le 21 décembre 2026, sur l'avis de la revue Gemini : l'app reste claire, même quand le téléphone est en mode sombre (`ThemeMode.light`). Une cuisine est éclairée, et les photos de plats se lisent mieux sur un fond chaud. Le fond est passé d'un gris vert à un blanc cassé chaud (`#FAF7F2`).

Contraste mesuré : `muted` 5,8:1 sur `ground` et 5,4:1 sur `sunken` ; `control` 3,7:1 et 3,4:1 (contours, seuil 3:1) ; `leaf` 7,5:1 ; `mangoInk` 7,3:1 ; `chili` 5,6:1 ; `heroSub` sur `hero` 8,8:1.

Les couleurs restent lues dans `context.palette` : changer la palette se fait en un seul endroit.

## Langues

- Deux langues : français (lancement au Québec) et anglais. Le premier écran (`/langue`) demande la langue, écrite dans les deux langues, avant la connexion, une seule fois : le choix est gardé sur l'appareil (`shared_preferences`). On la change ensuite en un toucher depuis l'accueil (« English » / « Français »).
- Dans le code, chaque texte garde sa traduction à côté : `context.t('Trouver un plat', 'Find a dish')`. Hors widget : `lang.t(…)`. Les libellés du catalogue (zones, unités, niveaux, appareils) ont un `labelEn` ; ingrédients, appareils et cuisines ont un `nom_en` dans Firestore (`nomIn(lang)`).
- Quantités et dates suivent la langue : « 1,25 kg » / « 1.25 kg », « 30 déc. » / « Dec 30 », « 2 c. à soupe » / « 2 tbsp ».
- L'assistant d'installation reçoit `langue` et répond dans cette langue. Les messages d'erreur du serveur connus ont leur anglais côté app (`failure.dart`).
- Les recettes restent dans les mots de leur cuisinière : pas de traduction automatique (l'IA n'écrit jamais de recette). En anglais, la fiche le dit sous « Checked by ».
- Les outils des cuisinières et de l'admin (`/ressource`, `/admin`) existent aussi dans les deux langues. Seules les questions de l'IA pendant l'entretien d'une cuisinière restent en français, comme les titres de ses recettes dans son espace.
- Les demandes d'autorisation de l'iPhone (appareil photo, micro…) sont dans `ios/Runner/fr.lproj` et `en.lproj` : changer un texte veut dire changer les deux, et `Info.plist`.
- Les traductions anglaises (écrans et 150 ingrédients) sont à faire relire par une personne anglophone avant la sortie.

## Images

- Chaque recette et chaque cuisine peut avoir une `photo` : un fichier de l'app (`assets/photos/…`) ou une image `https`. Rien d'autre n'est accepté, ni par le serveur (`parsePhoto`) ni par les règles Firestore.
- `DishPhoto` (`ui.dart`) affiche la photo ; si elle manque ou ne charge pas, une assiette sur un dégradé mangue la remplace (plus foncé quand un texte blanc est posé dessus : `underText`). Jamais de carré gris ni d'image cassée. Dans la page d'un pays, un plat sans photo est une ligne de texte (« Eru · Bientôt »), pas une carte vide.
- Où : en tête des cartes de plats (4:3 pour le plus faisable, 16:9 pour les autres), en tête de la fiche, sur la page d'un pays, dans les résultats de « Cuisiner ».
- `LivingPhoto` : la photo s'approche lentement une seule fois et les plats chauds fument. Rien ne bouge si le téléphone demande moins d'animations.
- Toutes les photos passent par `tool/dish_photos.py` : même cadrage 4:3, même lumière, un peu plus chaude. La liste choisie à l'œil est dans `tool/dish_photos.json`. Un plat sans photo juste reste une ligne de texte : mieux vaut pas de photo qu'un autre plat.
- Les photos de démo viennent de Wikimedia Commons, sous licence libre ; auteur et licence dans `assets/photos/CREDITS.md` et dans l'app (Profil, « Crédits des photos »). Chaque photo est regardée avant d'être ajoutée, et elle montre le plat annoncé (un yassa au poulet, pas au mouton). Avant la sortie, chaque cuisine pourra les remplacer par les photos de sa cuisinière.

## Vue 3D de la cuisine

- Ma cuisine s'ouvre sur la pièce en perspective (`kitchen_scene.dart`) ; la liste reste à un toucher (« Vue 3D / Liste »).
- Dessinée en Flutter seul : une petite projection 3D sur un `CustomPaint`, sans paquet. Un meuble par zone : frigo, congélateur, garde-manger, étagère à épices. Un comptoir neutre et une fenêtre servent seulement à faire « cuisine ».
- Chaque meuble porte son nom et, s'il contient quelque chose, son nombre d'ingrédients (jamais « 0 »), et un point : mangue quand un produit est à utiliser vite, rouge seulement quand un produit est périmé. Les ronds s'écartent seuls pour ne jamais se couvrir.
- Sous la pièce, une rangée de puces blanches (« Frigo 5 », « Congélateur 1 »…) ouvre les mêmes contenus : une cible sûre pour qui ne pense pas à toucher le dessin.
- Cuisine vide : une phrase au-dessus de la pièce invite à cocher ce qu'on a.
- Glisser tourne la pièce ; toucher un meuble ouvre son contenu dans une feuille du bas, triée par date.
- Toucher un meuble ouvre d'abord sa porte (320 ms : intérieur sombre, trois étagères, quelques produits colorés), puis la feuille. Garde-manger à deux portes ; frigo et congélateur gonds à droite pour qu'on voie l'intérieur sous l'angle de départ. Pas de porte pour les épices. Sans animation si le téléphone en demande moins.
- La pièce reprend l'installation de la personne : feux si elle a des plaques (ou si rien n'est dit), hublot et poignée si elle a un four, jusqu'à trois petits appareils posés sur le congélateur (micro-ondes, friteuse à air, mijoteuse…). Une tache de lumière sous la fenêtre.

## Images des ingrédients

- Une vignette de 40 pt, coins arrondis, à gauche du nom : Ma cuisine (liste), liste à cocher, recherche d'ingrédient, fiche recette.
- Sans image pour cet ingrédient : la même vignette crème avec l'icône de sa zone, très pâle, pour qu'une liste n'ait jamais de trou ; rien du tout tant que l'app n'a aucune image. Les images arrivent par planches de 9 (prompt dans `docs/reviews/prompt-gemini-images-ingredients.md`), découpées par `tool/slice_ingredients.py` en `assets/ingredients/<id>.webp` (256 px).
- Même style partout : vue à 45°, lumière douce en haut à gauche, fond `#FAF7F2`, même petit bol blanc pour le vrac.
- Accessibilité : chaque meuble est un bouton pour le lecteur d'écran (« Frigo : 5 ingrédients, 1 périmé, 3 à utiliser vite »). L'entrée animée (900 ms) est supprimée si le téléphone demande moins d'animations.

## Typographie

- Titres : **Bricolage Grotesque** (600, 700, 800).
- Texte : **DM Sans** (400 à 700).
- Les deux polices sont sous licence OFL et embarquées dans `assets/fonts/` avec leur licence. Aucun téléchargement au lancement.
- Texte courant : 16 px minimum. Une étape en mode cuisine fait 26 px.

## Formes et espacements

- Cartes : rayon 16, blanches sur le fond gris-blanc, sans bordure ni ombre. Photos : 12. Puces : 10.
- Boutons : hauteur 54, rayon 14.
- Feuilles du bas : rayon 24.
- Marges d'écran : 16 à 20 px. Grille de 4 px.

## Blocs réutilisables (`ui.dart`)

- `SectionTitle` : titre de section avec action à droite.
- `MetaPill` (neutral, good, urgent, alert) : temps, niveau, péremption, statut.
- `BottomAction` : barre blanche fixée en bas, pour l'action principale de l'écran.
- `LeadIcon` : icône seule, au trait. Jamais dans un carré ou un rond de couleur.
- `SectionLink` : lien au bout d'un titre, aligné sur la marge.
- `photoShade` : dégradé sous un texte blanc, sur le bas de la photo seulement.
- `DishPhoto` : photo de plat ou de cuisine, avec fond de remplacement.
- `MessageView` (`async_view.dart`) : tous les états vides et d'erreur.
- `CoachTip` (`coach_tip.dart`) : un conseil court en haut d'un écran, à la première visite. Un seul par écran, dans la page et jamais par-dessus, sous les alertes d'allergies. Fermé par « Compris » ou la croix ; Profil › « Réafficher les conseils d'utilisation » les ramène.

## Règles

1. Une action principale par écran, en `BottomAction` quand la page défile.
2. Chaque écran garde ses trois états : chargement, vide, erreur.
3. Les dates s'écrivent comme on les dit : « demain », « 30 déc. », jamais « 2026-12-30 ».
4. Les libellés du catalogue commencent par une majuscule à l'affichage (`capitalize`).
5. Le texte agrandi (réglage du téléphone) doit grossir, jamais rétrécir : pas de `FittedBox` sur un libellé. Les icônes qui portent un sens grossissent avec lui (`context.iconSize`, `ScaledIcons`). Testé à 130 % et 200 % (`test/app/large_text_test.dart`).
6. Mouvement rare et court : le changement d'étape du mode cuisine (220 ms) et l'arrivée de la vue 3D (900 ms) ; rien ne bouge si le téléphone demande moins d'animations.
7. Retour tactile seulement sur les moments forts : étape suivante, plat terminé, minuteur sonné.
8. Le bouton Apple est noir avec le logo Apple, de la même taille que les autres : un bouton Apple personnalisé doit se reconnaître au premier coup d'œil (App Review le contrôle).
9. Une couleur se lit dans `context.palette`, jamais dans une constante : la palette change en un seul endroit.
10. Une suppression se rattrape : retirer un ingrédient affiche « Annuler » quelques secondes ; se déconnecter demande une confirmation.
11. Les quantités se lisent comme en cuisine : « 1,25 kg », « 1 L », jamais « 1250 g ».
12. Les tests de widgets tournent à la taille d'un téléphone (412 × 915, `test/flutter_test_config.dart`) : un débordement fait échouer le test.

## Ce qui faisait « app générée », et qu'on ne refait pas (22 décembre 2026)

Revue externe demandée par Guy, écran par écran.

1. Pas d'icône dans une tuile colorée. Une icône n'est là que si elle aide à choisir.
2. Une information courte est une ligne de texte (« 1 h 15 · Moyen · 10 à acheter »), pas une rangée de pastilles. Les pastilles restent pour ce qui est urgent.
3. Pas d'emoji ni de drapeau en décor : un pays se reconnaît à son plat.
4. Pas de compteur à zéro, pas de bloc vide : on cache ce qui n'a rien à dire.
5. Pas d'espacement ajouté entre les lettres.
6. Un remplacement tient en une ligne sous l'ingrédient (« ou riz basmati + 1 ») ; le détail s'ouvre d'un toucher.
7. On n'annonce pas « validé par des cuisinières » tant que les fiches sont des démonstrations.
8. Les allergies de la personne restent en évidence (rouge, gras), même dans une ligne de texte.
9. Apostrophes courbes à l'affichage (`typeset`), espace insécable avant « : », « ? » et « ! ».

## Premiers écrans : la scène de cuisine

Une personne dessinée en aplats cuisine sur fond vert nuit (`cook_scene.dart`) : elle coupe une carotte (langue), remue pendant que le téléphone parle (présentation, page 2), fait sauter des légumes (fin des questions, accueil). Tout est dessiné par le code. Quelques boucles, puis repos ; un toucher la relance ; image fixe si le téléphone demande moins d'animations. La marmite 3D a été retirée : elle faisait « généré par IA » (Guy, 22 décembre 2026). Les photos de plats montrent toujours la nourriture seule. Les pays apparaissent mélangés d'un continent à l'autre, jamais par ordre alphabétique.

## Logo, connexion et ton (22 décembre 2026)

- **Logo** : un bol crème et une forme mangue qui en sort, sur le vert de la marque. Deux formes, deux couleurs, lisible à 24 px. `lib/app/mark.dart` et `tool/make_icon.py` partagent les mêmes nombres ; le script écrit toutes les tailles.
- **Connexion et création de compte** (`entry_page.dart`) : fond clair, logo, titre, boutons. **Aucune image derrière** (demande de Guy). Google et Apple d'abord, le courriel ensuite.
- **Présentation** : ce qu'est l'app sur de vrais plats, puis trois étapes (montrer ce qu'on a, choisir un pays, cuisiner pas à pas).
- **Ribo est le nom de l'app, pas un personnage** : pas de « je », pas de bulles, pas d'avatar. On écrit « l'app » ou « l'IA ». L'onglet du milieu est une recherche de plats.

## Après la deuxième critique externe

- L'accueil et « Cuisiner » montrent de vrais plats à faire ce soir, même quand la cuisine est vide. Sans ingrédient noté, on donne le temps, pas « 7 à acheter ».
- Page pays : les plats cuisinables en grand, les autres en lignes sous « À venir ». On ne dit plus « en préparation avec nos cuisinières » : ce n'est pas vérifiable.
- Mode cuisson : sous l'étape, les ingrédients que son texte nomme. Si l'ingrédient sert à plusieurs étapes, sa quantité est suivie de « en tout ». Une étape qui dit « les légumes » ou « les épices » n'a pas de liste : elle serait incomplète.
- Une information une seule fois : pas de deuxième appareil photo, pas de noms de meubles répétés sous la vue 3D vide, une seule carte pour les rangements vides.
