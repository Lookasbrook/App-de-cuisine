# Critique du design selon les recommandations d'Apple (21 déc. 2026)

Faite avec le skill `apple-design` (pages HIG d'Apple, recopiées le 21 déc.), sur captures de l'émulateur Android, avec le texte à 100 %, 130 % et 200 %. Contrastes calculés à partir des couleurs du code, pas estimés sur image.

## Résumé

Note avant correction : **bonne, à corriger**. Idée de l'app : « trois plats faisables avec ce que tu as, validés par une vraie cuisinière ». Ce qu'on retient : le bloc vert de l'accueil avec son bouton mangue, et les couleurs des zones (frigo, congélateur, garde-manger, épices). Ce n'est pas un des trois looks « générés » du moment.

## Corrigé

| Gravité | Problème | Règle | Correction |
| --- | --- | --- | --- |
| Critique | Bouton « Continuer avec Apple » en texte seul, sans logo | `sign-in-with-apple.md › Creating a custom Sign in with Apple button` : il doit se reconnaître immédiatement ; App Review le contrôle | Bouton noir, logo Apple, même taille que les autres |
| Critique | Libellés des zones de l'accueil rétrécis par `FittedBox` quand le texte est agrandi | `typography.md › Supporting Dynamic Type` : limiter la troncature ; le texte doit grossir | Tuiles souples, une colonne au-delà de 150 % ; test à 130 % et 200 % |
| Haute | Contour des cases à cocher #9AA8A1 sur blanc : 2,47:1 ; cercle « pas encore à toi » #B9C4BE : 1,79:1 (minimum 3:1 pour un élément qui porte un état) | `accessibility.md › Vision`, `color.md` | `Palette.control` #76847E : 3,91:1 sur blanc, 3,33:1 sur le vert pâle d'une ligne cochée |
| Moyenne | Icônes fixes à côté d'un texte agrandi (pastilles, lignes des plats, boutons) | `typography.md › Supporting Dynamic Type` : agrandir les icônes qui portent un sens | `context.iconSize()` et `ScaledIcons` sur toute l'app |
| Moyenne | Boutons sur deux lignes collés à leur bordure à 200 % | jugement | Marge verticale de 14 dans le thème |
| Moyenne | Pastille « À utiliser vite : citron, … » coupée | `typography.md` : éviter de tronquer | Pastilles sur 3 lignes au plus |
| Moyenne | Changement d'étape sec en mode cuisine, aucun retour tactile | `motion.md` : mouvement bref, utile, optionnel ; `playing-haptics.md` : haptique courte sur les événements | Fondu de 220 ms, barre d'avancement animée, coupés si « moins d'animations » ; retour tactile à l'étape suivante et à la fin |
| Basse | Titre de connexion avec un mot seul en fin de ligne (« as ») | jugement | « Cuisine avec / ce que tu as » |
| Basse | « Garde- / manger » coupé dans sa tuile | jugement | Nombre en haut, nom dessous sur toute la largeur |

## Contrastes mesurés (tous conformes)

Gris secondaire sur fond 5,72:1 ; texte sur bouton mangue 7,69:1 ; blanc sur vert 7,96:1 ; texte « à utiliser vite » 6,62:1 ; rouge « périmé » 4,70:1 ; textes des zones entre 6,68 et 7,84:1.

## Reste à faire (à décider avec Guy)

- **Mode sombre** (Haute) : `dark-mode.md` demande que l'app soit belle dans les deux apparences. Aujourd'hui elle reste claire la nuit. Il faut faire passer les couleurs `Palette` par le thème : un chantier d'environ une demi-journée.
- **Garder l'écran allumé en mode cuisine** (Moyenne, jugement) : en cuisine, l'écran ne doit pas s'éteindre entre deux étapes. Il faut ajouter le paquet `wakelock_plus`, à valider avant de l'ajouter.
- **Bouton Google** : les règles de marque de Google demandent leur logo « G ». À traiter avec le vrai compte Google, à la tâche des comptes.
- **iPhone** : cette critique s'appuie sur Android. L'iPhone reste à vérifier après le redémarrage du Mac.
