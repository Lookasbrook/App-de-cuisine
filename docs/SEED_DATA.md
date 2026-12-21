# Données de départ

Source unique : les fichiers JSON de `seed/`. Ce document en est la version lisible ; en cas d'écart, le JSON fait foi et `functions/test/seed.test.ts` vérifie sa cohérence.

## Statut des recettes

**Aucune des 5 recettes n'a été validée par une vraie cuisinière.** Elles ont été rédigées par Claude pour tester l'app. Dans l'émulateur, elles sont chargées en `validee` sous le nom « Fiche de démonstration ». Ailleurs, le script de chargement les force en `brouillon`, sans `validee_par` : une personne ressource doit les relire et les valider.

Les 2 cuisines sont le Québec et le Sénégal. C'est une hypothèse de travail (voir DECISIONS.md). Hors émulateur, une cuisine est chargée `actif: false` et sans personne ressource.

## Unités permises

`g`, `ml`, `unite`, `c_a_soupe` (15 ml), `c_a_the` (5 ml), `pincee`. L'eau n'est pas un ingrédient : elle apparaît seulement dans les étapes.

## Appareils (catalogue)

| Id | Nom | Type | Fonctions de cuisson |
| --- | --- | --- | --- |
| `four` | Four | cuisson | cuire_four |
| `plaque` | Plaque de cuisson | cuisson | cuire_plaque, mijoter |
| `micro_ondes` | Micro-ondes | cuisson | rechauffer |
| `air_fryer` | Air fryer | cuisson | frire_air |
| `mijoteuse` | Mijoteuse | cuisson | mijoter |
| `autocuiseur` | Autocuiseur | cuisson | mijoter, cuire_pression |
| `riz_cuiseur` | Riz-cuiseur | cuisson | cuire_riz |
| `mixeur` | Mixeur | preparation | mixer |
| `robot` | Robot culinaire | preparation | mixer, hacher |
| `grille_pain` | Grille-pain | cuisson | griller |

## Recettes

### Pâté chinois (`pate-chinois`, quebec)

4 portions, 60 min, facile. Fonctions requises : cuire_plaque, cuire_four.

Ingrédients : Pomme de terre 1000 g ; Bœuf haché 500 g ; Oignon 1 unite ; Maïs en crème 400 ml ; Maïs en grains 200 g ; Lait 125 ml ; Beurre 30 g ; Sel 1 c_a_the ; Poivre noir 1 pincee ; Paprika 1 pincee (optionnel).

1. Épluche les pommes de terre et coupe-les en morceaux. Fais-les bouillir dans l'eau salée jusqu'à ce qu'une fourchette les traverse. *(minuteur : 20 min)*
2. Pendant ce temps, hache l'oignon et fais-le revenir à feu moyen. Ajoute le bœuf haché et cuis-le jusqu'à ce qu'il ne reste plus de rose (71 °C au centre). Sale et poivre. *(minuteur : 10 min)*
3. Égoutte les pommes de terre et écrase-les avec le lait et le beurre.
4. Dans un plat allant au four, étale la viande, puis le maïs en crème et le maïs en grains, puis la purée. Saupoudre de paprika si tu en as.
5. Fais cuire au four à 190 °C (375 °F) jusqu'à ce que le dessus soit doré. *(minuteur : 30 min)*

### Soupe aux pois (`soupe-aux-pois`, quebec)

6 portions, 150 min, facile. Fonctions requises : mijoter.

Ingrédients : Pois jaunes secs 450 g ; Jarret de jambon 1 unite ; Oignon 1 unite ; Carotte 2 unite ; Céleri 2 unite ; Feuille de laurier 2 unite ; Sarriette séchée 1 c_a_the ; Sel 1 pincee (optionnel).

1. La veille, couvre les pois d'eau froide et laisse-les tremper toute la nuit. Le temps indiqué ne compte pas ce trempage.
2. Égoutte et rince les pois. Hache l'oignon, les carottes et le céleri.
3. Mets tout dans une grande casserole avec 2,5 litres d'eau, le jarret, le laurier et la sarriette. Porte à ébullition et retire l'écume.
4. Couvre à moitié et laisse mijoter à feu doux jusqu'à ce que les pois se défassent. Remue de temps en temps. *(minuteur : 120 min)*
5. Retire le laurier et l'os. Effiloche la viande et remets-la dans la soupe. Goûte avant de saler : le jambon l'est déjà.

### Crêpes au sirop d’érable (`crepes`, quebec)

4 portions, 30 min, facile. Fonctions requises : cuire_plaque.

Ingrédients : Farine de blé 250 g ; Œuf 3 unite ; Lait 500 ml ; Beurre 30 g ; Sel 1 pincee ; Sirop d'érable 60 ml (optionnel).

1. Mélange la farine et le sel dans un bol. Ajoute les œufs, puis le lait petit à petit en fouettant pour éviter les grumeaux.
2. Fais fondre la moitié du beurre et incorpore-le à la pâte. Laisse reposer. *(minuteur : 10 min)*
3. Fais chauffer une poêle à feu moyen avec un peu de beurre. Verse une louche de pâte et étale-la.
4. Retourne la crêpe quand les bords se décollent, puis cuis l'autre côté. Recommence avec le reste de la pâte. *(minuteur : 1 min)*
5. Sers avec le sirop d'érable.

### Yassa au poulet (`yassa-poulet`, senegal)

4 portions, 100 min, moyen. Fonctions requises : cuire_plaque, mijoter.

Ingrédients : Cuisses de poulet 1000 g ; Oignon 5 unite ; Citron 3 unite ; Moutarde 2 c_a_soupe ; Ail 4 unite ; Huile végétale 4 c_a_soupe ; Cube de bouillon 1 unite ; Riz à grain long 400 g ; Poivre noir 1 pincee ; Sel 1 c_a_the ; Olives vertes 60 g (optionnel) ; Piment frais 1 unite (optionnel).

1. Émince les oignons et hache l'ail. Mélange-les avec le jus des citrons, la moutarde, la moitié de l'huile, le sel et le poivre.
2. Enrobe le poulet de cette marinade et laisse-le au frigo. *(minuteur : 30 min)*
3. Sors le poulet de la marinade, garde les oignons. Fais dorer le poulet de tous les côtés dans le reste de l'huile, puis réserve-le. *(minuteur : 15 min)*
4. Dans la même marmite, fais fondre les oignons avec leur marinade à feu moyen, en remuant souvent. La marinade doit bouillir. *(minuteur : 20 min)*
5. Remets le poulet, ajoute le cube de bouillon, un verre d'eau et le piment entier. Couvre et laisse mijoter jusqu'à ce que le poulet soit cuit (74 °C au centre). *(minuteur : 25 min)*
6. Pendant ce temps, cuis le riz. Ajoute les olives au poulet en fin de cuisson et sers sur le riz.

### Mafé au bœuf (`mafe-boeuf`, senegal)

4 portions, 120 min, moyen. Fonctions requises : cuire_plaque, mijoter.

Ingrédients : Bœuf à ragoût 700 g ; Beurre d'arachide naturel 200 g ; Concentré de tomate 4 c_a_soupe ; Oignon 2 unite ; Ail 3 unite ; Carotte 3 unite ; Pomme de terre 3 unite ; Chou vert 300 g ; Huile végétale 3 c_a_soupe ; Sel 1 c_a_the ; Riz à grain long 400 g ; Piment frais 1 unite (optionnel).

1. Hache les oignons et l'ail. Coupe les carottes, les pommes de terre et le chou en gros morceaux.
2. Fais dorer la viande dans l'huile à feu vif, puis ajoute les oignons et l'ail. *(minuteur : 10 min)*
3. Ajoute le concentré de tomate et remue sans arrêt pour qu'il ne brûle pas. *(minuteur : 5 min)*
4. Délaye le beurre d'arachide dans un peu d'eau chaude. Verse-le dans la marmite avec 1,5 litre d'eau et le sel. Couvre et laisse mijoter à feu doux, en remuant le fond. *(minuteur : 45 min)*
5. Ajoute les légumes et le piment entier. Laisse mijoter jusqu'à ce que la viande soit tendre et que l'huile remonte à la surface. *(minuteur : 35 min)*
6. Pendant ce temps, cuis le riz. Sers la sauce sur le riz.

## Ingrédients

150 ingrédients : 130 en supermarché, 20 en épicerie spécialisée.

Un substitut se lit dans un seul sens : la ligne de l'ingrédient demandé liste ce qui peut le remplacer. Niveaux : `equivalent` (même résultat), `proche` (goût ou texture un peu différents), `depannage` (le plat change).

### Frigo

| Id | Nom | Synonymes | Rayon | Substituts |
| --- | --- | --- | --- | --- |
| `oignon_vert` | Oignon vert | échalote verte, cive | supermarché | Ciboulette (proche), Oignon (depannage) |
| `gingembre` | Gingembre | gingembre frais | supermarché |  |
| `carotte` | Carotte | carottes | supermarché | Patate douce (depannage) |
| `navet` | Navet | rabiole, rutabaga | supermarché | Chou vert (depannage), Carotte (depannage) |
| `chou_vert` | Chou vert | chou, chou blanc | supermarché | Chou-fleur (depannage) |
| `chou_fleur` | Chou-fleur |  | supermarché | Brocoli (proche) |
| `brocoli` | Brocoli |  | supermarché | Chou-fleur (proche) |
| `poivron_rouge` | Poivron rouge | piment doux rouge | supermarché | Poivron vert (proche) |
| `poivron_vert` | Poivron vert | piment vert doux | supermarché | Poivron rouge (proche) |
| `concombre` | Concombre |  | supermarché | Courgette (depannage) |
| `courgette` | Courgette | zucchini | supermarché | Aubergine (proche) |
| `aubergine` | Aubergine |  | supermarché | Courgette (proche) |
| `epinard` | Épinard | épinards | supermarché |  |
| `laitue` | Laitue | salade | supermarché | Épinard (proche) |
| `celeri` | Céleri | branche de céleri | supermarché |  |
| `poireau` | Poireau |  | supermarché | Oignon (proche) |
| `champignon` | Champignon | champignons de Paris | supermarché |  |
| `haricots_verts` | Haricots verts | fèves vertes | supermarché | Petits pois (depannage) |
| `piment_frais` | Piment frais | piment antillais, habanero | supermarché | Piment séché (proche) |
| `gombo` | Gombo | okra | épicerie spécialisée |  |
| `aubergine_africaine` | Aubergine africaine | jaxatu, diakhatou | épicerie spécialisée | Aubergine (proche) |
| `feuilles_oseille` | Feuilles d'oseille | oseille de Guinée, bissap vert | épicerie spécialisée | Épinard (depannage) |
| `citron` | Citron |  | supermarché | Lime (equivalent), Vinaigre blanc (depannage) |
| `lime` | Lime | citron vert | supermarché | Citron (equivalent) |
| `orange` | Orange |  | supermarché |  |
| `pomme` | Pomme |  | supermarché |  |
| `fraise` | Fraise | fraises | supermarché | Bleuet (proche) |
| `bleuet` | Bleuet | myrtille, bleuets | supermarché | Fraise (proche) |
| `persil` | Persil |  | supermarché | Coriandre fraîche (proche) |
| `coriandre` | Coriandre fraîche | cilantro | supermarché | Persil (proche) |
| `ciboulette` | Ciboulette |  | supermarché | Oignon vert (proche) |
| `basilic` | Basilic |  | supermarché |  |
| `poulet_cuisses` | Cuisses de poulet | hauts de cuisse, pilons | supermarché | Poulet entier (equivalent), Poitrine de poulet (proche) |
| `poulet_poitrine` | Poitrine de poulet | blanc de poulet | supermarché | Cuisses de poulet (proche) |
| `poulet_entier` | Poulet entier |  | supermarché | Cuisses de poulet (equivalent) |
| `boeuf_hache` | Bœuf haché | viande hachée | supermarché | Dinde hachée (proche), Porc haché (proche) |
| `boeuf_ragout` | Bœuf à ragoût | cubes de bœuf | supermarché | Agneau à ragoût (proche) |
| `porc_hache` | Porc haché |  | supermarché | Bœuf haché (proche), Dinde hachée (proche) |
| `porc_filet` | Filet de porc | longe de porc | supermarché |  |
| `jambon` | Jambon cuit | jambon tranché | supermarché |  |
| `jarret_jambon` | Jarret de jambon | os de jambon | supermarché | Lard salé (proche), Jambon cuit (depannage) |
| `lard_sale` | Lard salé | porc salé | supermarché | Bacon (proche) |
| `bacon` | Bacon | lard fumé | supermarché | Lard salé (proche) |
| `saucisse` | Saucisse | saucisses | supermarché |  |
| `agneau_ragout` | Agneau à ragoût | cubes d'agneau, mouton | supermarché | Bœuf à ragoût (proche) |
| `dinde_hachee` | Dinde hachée |  | supermarché | Bœuf haché (proche), Porc haché (proche) |
| `saumon` | Saumon | pavé de saumon | supermarché |  |
| `oeuf` | Œuf | œufs | supermarché |  |
| `lait` | Lait | lait de vache | supermarché | Boisson de soya (equivalent), Lait évaporé (proche) |
| `beurre` | Beurre |  | supermarché | Margarine (equivalent), Huile végétale (depannage) |
| `margarine` | Margarine |  | supermarché | Beurre (equivalent) |
| `creme_cuisson` | Crème à cuisson | crème 15 %, crème 35 % | supermarché | Lait évaporé (proche) |
| `creme_sure` | Crème sure | crème aigre | supermarché | Yogourt nature (proche) |
| `yogourt_nature` | Yogourt nature | yaourt | supermarché | Crème sure (proche) |
| `fromage_cheddar` | Cheddar | fromage cheddar | supermarché | Mozzarella (proche) |
| `fromage_grains` | Fromage en grains | fromage à poutine | supermarché | Mozzarella (proche), Cheddar (depannage) |
| `mozzarella` | Mozzarella |  | supermarché | Cheddar (proche) |
| `parmesan` | Parmesan |  | supermarché | Cheddar (depannage) |
| `tofu` | Tofu |  | supermarché |  |
| `boisson_soya` | Boisson de soya | lait de soja | supermarché | Lait (equivalent) |
| `moutarde` | Moutarde | moutarde de Dijon | supermarché |  |
| `ketchup` | Ketchup |  | supermarché |  |
| `mayonnaise` | Mayonnaise |  | supermarché |  |
| `sauce_soya` | Sauce soya | sauce soja | supermarché |  |
| `olives_vertes` | Olives vertes |  | supermarché |  |
| `sirop_erable` | Sirop d'érable |  | supermarché | Miel (proche), Cassonade (depannage) |

### Congélateur

| Id | Nom | Synonymes | Rayon | Substituts |
| --- | --- | --- | --- | --- |
| `petits_pois` | Petits pois | pois verts surgelés | supermarché | Haricots verts (depannage) |
| `feuilles_manioc` | Feuilles de manioc | saka-saka, pondu | épicerie spécialisée | Épinard (depannage) |
| `canneberge` | Canneberge | cranberry, atoca | supermarché |  |
| `poisson_blanc` | Filet de poisson blanc | morue, aiglefin, tilapia | supermarché | Poisson entier (proche) |
| `crevettes` | Crevettes |  | supermarché |  |
| `poisson_entier` | Poisson entier | daurade, mérou, thiof | épicerie spécialisée | Filet de poisson blanc (proche) |
| `attieke` | Attiéké | semoule de manioc | épicerie spécialisée | Couscous (depannage) |
| `pate_tarte` | Pâte à tarte | abaisse | supermarché |  |

### Garde-manger

| Id | Nom | Synonymes | Rayon | Substituts |
| --- | --- | --- | --- | --- |
| `oignon` | Oignon | oignon jaune, oignon blanc | supermarché | Échalote (equivalent), Oignon vert (proche) |
| `echalote` | Échalote | échalote française | supermarché | Oignon (equivalent) |
| `ail` | Ail | gousse d'ail | supermarché |  |
| `pomme_de_terre` | Pomme de terre | patate | supermarché | Patate douce (proche) |
| `patate_douce` | Patate douce |  | supermarché | Pomme de terre (proche), Courge musquée (proche) |
| `tomate` | Tomate | tomates fraîches | supermarché | Tomates en conserve (proche) |
| `mais_grains` | Maïs en grains | blé d'Inde en grains | supermarché | Maïs en crème (proche) |
| `mais_creme` | Maïs en crème | blé d'Inde en crème | supermarché | Maïs en grains (proche) |
| `courge_butternut` | Courge musquée | butternut | supermarché | Patate douce (proche) |
| `avocat` | Avocat |  | supermarché |  |
| `manioc` | Manioc | yuca | épicerie spécialisée | Igname (proche), Pomme de terre (depannage) |
| `igname` | Igname |  | épicerie spécialisée | Manioc (proche), Pomme de terre (depannage) |
| `plantain` | Banane plantain | plantain, alloco | épicerie spécialisée |  |
| `banane` | Banane |  | supermarché |  |
| `mangue` | Mangue |  | supermarché |  |
| `ananas` | Ananas |  | supermarché |  |
| `raisins_secs` | Raisins secs |  | supermarché |  |
| `tamarin` | Tamarin | pâte de tamarin, dakhar | épicerie spécialisée | Citron (depannage) |
| `thon_conserve` | Thon en conserve |  | supermarché | Sardines en conserve (proche) |
| `sardines_conserve` | Sardines en conserve |  | supermarché | Thon en conserve (proche) |
| `poisson_seche` | Poisson séché | guedj, poisson fumé séché | épicerie spécialisée |  |
| `crevettes_sechees` | Crevettes séchées |  | épicerie spécialisée | Poisson séché (proche) |
| `yete` | Yét | yete, mollusque fermenté | épicerie spécialisée | Poisson séché (proche) |
| `lait_evapore` | Lait évaporé | lait Carnation | supermarché | Crème à cuisson (proche) |
| `lait_concentre_sucre` | Lait concentré sucré |  | supermarché |  |
| `riz_long` | Riz à grain long | riz blanc | supermarché | Riz basmati (equivalent), Riz brisé (proche) |
| `riz_brise` | Riz brisé | brisures de riz | épicerie spécialisée | Riz à grain long (proche), Riz basmati (proche) |
| `riz_basmati` | Riz basmati | riz parfumé, riz jasmin | supermarché | Riz à grain long (equivalent), Riz brisé (proche) |
| `pates` | Pâtes | spaghetti, macaroni | supermarché |  |
| `couscous` | Couscous | semoule de blé | supermarché | Couscous de mil (proche) |
| `fonio` | Fonio |  | épicerie spécialisée | Couscous (proche) |
| `couscous_mil` | Couscous de mil | thiéré, cere | épicerie spécialisée | Couscous (proche) |
| `farine_ble` | Farine de blé | farine tout usage | supermarché |  |
| `semoule_mais` | Semoule de maïs | farine de maïs, polenta | supermarché |  |
| `fecule_mais` | Fécule de maïs | maïzena | supermarché | Farine de blé (proche) |
| `flocons_avoine` | Flocons d'avoine | gruau | supermarché |  |
| `chapelure` | Chapelure |  | supermarché | Flocons d'avoine (proche) |
| `pain` | Pain | pain tranché, baguette | supermarché |  |
| `pois_jaunes` | Pois jaunes secs | pois à soupe | supermarché | Lentilles (depannage) |
| `lentilles` | Lentilles |  | supermarché |  |
| `pois_chiches` | Pois chiches |  | supermarché | Haricots blancs (proche) |
| `haricots_rouges` | Haricots rouges | fèves rouges | supermarché | Haricots blancs (proche) |
| `haricots_blancs` | Haricots blancs | fèves blanches | supermarché | Haricots rouges (proche) |
| `niebe` | Niébé | haricot à œil noir, cornille | épicerie spécialisée | Haricots blancs (proche) |
| `arachides` | Arachides | cacahuètes | supermarché |  |
| `beurre_arachide` | Beurre d'arachide naturel | pâte d'arachide, tigadégué | supermarché |  |
| `tomates_conserve` | Tomates en conserve | tomates en dés | supermarché | Tomate (proche) |
| `concentre_tomate` | Concentré de tomate | pâte de tomate | supermarché | Tomates en conserve (depannage) |
| `lait_coco` | Lait de coco |  | supermarché | Crème à cuisson (depannage) |
| `bouillon_poulet` | Bouillon de poulet | bouillon de volaille | supermarché | Cube de bouillon (equivalent), Bouillon de légumes (proche) |
| `bouillon_legumes` | Bouillon de légumes |  | supermarché | Bouillon de poulet (proche), Cube de bouillon (equivalent) |
| `vinaigre_blanc` | Vinaigre blanc |  | supermarché | Vinaigre de cidre (equivalent), Citron (proche) |
| `vinaigre_cidre` | Vinaigre de cidre |  | supermarché | Vinaigre blanc (equivalent) |
| `huile_vegetale` | Huile végétale | huile de canola, huile d'arachide | supermarché | Huile d'olive (equivalent) |
| `huile_olive` | Huile d'olive |  | supermarché | Huile végétale (equivalent) |
| `huile_palme` | Huile de palme rouge | huile rouge | épicerie spécialisée | Huile végétale (depannage) |
| `sucre` | Sucre blanc | sucre granulé | supermarché | Cassonade (equivalent), Miel (proche) |
| `cassonade` | Cassonade | sucre brun | supermarché | Sucre blanc (equivalent) |
| `miel` | Miel |  | supermarché | Sirop d'érable (proche) |
| `hibiscus_seche` | Fleurs d'hibiscus séchées | bissap | épicerie spécialisée |  |
| `levure_chimique` | Poudre à pâte | levure chimique | supermarché |  |

### Épices

| Id | Nom | Synonymes | Rayon | Substituts |
| --- | --- | --- | --- | --- |
| `cube_bouillon` | Cube de bouillon | cube Maggi, bouillon en poudre | supermarché | Bouillon de poulet (equivalent), Bouillon de légumes (proche) |
| `sel` | Sel | sel de table | supermarché |  |
| `poivre_noir` | Poivre noir | poivre moulu | supermarché |  |
| `paprika` | Paprika |  | supermarché |  |
| `cumin` | Cumin |  | supermarché |  |
| `curcuma` | Curcuma |  | supermarché |  |
| `thym_seche` | Thym séché | thym | supermarché | Sarriette séchée (proche) |
| `laurier` | Feuille de laurier | laurier | supermarché |  |
| `sarriette` | Sarriette séchée | sarriette | supermarché | Thym séché (proche) |
| `piment_seche` | Piment séché | piment de Cayenne, flocons de piment | supermarché | Piment frais (proche) |
| `cannelle` | Cannelle |  | supermarché |  |
| `muscade` | Muscade | noix de muscade | supermarché |  |
| `clou_girofle` | Clou de girofle | girofle | supermarché |  |
| `netetou` | Nététou | soumbala, dawadawa | épicerie spécialisée |  |
| `vanille` | Vanille | extrait de vanille | supermarché |  |
