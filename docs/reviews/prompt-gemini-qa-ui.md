Tu es à la fois testeur QA senior, designer produit mobile (iOS et Android) et spécialiste de la rétention. Fais une revue critique, franche et concrète de l'app ci-dessous. Ne me flatte pas : je veux les problèmes, classés par gravité, avec une correction précise pour chacun.

## L'app

Nom de travail : app-cuisine. Application Flutter (iPhone, Android, web) avec Firebase. L'utilisateur coche ou photographie ce qu'il a, choisit une cuisine du monde (Québec, Sénégal pour l'instant), et reçoit 3 plats faisables avec ce qu'il a, chacun tiré d'une recette validée par une vraie cuisinière. Lancement au Québec (Montréal), en français.

Règles du produit, à respecter dans tes propositions :
- L'IA n'invente jamais de recette ; seules les recettes validées par une cuisinière sont montrées.
- Rien n'entre dans la cuisine numérique sans confirmation de l'utilisateur.
- Chaque écran a un état de chargement, un état vide et un état d'erreur.

Parcours : connexion → accueil → « Trouver un plat » → choix de la cuisine → 3 plats (le plus faisable d'abord, avec ce qui manque) → fiche recette (portions, « tu l'as » / « à acheter ») → mode cuisine pas à pas avec minuteurs → fin. À côté : « Ma cuisine » (frigo, congélateur, garde-manger, épices, avec dates de péremption), la liste à cocher, la photo des ingrédients, l'assistant d'installation, « Signaler une erreur », « Ajoute les recettes de ton pays ».

## Ce qui vient d'être fait (à critiquer aussi)

1. Mode sombre qui suit le téléphone.
2. Photos libres (Wikimedia Commons) sur les cartes de plats, la fiche recette et le choix de la cuisine, avec un fond dessiné quand la photo manque.
3. « Ma cuisine » en vue 3D : une pièce en perspective dessinée en Flutter (CustomPaint, sans paquet), un meuble par zone avec le nombre d'ingrédients et une pastille rouge « à utiliser vite » ; glisser pour tourner, toucher un meuble pour l'ouvrir ; la liste reste accessible.

## Ce que je te fournis

- Les captures d'écran : dossier `docs/reviews/captures-20261221/` (les noms disent l'écran et le mode, clair ou sombre). Certaines captures en clair datent d'avant l'ajout des photos.
- Le code de l'interface : `lib/` (thème dans `lib/app/theme.dart`, blocs communs dans `lib/core/widgets/ui.dart`, vue 3D dans `lib/features/kitchen/ui/kitchen_scene.dart`).
- Le système visuel : `docs/DESIGN.md`. Le journal des décisions : `docs/JOURNAL.md`.

## Ce que j'attends, dans cet ordre

### 1. QA
Les bugs et incohérences que tu vois dans les captures et le code : textes coupés, chevauchements, contrastes faibles, tailles de toucher sous 44 pt, états vides ou d'erreur manquants, libellés incohérents, fautes de français, dates ou quantités mal écrites (par exemple « 1000 g » au lieu de « 1 kg »). Pour chacun : écran, gravité (critique, haute, moyenne, basse), correction.

### 2. Critique de l'interface
- Première impression en 3 phrases : ce que l'app dit d'elle-même, ce qu'on regarde en premier, un mot pour la décrire.
- Est-ce que ça fait premium et chaleureux, ou générique ? Qu'est-ce qui ressemble à un modèle d'IA par défaut ?
- Hiérarchie, typographie, couleurs, espacements, cohérence d'un écran à l'autre.
- Les 5 changements visuels qui auraient le plus d'effet, du plus important au moins important.

### 3. Plus d'images
Je veux beaucoup plus d'images. Par exemple, dans la liste à cocher et dans Ma cuisine, montrer une image d'œuf à côté de « Œuf » plutôt que le mot seul. Propose :
- où les images ont le plus d'effet (liste à cocher, Ma cuisine, fiche recette, étapes du mode cuisine, accueil, choix de la cuisine) ;
- quel style pour 150 ingrédients : photos détourées, illustrations, icônes, ou emojis ; avantages et défauts de chacun (cohérence, poids de l'app, licence, coût de production, lisibilité à petite taille) ;
- d'où les tirer légalement et à quel coût, ou comment les produire de façon cohérente ;
- comment garder l'app légère et rapide avec autant d'images.

### 4. Améliorer la cuisine 3D
À partir des captures 08, 09 et 10 et du code `kitchen_scene.dart` : qu'est-ce qui la rendrait plus belle, plus vivante et plus utile ? Par exemple, voir les ingrédients dans les meubles (porte du frigo qui s'ouvre, aliments sur les étagères), ajouter les appareils de l'utilisateur, une meilleure lumière ou de meilleures matières, des animations. Reste réaliste : du Flutter seul, ou indique clairement quand un paquet (moteur 3D, Rive, Lottie) vaudrait la peine, et à quel prix en poids et en performance.

### 5. Rendre l'app plus addictive, sainement
Comment donner envie de revenir chaque jour, sans manipulation : pas de faux compte à rebours, pas de culpabilisation, pas de notifications abusives. Pense aux habitudes réelles des gens : « qu'est-ce qu'on mange ce soir ? », les restes à finir, la péremption, la fierté d'avoir cuisiné, découvrir une cuisine, la famille. Propose 8 à 10 idées classées par effet attendu et par effort, chacune avec la boucle de retour (déclencheur → action → récompense → investissement) et la façon de mesurer si elle marche (événement Analytics à suivre).

### 6. Mode sombre
Je n'aime pas le mode sombre actuel. Dis si l'app doit en avoir un (cuisine, mains occupées, lumière du soir), et si oui, ce qui ne va pas dans celui-ci et comment le rendre agréable ; si non, comment le retirer proprement.

### 7. Version anglaise
L'app doit aussi exister en anglais. La langue est choisie par l'utilisateur à l'onboarding (au premier lancement), puis modifiable dans les réglages. Propose :
- l'écran de choix de la langue : où il se place dans le parcours, ce qu'il montre, la langue par défaut (celle du téléphone ?) ;
- la façon de le faire en Flutter (fichiers ARB et `flutter_localizations`/`intl`, ou autre), y compris pour les textes qui viennent de Firestore : noms d'ingrédients, recettes, étapes, cuisines ;
- ce qui change pour les recettes validées par les cuisinières (qui traduit, qui valide la traduction) ;
- les pièges : longueur des textes anglais dans les boutons, unités (g/ml contre cups, °C contre °F), formats de date.

## Format de ta réponse

En français. Des titres pour chaque partie ci-dessus, des tableaux quand il y a plusieurs éléments à comparer. Pour chaque proposition : quoi, pourquoi, et la correction concrète (couleur en hexadécimal, taille en pt, widget Flutter à utiliser, texte exact). Termine par un plan en 3 étapes : ce que je fais cette semaine, ce mois-ci, et plus tard.
