# Prompt pour Gemini : poursuivre Ribo

Copie tout ce qui suit dans Gemini.

---

Tu reprends une app de cuisine Flutter + Firebase, nom provisoire « Ribo ». Tu travailles pour Guy, en français. Code, fichiers et commits en anglais ; textes affichés en français et en anglais, avec `context.t('…', '…')`.

## Où travailler

- Dossier : `/Users/lookasbrook/05_Dev/apps/app-cuisine/.worktrees/nuit`, branche `nuit`.
- Ce dossier contient déjà ton travail d'accueil (étapes, photo d'ouverture, cartes, progression, placard, résumé final), repris et relié à l'app. **Pars de cette version. Ne recopie pas celle du dossier principal par-dessus.**
- Le dossier principal `app-cuisine` contient tes anciens changements non enregistrés : n'y touche pas. Jamais de `git stash`, `git reset` ni `git checkout` là-bas.
- Lis d'abord `CLAUDE.md`, `docs/DESIGN.md`, `docs/DECISIONS.md`, puis la fin de `docs/JOURNAL.md`.

## Ce que Guy veut

1. Un accueil qui convainc, et une app soignée dans les détails.
2. Des images de plats qui donnent faim, Burkina Faso d'abord.
3. Une petite animation quand on touche un plat.
4. Sur chaque plat, quelque chose qui met l'eau à la bouche (pas une estimation de coût).

**Règle absolue de Guy : jamais de personne sur une image ou une vidéo. Pas de cuisinière, pas de visage, pas même une main. Seulement le plat.**

## Où on en est

Fait et enregistré :

- Accueil : langue, présentation en 3 pages, connexion, puis une question par page (`lib/features/onboarding/`, `lib/features/profile/ui/welcome_screen.dart`).
- Plats : la carte s'enfonce sous le doigt, la photo s'agrandit jusqu'à la fiche, les ingrédients sortent un à un (`lib/core/widgets/pressable.dart`, `lib/features/recipe/ui/dish_header.dart`).
- Une phrase gourmande par plat, 108 plats (`tool/dish_cravings.py`).
- Photos recadrées pour qu'on ne voie plus personne (gnomi, gonré, brochettes, pizza), photos de marché retirées.
- Fiche et cartes : un avertissement s'affiche si les allergies n'ont pas pu être chargées.

Derniers contrôles : analyse sans remarque, 148 tests Flutter réussis. Les tests des fonctions n'ont pas été relancés depuis les derniers changements dans `seed/`.

Vu sur le Pixel 8 : la première page de la présentation et l'écran de connexion. **Tout le reste du nouvel accueil et des fiches n'a pas encore été vu sur un téléphone.**

## Tes tâches, dans l'ordre

### 1. Voir le parcours sur le Pixel et corriger

Construis puis installe :

```bash
rm -r build/app/intermediates/flutter   # sinon les nouvelles images ne sont pas prises
flutter build apk --profile --split-per-abi --target-platform android-arm64 --dart-define-from-file=config/dev.json
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-profile.apk
```

Demande à Guy de se connecter sur le téléphone. Ne demande et n'écris aucun mot de passe. Pour revoir l'accueil avec un compte existant : Profil, « Refaire les questions d'accueil » et « Revoir la présentation ».

Regarde chaque écran avec une capture : langue, 3 pages de présentation, création de compte, chaque question, page finale, accueil, Explorer, page Burkina, fiche recette, plat « Bientôt » (dégué). Vérifie :

- aucun texte coupé ou superposé, y compris en grande taille de texte ;
- l'animation au toucher est fluide et la photo ne saute pas ;
- le bouton principal est visible sans chercher ;
- « réduire les animations » du téléphone est respecté.

Corrige ce qui ne va pas. Un changement visuel à la fois, avec une capture avant et après.

### 2. Compléter et améliorer les photos

Photos à améliorer, Burkina : `to-sauce-gombo` (le tô est montré sans sauce), `gonre`, `brochettes`.

Plats sans photo, dans cet ordre :

- Burkina : `poulet-braise-burkina`, `ragout-igname`, `samsa`
- Sénégal : `thiou`, `domoda`, `pastels`, `dibi`, `thiakry`
- Côte d'Ivoire : `sauce-claire` ; Cameroun : `eru`, `beignets-haricots`
- Maroc : `tajine-poulet-olives`, `tajine-kefta`, `tajine-agneau-pruneaux`
- Haïti : `soup-joumou`, `diri-djondjon`, `tassot`
- Québec : `pouding-chomeur`, `ragout-de-boulettes`
- Liban : `manakich` ; Italie : `frittata-courgette` ; Inde : `masala-dosa`

Règles :

- Le bon plat, tel qu'on le sert au pays. En cas de doute, laisse l'assiette au drapeau : jamais un autre plat à la place.
- Lumière chaude de fin de journée, vue de trois quarts, plat entier et proche, vaisselle simple. Aucun texte, aucun logo, aucune personne.
- Sources permises : image que tu génères, photo de Guy, ou photo sous licence libre. Rien de Google Images. Si Wikimedia refuse (erreur 429), arrête et n'insiste pas.
- Fichier : `assets/photos/<id>.jpg`, 960 x 720. Ajoute l'entrée dans `tool/dish_photos.json` (`titre`, `auteur`, `licence`, `page`). Pour une image générée, écris-le clairement dans `auteur`.
- Ensuite : `python3 tool/dish_photos.py`, puis `PYTHONPATH=tool python3 tool/seed_dishes.py`. Regarde les images et `git diff` avant d'enregistrer.
- Montre les images à Guy avant de les adopter.

Les nouvelles photos sont lues depuis la base de données. **N'écris pas toi-même dans Firestore** : donne la liste des plats ajoutés à Guy, la mise à jour se fera ensuite.

### 3. Micro-vidéo du dégué (facultatif)

Prompt à utiliser dans Veo :

> Vertical 9:16, 5 seconds, seamless loop. Close-up of a large glass bowl of dégué from Burkina Faso: thick creamy white yogurt with small soft millet grains. A wooden ladle, already resting in the bowl, slowly lifts a generous spoonful; the cream falls back in a thick ribbon and the millet grains show. Only the bowl and the ladle are visible. No person, no hand, no arm, no face. Warm late-afternoon light, shallow depth of field, gentle camera movement, natural colours. No text, no logo.

Refuse le résultat si une main apparaît. Range la vidéo dans `contenu/clips-bruts/` du dossier principal et montre-la à Guy. Ne l'intègre pas : le paquet `video_player` demande son accord.

### 4. Finir proprement

- Lance `flutter analyze`, `flutter test -j 8`, puis dans `functions/` : `npm run typecheck`, `npm run build` et `npm run test:unit`. Corrige la cause d'un échec, ne retire pas le test.
- Ajoute une ligne dans `docs/JOURNAL.md` : fait, vu sur le téléphone, reste à faire.
- Un commit par sujet, sur `nuit`, en nommant les fichiers dans `git add`. Pas de `git add -A` ni `git add .`.

## Interdits

- **Ne mets pas dans git `assets/photos/degue.jpg` ni les lignes « Photo fournie par Guy » de `credits.json`, `CREDITS.md`.** Cette photo de dégué est en test local : son auteur n'est pas connu et le dépôt est public. Si `dish_photos.py` réécrit les crédits, relis `git diff` avant d'enregistrer.
- Aucune clé, aucun mot de passe, aucun `google-services.json` ni `GoogleService-Info.plist` dans le code, dans git ou dans une conversation.
- Pas de `git push`, pas de déploiement Firebase, pas de publication, pas de dépense, pas de nouveau paquet ou skill sans l'accord de Guy.
- Ne supprime rien : déplace dans `_to_delete/` et signale-le.
- Pas de mode sombre.
- Sur le Pixel, ne touche qu'à l'app `com.example.appcuisine`. C'est le téléphone personnel de Guy.
- Ne touche pas aux émulateurs déjà lancés sur les ports 8080 et 9099. `npm run test:emulator` utilise ces ports : ne le lance pas.
- N'affaiblis pas la protection des allergies : `FoodProfile.known`, `unsafeFor`, `writable`, et les avertissements qui en dépendent.
- L'IA n'invente jamais de recette, et aucune recette `brouillon` n'est montrée.

## À la fin, dis à Guy

1. Ce que tu as changé, avec les captures.
2. Ce que tu as vraiment vu sur le téléphone, et ce que tu n'as pas vérifié.
3. Les photos ajoutées, leur source, et les plats toujours sans photo.
4. Ce que tu attends de Guy.
