# Prompt Gemini : images des 150 ingrédients

Pour Gemini (génération d'images). 150 images seraient longues à demander une par une : chaque demande produit une **planche de 9 ingrédients** (grille 3 × 3). Il y a **17 planches**. Je découpe ensuite chaque planche, je vérifie chaque case et je mets les images dans l'app.

## Comment faire

1. Ouvre une **nouvelle conversation** Gemini avec le modèle d'images. Garde la même conversation pour les 17 planches : le style reste plus régulier.
2. Colle la **planche 1** (le bloc entier, en anglais). Attends l'image.
3. Si elle est bonne, colle la planche suivante. Sinon, redemande-la avec le correctif en bas de ce fichier.
4. Télécharge chaque image en **pleine taille** et nomme-la `planche-01.png`, `planche-02.png`… jusqu'à `planche-17.png`.
5. Mets les 17 fichiers dans `app-cuisine/sources/ingredients/` (je crée le dossier), puis dis-le-moi.

Une planche est bonne si : 9 cases, un seul aliment par case, dans le bon ordre, fond crème uni, aucun texte. Si une case est ratée, ne refais pas toute la série : dis-moi laquelle, je la redemanderai seule.

## Planche 01

Cases : 1. Oignon, 2. Oignon vert, 3. Échalote, 4. Ail, 5. Gingembre, 6. Carotte, 7. Pomme de terre, 8. Patate douce, 9. Navet

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Onion: fresh onion
2. Green onion: a bunch of green onions
3. Shallot: fresh shallot
4. Garlic: fresh garlic
5. Ginger: fresh ginger
6. Carrot: fresh carrot
7. Potato: fresh potato
8. Sweet potato: fresh sweet potato
9. Turnip: fresh turnip
```

## Planche 02

Cases : 1. Chou vert, 2. Chou-fleur, 3. Brocoli, 4. Poivron rouge, 5. Poivron vert, 6. Tomate, 7. Concombre, 8. Courgette, 9. Aubergine

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Green cabbage: fresh green cabbage
2. Cauliflower: fresh cauliflower
3. Broccoli: fresh broccoli
4. Red bell pepper: fresh red bell pepper
5. Green bell pepper: fresh green bell pepper
6. Tomato: fresh tomato
7. Cucumber: fresh cucumber
8. Zucchini: fresh zucchini
9. Eggplant: fresh eggplant
```

## Planche 03

Cases : 1. Épinard, 2. Laitue, 3. Céleri, 4. Poireau, 5. Champignon, 6. Maïs en grains, 7. Maïs en crème, 8. Petits pois, 9. Haricots verts

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Spinach: fresh spinach leaves
2. Lettuce: a head of green leaf lettuce
3. Celery: fresh celery
4. Leek: fresh leek
5. Mushroom: white button mushrooms
6. Corn kernels: yellow corn kernels in a small white bowl
7. Creamed corn: creamed corn in a small white bowl
8. Green peas: green peas in a small white bowl
9. Green beans: fresh green beans
```

## Planche 04

Cases : 1. Courge musquée, 2. Avocat, 3. Piment frais, 4. Gombo, 5. Manioc, 6. Igname, 7. Banane plantain, 8. Aubergine africaine, 9. Feuilles de manioc

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Butternut squash: fresh butternut squash
2. Avocado: fresh avocado
3. Fresh chili pepper: fresh red and green chili peppers
4. Okra: fresh green okra pods
5. Cassava: a whole cassava root, brown bark, one cut end showing white flesh
6. Yam: a large yam tuber, one cut end showing white flesh
7. Plantain: two green-yellow plantains
8. African eggplant: small round African eggplants (garden egg), green-white and orange
9. Cassava leaves: fresh green cassava leaves (palmate)
```

## Planche 05

Cases : 1. Feuilles d'oseille, 2. Citron, 3. Lime, 4. Orange, 5. Pomme, 6. Banane, 7. Mangue, 8. Ananas, 9. Fraise

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Sorrel leaves: fresh green sorrel leaves
2. Lemon: fresh lemon
3. Lime: fresh lime
4. Orange: fresh orange
5. Apple: fresh apple
6. Banana: fresh banana
7. Mango: fresh mango
8. Pineapple: fresh pineapple
9. Strawberry: fresh strawberry
```

## Planche 06

Cases : 1. Bleuet, 2. Canneberge, 3. Raisins secs, 4. Tamarin, 5. Persil, 6. Coriandre fraîche, 7. Ciboulette, 8. Basilic, 9. Cuisses de poulet

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Blueberry: fresh blueberries
2. Cranberry: fresh red cranberries
3. Raisins: raisins in a small white bowl
4. Tamarind: tamarind pods, one opened
5. Parsley: fresh parsley
6. Fresh cilantro: a bunch of fresh cilantro
7. Chives: fresh chives
8. Basil: fresh basil
9. Chicken thighs: two raw chicken thighs, skin on
```

## Planche 07

Cases : 1. Poitrine de poulet, 2. Poulet entier, 3. Bœuf haché, 4. Bœuf à ragoût, 5. Porc haché, 6. Filet de porc, 7. Jambon cuit, 8. Jarret de jambon, 9. Lard salé

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Chicken breast: a raw chicken breast
2. Whole chicken: a whole raw chicken
3. Ground beef: raw ground beef
4. Stewing beef: raw beef stew cubes
5. Ground pork: raw ground pork
6. Pork tenderloin: a raw pork tenderloin
7. Cooked ham: sliced cooked ham, folded
8. Ham hock: a smoked ham hock
9. Salt pork: a slab of salt pork, white fat with a pink streak
```

## Planche 08

Cases : 1. Bacon, 2. Saucisse, 3. Agneau à ragoût, 4. Dinde hachée, 5. Filet de poisson blanc, 6. Saumon, 7. Thon en conserve, 8. Sardines en conserve, 9. Crevettes

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Bacon: raw bacon strips
2. Sausage: raw sausages
3. Stewing lamb: raw lamb stew cubes
4. Ground turkey: raw ground turkey
5. White fish fillet: a raw white fish fillet
6. Salmon: a raw salmon fillet
7. Canned tuna: canned tuna flakes in an open plain tin, no label
8. Canned sardines: sardines in an open plain tin, no label
9. Shrimp: raw shrimp, shell on
```

## Planche 09

Cases : 1. Poisson entier, 2. Poisson séché, 3. Crevettes séchées, 4. Yét, 5. Œuf, 6. Lait, 7. Beurre, 8. Margarine, 9. Crème à cuisson

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Whole fish: a whole raw fish (tilapia-like)
2. Dried fish: a dried, smoked whole fish, golden brown
3. Dried shrimp: small dried orange shrimp
4. Yeet (fermented sea snail): yeet, dried fermented sea snail (Senegal), dark brown pieces
5. Egg: one brown egg and one cracked open in half
6. Milk: a glass bottle of milk, no label
7. Butter: a block of butter, one slice cut
8. Margarine: a block of pale yellow margarine
9. Cooking cream: pouring cream in a small glass jug
```

## Planche 10

Cases : 1. Crème sure, 2. Yogourt nature, 3. Cheddar, 4. Fromage en grains, 5. Mozzarella, 6. Parmesan, 7. Lait évaporé, 8. Lait concentré sucré, 9. Tofu

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Sour cream: thick sour cream in a small white bowl
2. Plain yogurt: plain white yogurt in a small white bowl
3. Cheddar: a wedge of orange cheddar
4. Cheese curds: Quebec cheese curds, small squeaky white-yellow chunks
5. Mozzarella: a ball of fresh mozzarella
6. Parmesan: a wedge of parmesan
7. Evaporated milk: evaporated milk poured into a small glass jug, an unlabeled can beside it
8. Sweetened condensed milk: thick sweetened condensed milk in a small white bowl
9. Tofu: a white tofu block
```

## Planche 11

Cases : 1. Boisson de soya, 2. Riz à grain long, 3. Riz brisé, 4. Riz basmati, 5. Pâtes, 6. Couscous, 7. Fonio, 8. Couscous de mil, 9. Farine de blé

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Soy beverage: soy milk in a plain glass with a few soybeans
2. Long-grain rice: uncooked long-grain white rice in a small white bowl
3. Broken rice: uncooked broken rice (short fragments) in a small white bowl
4. Basmati rice: uncooked basmati rice in a small white bowl
5. Pasta: dry penne pasta
6. Couscous: dry fine couscous in a small white bowl
7. Fonio: tiny uncooked fonio grains in a small white bowl
8. Millet couscous: dry millet couscous (tan, rounded granules) in a small white bowl
9. Wheat flour: white wheat flour in a small white bowl
```

## Planche 12

Cases : 1. Semoule de maïs, 2. Fécule de maïs, 3. Flocons d'avoine, 4. Chapelure, 5. Pain, 6. Attiéké, 7. Pâte à tarte, 8. Pois jaunes secs, 9. Lentilles

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Cornmeal: yellow cornmeal in a small white bowl
2. Cornstarch: fine white cornstarch in a small white bowl
3. Rolled oats: rolled oats in a small white bowl
4. Breadcrumbs: golden breadcrumbs in a small white bowl
5. Bread: a crusty bread loaf
6. Attiéké (cassava couscous): attiéké, steamed cassava couscous, white grains in a small white bowl
7. Pie dough: a round of raw pie dough, lightly floured
8. Dried yellow peas: dried yellow split peas in a small white bowl
9. Lentils: dry brown lentils in a small white bowl
```

## Planche 13

Cases : 1. Pois chiches, 2. Haricots rouges, 3. Haricots blancs, 4. Niébé, 5. Arachides, 6. Beurre d'arachide naturel, 7. Tomates en conserve, 8. Concentré de tomate, 9. Lait de coco

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Chickpeas: chickpeas in a small white bowl
2. Red kidney beans: red kidney beans in a small white bowl
3. White beans: white beans in a small white bowl
4. Black-eyed peas: dried black-eyed peas in a small white bowl
5. Peanuts: shelled peanuts
6. Natural peanut butter: natural peanut butter in a small glass jar, no label
7. Canned tomatoes: canned whole tomatoes in an open plain tin, no label
8. Tomato paste: tomato paste in a small white bowl
9. Coconut milk: coconut milk in a small white bowl with half a coconut
```

## Planche 14

Cases : 1. Bouillon de poulet, 2. Bouillon de légumes, 3. Cube de bouillon, 4. Moutarde, 5. Ketchup, 6. Mayonnaise, 7. Sauce soya, 8. Vinaigre blanc, 9. Vinaigre de cidre

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Chicken broth: golden chicken broth in a small white bowl
2. Vegetable broth: clear vegetable broth in a small white bowl with a carrot slice
3. Bouillon cube: two unwrapped bouillon cubes, one crumbled
4. Mustard: yellow mustard in a small white bowl
5. Ketchup: ketchup in a small white bowl
6. Mayonnaise: mayonnaise in a small white bowl
7. Soy sauce: soy sauce in a small glass cruet, no label
8. White vinegar: clear white vinegar in a small glass cruet
9. Cider vinegar: amber cider vinegar in a small glass cruet with an apple slice
```

## Planche 15

Cases : 1. Olives vertes, 2. Huile végétale, 3. Huile d'olive, 4. Huile de palme rouge, 5. Sucre blanc, 6. Cassonade, 7. Sirop d'érable, 8. Miel, 9. Sel

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Green olives: green olives in a small white bowl
2. Vegetable oil: pale yellow vegetable oil in a glass bottle, no label
3. Olive oil: green-gold olive oil in a glass bottle, no label, an olive sprig
4. Red palm oil: deep red-orange palm oil in a small glass jar
5. White sugar: white sugar in a small white bowl
6. Brown sugar: moist brown sugar in a small white bowl
7. Maple syrup: amber maple syrup in a small glass bottle, a maple leaf
8. Honey: honey in a small glass jar with a wooden dipper
9. Salt: coarse salt in a small white bowl
```

## Planche 16

Cases : 1. Poivre noir, 2. Paprika, 3. Cumin, 4. Curcuma, 5. Thym séché, 6. Feuille de laurier, 7. Sarriette séchée, 8. Piment séché, 9. Cannelle

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Black pepper: black peppercorns in a small white bowl
2. Paprika: red paprika powder in a small white bowl
3. Cumin: cumin seeds in a small white bowl
4. Turmeric: turmeric powder and a fresh turmeric root
5. Dried thyme: dried thyme in a small white bowl
6. Bay leaf: three dried bay leaves
7. Dried savory: dried savory leaves in a small white bowl
8. Dried chili: dried red chilies
9. Cinnamon: cinnamon sticks
```

## Planche 17

Cases : 1. Muscade, 2. Clou de girofle, 3. Nététou, 4. Fleurs d'hibiscus séchées, 5. Poudre à pâte, 6. Vanille

```
A sheet of 9 food icons for a cooking app, arranged in an exact 3 by 3 grid of equal square cells, on a single 2048 x 2048 px square canvas.

Style (identical in every cell and on every sheet):
- Realistic, appetizing food photography, but clean and simple like a premium app icon.
- One subject per cell, centered, filling about 70 % of its cell, all subjects at a similar visual size.
- Seen from a 45-degree angle, soft natural light from the top left, one soft contact shadow under the subject.
- Background: one flat, uniform warm off-white color, hex #FAF7F2, the same everywhere, edge to edge. No gradient, no texture, no table, no tablecloth.
- Loose or liquid foods sit in the same small plain white ceramic bowl, glass jar or glass bottle; nothing else around them unless the cell asks for it.
- No text, no letters, no numbers, no labels, no brand logos, no packaging with writing, no hands, no people.
- No grid lines, no borders, no frames between cells. Leave clear empty space around each subject so nothing crosses into a neighbouring cell.

Cells, read left to right, top to bottom:
1. Nutmeg: whole nutmeg, one grated
2. Clove: whole cloves in a small white bowl
3. Netetou (fermented locust beans): netetou (soumbala), dark fermented locust-bean balls
4. Dried hibiscus flowers: dried deep-red hibiscus flowers (bissap)
5. Baking powder: baking powder in a small white bowl with a measuring spoon
6. Vanilla: two vanilla pods
The remaining 3 cells stay empty: only the #FAF7F2 background.
```

## Si une planche est ratée

Colle ce correctif dans la même conversation, en précisant le numéro de la case :

```
Redo this exact sheet. Keep the 3 by 3 grid, the same order, the same style and the flat #FAF7F2 background. Fix: cell N should show <ce qui manque>. No text anywhere.
```

## Une seule case à refaire

```
One single food icon on a 1024 x 1024 px square canvas, same style as the previous sheets: realistic and clean, centered, 45-degree angle, soft light from the top left, one soft contact shadow, flat uniform #FAF7F2 background, no text, no logo. Subject: <nom anglais et description de la planche>.
```
