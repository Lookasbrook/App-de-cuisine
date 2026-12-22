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
| line | `#DDE4DF` | bordures décoratives, séparateurs |
| control | `#76847E` | contours qui portent un état (cases à cocher, « pas encore à toi ») : 3:1 ou plus sur tous les fonds |
| ground / card | `#F4F6F3` / blanc | fond d'écran / cartes |

Règle : le rouge ne sert jamais à dire « il manque quelque chose ». Un manque, c'est de la mangue ; le rouge, c'est une erreur ou un produit périmé.

Couleurs des zones (`ZoneLook`) : frigo bleu, congélateur indigo, garde-manger sable, épices terre cuite. Elles reviennent partout où une zone apparaît (accueil, Ma cuisine, vue 3D, liste à cocher).

### Mode sombre

L'app suit le réglage du téléphone (`ThemeMode.system`) ; il n'y a pas d'interrupteur dans l'app. `Palette` est une `ThemeExtension` avec deux jeux de valeurs, `Palette.light` et `Palette.dark` ; un widget lit toujours `context.palette.x`, jamais une couleur fixe.

| Nom | Sombre | Note |
| --- | --- | --- |
| ground / card / sunken | `#0E1412` / `#161E1B` / `#1E2723` | trois niveaux d'élévation, pas un simple négatif |
| ink / muted | `#E6ECE8` / `#A4B2AB` | blanc cassé, jamais blanc pur |
| leaf / onLeaf | `#7FC8A6` / `#0B2A1F` | vert désaturé, texte foncé dessus |
| hero / onHero | `#173A2D` / `#EFF5F1` | bandeau de l'accueil et barre du minuteur |
| mango / onMango | `#F0A030` / `#17211D` | inchangée : texte foncé dessus dans les deux modes |
| chili | `#FF8F80` | plus clair pour garder le contraste |

Toutes les paires texte et fond dépassent 4,5:1 dans les deux modes (la plus basse : `muted` sur `card` en sombre, 6,7:1) ; `control` sur `card` fait 5,2:1. Le bouton Apple passe en blanc sur fond sombre.

## Images

- Chaque recette et chaque cuisine peut avoir une `photo` : un fichier de l'app (`assets/photos/…`) ou une image `https`. Rien d'autre n'est accepté, ni par le serveur (`parsePhoto`) ni par les règles Firestore.
- `DishPhoto` (`ui.dart`) affiche la photo ; si elle manque ou ne charge pas, un fond dégradé feuille-mangue avec une icône la remplace. Jamais d'image cassée.
- Où : en tête des cartes de plats (16:9 pour le plus faisable, 21:9 pour les autres), en tête de la fiche (16:10, pour garder les ingrédients visibles), sur les cartes de cuisine (21:9, un marché).
- Les photos de démo viennent de Wikimedia Commons, sous licence libre ; auteur et licence dans `assets/photos/CREDITS.md`. Chaque photo est regardée avant d'être ajoutée, et elle montre le plat annoncé (un yassa au poulet, pas au mouton). Avant la sortie, chaque cuisine pourra les remplacer par les photos de sa cuisinière.

## Vue 3D de la cuisine

- Ma cuisine s'ouvre sur la pièce en perspective (`kitchen_scene.dart`) ; la liste reste à un toucher (« Vue 3D / Liste »).
- Dessinée en Flutter seul : une petite projection 3D sur un `CustomPaint`, sans paquet. Un meuble par zone : frigo, congélateur, garde-manger, étagère à épices. Un comptoir neutre et une fenêtre servent seulement à faire « cuisine ».
- Chaque meuble porte une étiquette (nom, nombre) et une pastille rouge pour les produits à utiliser vite. Les étiquettes s'écartent seules pour ne jamais se couvrir.
- Glisser tourne la pièce ; toucher un meuble ouvre son contenu dans une feuille du bas, triée par date.
- Accessibilité : chaque meuble est un bouton pour le lecteur d'écran (« Frigo : 5 ingrédients, 4 à utiliser vite »). L'entrée animée (900 ms) est supprimée si le téléphone demande moins d'animations.

## Typographie

- Titres : **Bricolage Grotesque** (600, 700, 800).
- Texte : **DM Sans** (400 à 700).
- Les deux polices sont sous licence OFL et embarquées dans `assets/fonts/` avec leur licence. Aucun téléchargement au lancement.
- Texte courant : 16 px minimum. Une étape en mode cuisine fait 26 px.

## Formes et espacements

- Cartes : rayon 16, bordure `line`, pas d'ombre.
- Boutons : hauteur 54, rayon 14.
- Feuilles du bas : rayon 24.
- Marges d'écran : 16 à 20 px. Grille de 4 px.

## Blocs réutilisables (`ui.dart`)

- `SectionTitle` : titre de section avec action à droite.
- `MetaPill` (neutral, good, urgent, alert) : temps, niveau, péremption, statut.
- `BottomAction` : barre blanche fixée en bas, pour l'action principale de l'écran.
- `IconBadge` : pastille d'icône colorée.
- `DishPhoto` : photo de plat ou de cuisine, avec fond de remplacement.
- `MessageView` (`async_view.dart`) : tous les états vides et d'erreur.

## Règles

1. Une action principale par écran, en `BottomAction` quand la page défile.
2. Chaque écran garde ses trois états : chargement, vide, erreur.
3. Les dates s'écrivent comme on les dit : « demain », « 30 déc. », jamais « 2026-12-30 ».
4. Les libellés du catalogue commencent par une majuscule à l'affichage (`capitalize`).
5. Le texte agrandi (réglage du téléphone) doit grossir, jamais rétrécir : pas de `FittedBox` sur un libellé. Les icônes qui portent un sens grossissent avec lui (`context.iconSize`, `ScaledIcons`). Testé à 130 % et 200 % (`test/app/large_text_test.dart`).
6. Mouvement rare et court : le changement d'étape du mode cuisine (220 ms) et l'arrivée de la vue 3D (900 ms) ; rien ne bouge si le téléphone demande moins d'animations.
7. Retour tactile seulement sur les moments forts : étape suivante, plat terminé, minuteur sonné.
8. Le bouton Apple est noir avec le logo Apple, de la même taille que les autres : un bouton Apple personnalisé doit se reconnaître au premier coup d'œil (App Review le contrôle).
9. Une couleur se lit dans `context.palette`, jamais dans une constante : sinon elle ne passe pas en mode sombre.
10. Les tests de widgets tournent à la taille d'un téléphone (412 × 915, `test/flutter_test_config.dart`) : un débordement fait échouer le test.
