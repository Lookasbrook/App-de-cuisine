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

Couleurs des zones (`ZoneLook`) : frigo bleu, congélateur indigo, garde-manger sable, épices terre cuite. Elles reviennent partout où une zone apparaît (accueil, Ma cuisine, liste à cocher).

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
- `MessageView` (`async_view.dart`) : tous les états vides et d'erreur.

## Règles

1. Une action principale par écran, en `BottomAction` quand la page défile.
2. Chaque écran garde ses trois états : chargement, vide, erreur.
3. Les dates s'écrivent comme on les dit : « demain », « 30 déc. », jamais « 2026-12-30 ».
4. Les libellés du catalogue commencent par une majuscule à l'affichage (`capitalize`).
5. Le texte agrandi (réglage du téléphone) doit grossir, jamais rétrécir : pas de `FittedBox` sur un libellé. Les icônes qui portent un sens grossissent avec lui (`context.iconSize`, `ScaledIcons`). Testé à 130 % et 200 % (`test/app/large_text_test.dart`).
6. Mouvement rare et court : seul le changement d'étape du mode cuisine est animé (220 ms), et rien ne bouge si le téléphone demande moins d'animations.
7. Retour tactile seulement sur les moments forts : étape suivante, plat terminé, minuteur sonné.
8. Le bouton Apple est noir avec le logo Apple, de la même taille que les autres : un bouton Apple personnalisé doit se reconnaître au premier coup d'œil (App Review le contrôle).
9. Les tests de widgets tournent à la taille d'un téléphone (412 × 915, `test/flutter_test_config.dart`) : un débordement fait échouer le test.
