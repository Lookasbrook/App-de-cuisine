# Données de départ

Source unique : les fichiers JSON de `seed/`. Ce document en est la version lisible ; en cas d'écart, le JSON fait foi et `functions/test/unit/seed.test.ts` vérifie sa cohérence.

## Statut des recettes

**Aucune des 56 recettes n'a été validée par une vraie cuisinière.** Elles ont été rédigées par Claude pour tester l'app. Dans l'émulateur, elles sont chargées en `validee` sous le nom « Fiche de démonstration ». Ailleurs, le script de chargement les force en `brouillon`, sans `validee_par` : une personne ressource doit les relire et les valider.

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

56 fiches, 12 cuisines : `seed/recettes.json` est la seule source. `tool/seed_world.py` les lit sans jamais les écrire.

Dont 6 classiques rapides de la diaspora africaine, sans photo pour l'instant : `spaghetti-poulet` et `riz-sauce-tomate-poulet` (Burkina Faso), `riz-saute-poulet` (Côte d'Ivoire), `spaghetti-sardines` et `omelette-spaghetti` (Cameroun), `poulet-roti-pommes-de-terre` (Sénégal).

Et 14 classiques ajoutés le 23 décembre 2026 : `spaghetti-gras`, `benga`, `riz-sauce-arachide`, `babenda`, `riz-soumbala`, `to-sauce-oseille`, `ragout-igname` (Burkina Faso), `spaghetti-sauce-a-part`, `riz-sauce-tomate-boeuf`, `sauce-claire`, `garba`, `foutou-sauce-graine` (Côte d'Ivoire), `poisson-braise` (Cameroun), `couscous-poulet-legumes` (Maroc). `poisson-braise` et `poulet-braise-burkina` donnent quatre cuissons : four, air fryer, poêle, barbecue.

Chaque fiche a un titre, une description (`description`, `description_en`) et des étapes en français et en anglais, un conseil (`astuce`, `astuce_en`), des temps réalistes et, pour la volaille, le porc, la viande hachée et le poisson, la température à atteindre au centre. `functions/test/unit/seed.test.ts` vérifie tout cela.

Les textes, anglais compris, sont de Claude : à relire par une cuisinière de chaque pays.

## Ingrédients

168 ingrédients : 140 en supermarché, 28 en épicerie spécialisée. Les tableaux ci-dessous décrivent les 150 premiers ; la liste complète est dans `seed/ingredients.json`.

Chaque épice, et quelques produits difficiles à trouver, disent où les acheter (`ouTrouver`, `ouTrouver_en`).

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
