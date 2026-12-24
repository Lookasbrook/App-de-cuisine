"""Writes the best-known dishes of each cuisine into seed/cuisines.json (`specialites`).

Run from the project root: python3 tool/seed_dishes.py (idempotent).

A dish is only a name, a picture and one sentence: never a recipe. When `recetteId` is set, a recipe card exists;
otherwise the app shows the dish as « bientôt » until a cook of that cuisine writes and validates it (CLAUDE.md §3).
Photos: tool/dish_photos.py, credits in assets/photos/credits.json.
"""
import json
from pathlib import Path

# id, French name, English name, French line, English line, recipe id or None, served hot, photo search words
D = {
    "quebec": [
        ("poutine", "Poutine", "Poutine", "Frites, fromage en grains et sauce brune.", "Fries, cheese curds and gravy.", None, 1, "poutine fries cheese curds"),
        ("pate-chinois", "Pâté chinois", "Pâté chinois", "Bœuf haché, maïs et purée, gratinés au four.", "Ground beef, corn and mash, baked golden.", "pate-chinois", 1, "pâté chinois"),
        ("tourtiere", "Tourtière", "Tourtière", "La tourte à la viande du temps des Fêtes.", "The holiday meat pie.", None, 1, "tourtière"),
        ("soupe-aux-pois", "Soupe aux pois", "Pea soup", "Pois jaunes et jambon, mijotés longtemps.", "Yellow peas and ham, simmered for hours.", "soupe-aux-pois", 1, "yellow pea soup"),
        ("crepes", "Crêpes au sirop d’érable", "Maple syrup crêpes", "Fines, dorées, nappées d’érable.", "Thin, golden, covered in maple.", "crepes", 1, "crêpes maple syrup"),
        ("feves-au-lard", "Fèves au lard", "Baked beans", "Haricots fondants au four, une nuit entière.", "Beans baked soft overnight.", None, 1, "baked beans pot maple"),
        ("pouding-chomeur", "Pouding chômeur", "Pouding chômeur", "Un gâteau tendre dans son sirop chaud.", "Soft cake in its own hot syrup.", None, 1, "pouding chômeur"),
        ("ragout-de-boulettes", "Ragoût de boulettes", "Meatball stew", "Boulettes de porc, sauce brune aux épices.", "Pork meatballs in spiced brown gravy.", None, 1, "meatball stew gravy"),
        ("tarte-au-sucre", "Tarte au sucre", "Sugar pie", "Crémeuse, au sucre brun.", "Creamy brown sugar pie.", None, 0, "tarte au sucre"),
    ],
    "senegal": [
        ("thieboudienne", "Thiéboudienne", "Thieboudienne", "Riz rouge, poisson farci et légumes : le plat national.", "Red rice, stuffed fish, vegetables: the national dish.", "thieboudienne", 1, "thieboudienne"),
        ("yassa-poulet", "Yassa au poulet", "Chicken yassa", "Poulet mariné, montagne d’oignons au citron.", "Marinated chicken under lemony onions.", "yassa-poulet", 1, "yassa poulet"),
        ("mafe-boeuf", "Mafé au bœuf", "Beef mafé", "Bœuf dans une sauce onctueuse à l’arachide.", "Beef in a silky peanut sauce.", "mafe-boeuf", 1, "mafé"),
        ("thiou", "Thiou", "Thiou", "Ragoût de poisson et légumes à la tomate.", "Fish and vegetable stew in tomato.", None, 1, "thiou sénégal"),
        ("domoda", "Domoda", "Domoda", "Sauce tomate épaisse, acidulée au citron.", "Thick tomato sauce with a lemon tang.", None, 1, "domoda stew"),
        ("pastels", "Pastels au poisson", "Fish pastels", "Petits chaussons croustillants, sauce piquante.", "Crisp little turnovers with hot sauce.", None, 1, "pastels fish senegal"),
        ("dibi", "Dibi", "Dibi", "Agneau grillé au feu de bois, oignons et moutarde.", "Wood-grilled lamb, onions and mustard.", None, 1, "dibi senegal grilled meat"),
        ("accara", "Accara", "Accara", "Beignets de niébé, dorés et légers.", "Light golden black-eyed pea fritters.", None, 1, "akara fritters"),
        ("thiakry", "Thiakry", "Thiakry", "Couscous de mil au lait caillé sucré.", "Millet couscous in sweet curdled milk.", None, 0, "thiakry degue"),
        ("poulet-roti-pommes-de-terre", "Poulet rôti épicé et pommes de terre", "Spicy roast chicken and potatoes", "Poulet mariné à la moutarde et au citron, tout au four.", "Mustard and lemon chicken, all in one dish.", "poulet-roti-pommes-de-terre", 1, "poulet rôti pommes de terre"),
    ],
    "burkina": [
        ("riz-gras", "Riz gras", "Riz gras", "Riz mijoté à la tomate, viande et légumes.", "Rice simmered in tomato, meat and vegetables.", "riz-gras", 1, "riz gras burkina"),
        ("to-sauce-gombo", "Tô, sauce gombo", "Tô with okra sauce", "La pâte de céréales du quotidien et sa sauce filante.", "The everyday grain dough with okra sauce.", "to-sauce-gombo", 1, "tô burkina sauce gombo"),
        ("poulet-braise-burkina", "Poulet braisé et alloco", "Grilled chicken and alloco", "Poulet au charbon, plantains frits.", "Charcoal chicken, fried plantains.", "poulet-braise-burkina", 1, "poulet braisé alloco"),
        ("babenda", "Babenda", "Babenda", "Feuilles, riz et soumbala : le plat de la soudure.", "Greens, rice and soumbala.", "babenda", 1, "babenda"),
        ("ragout-igname", "Ragoût d’igname", "Yam stew", "Igname fondante dans une sauce tomate.", "Tender yam in tomato sauce.", "ragout-igname", 1, "ragoût igname"),
        ("gonre", "Gonré", "Gonré", "Boulettes de niébé et de feuilles, à la vapeur.", "Steamed black-eyed pea and leaf dumplings.", None, 1, "gonré burkina"),
        ("samsa", "Samsa", "Samsa", "Beignets de niébé du petit matin.", "Early-morning black-eyed pea fritters.", None, 1, "beignets haricot niébé burkina"),
        ("brochettes", "Brochettes de bœuf", "Beef skewers", "Bœuf épicé au kankankan, grillé au charbon.", "Kankankan-spiced beef over charcoal.", None, 1, "brochettes suya kankankan"),
        ("degue", "Dégué", "Dégué", "Mil et yaourt bien frais.", "Millet in cold yogurt.", None, 0, "dêguê mil yaourt"),
        ("spaghetti-poulet", "Spaghetti au poulet", "African-style chicken spaghetti", "Spaghettis sautés, poulet doré, tomate et poivron.", "Pan-tossed spaghetti, golden chicken, tomato and pepper.", "spaghetti-poulet", 1, "spaghetti sauté poulet africain"),
        ("riz-sauce-tomate-poulet", "Riz, sauce tomate au poulet", "Rice with chicken tomato sauce", "Riz blanc, sauce tomate mijotée, poulet fondant.", "White rice, simmered tomato sauce, tender chicken.", "riz-sauce-tomate-poulet", 1, "riz sauce tomate poulet africain"),
        ("spaghetti-gras", "Spaghetti gras", "One-pot spaghetti gras", "Spaghettis cuits dans la sauce, avec la viande.", "Spaghetti cooked in the sauce, with the meat.", "spaghetti-gras", 1, "spaghetti gras africain"),
        ("benga", "Benga", "Benga", "Niébé et riz, sauce tomate bien frite.", "Black-eyed peas and rice, well-fried tomato sauce.", "benga", 1, "benga haricot niébé riz burkina"),
        ("riz-sauce-arachide", "Riz, sauce pâte d’arachide", "Rice with peanut butter sauce", "Sauce d’arachide épaisse, poulet, riz blanc.", "Thick peanut sauce, chicken, white rice.", "riz-sauce-arachide", 1, "riz sauce arachide poulet"),
        ("riz-soumbala", "Riz au soumbala", "Soumbala rice", "Riz brun et parfumé au soumbala.", "Brown rice, fragrant with soumbala.", "riz-soumbala", 1, "riz soumbala burkina"),
        ("to-sauce-oseille", "Tô, sauce oseille", "Tô with sorrel leaf sauce", "Pâte de maïs, feuilles acidulées et arachide.", "Corn dough, tangy leaves and peanut.", "to-sauce-oseille", 1, "tô sauce oseille burkina"),
    ],
    "cote-ivoire": [
        ("attieke-poisson", "Attiéké poisson", "Attiéké with fish", "Semoule de manioc, poisson braisé, tomates.", "Cassava couscous, grilled fish, tomato.", "attieke-poisson", 1, "attiéké poisson"),
        ("kedjenou", "Kedjenou de poulet", "Chicken kedjenou", "Poulet étuvé dans son jus, sans une goutte d’eau.", "Chicken steamed in its own juices.", "kedjenou", 1, "kedjenou"),
        ("alloco-oeuf", "Alloco et œufs", "Alloco and eggs", "Plantains frits, sauce tomate, œufs.", "Fried plantain, tomato sauce, eggs.", "alloco-oeuf", 1, "alloco plantain"),
        ("garba", "Garba", "Garba", "Attiéké et thon frit : le roi de la rue.", "Attiéké and fried tuna: king of the street.", "garba", 1, "garba attiéké thon"),
        ("foutou-sauce-graine", "Foutou, sauce graine", "Foutou with palm nut sauce", "Banane et manioc pilés, sauce de noix de palme.", "Pounded plantain and cassava, palm nut sauce.", "foutou-sauce-graine", 1, "foutou sauce graine"),
        ("placali", "Placali", "Placali", "Pâte de manioc fermentée, sauce kplala.", "Fermented cassava dough with kplala sauce.", None, 1, "placali"),
        ("sauce-claire", "Sauce claire", "Clear soup", "Bouillon léger d’aubergines et de poisson.", "Light eggplant and fish broth.", "sauce-claire", 1, "light soup african aubergine"),
        ("choukouya", "Choukouya", "Choukouya", "Viande grillée, piment et oignons crus.", "Grilled meat, chili and raw onions.", None, 1, "choukouya"),
        ("gnomi", "Gnomi", "Gnomi", "Petites galettes de mil dorées.", "Little golden millet pancakes.", None, 1, "galettes de mil"),
        ("riz-saute-poulet", "Riz sauté au poulet", "West African chicken fried rice", "Riz sauté, dés de poulet et légumes croquants.", "Fried rice, diced chicken and crisp vegetables.", "riz-saute-poulet", 1, "african chicken fried rice"),
        ("spaghetti-sauce-a-part", "Spaghetti, sauce tomate à part", "Spaghetti with the sauce on the side", "Spaghettis nature, sauce à la viande hachée.", "Plain spaghetti, ground beef sauce.", "spaghetti-sauce-a-part", 1, "spaghetti sauce tomate viande hachée"),
        ("riz-sauce-tomate-boeuf", "Riz, sauce tomate au bœuf", "Rice with beef tomato sauce", "Riz blanc, sauce rouge brillante, bœuf fondant.", "White rice, glossy red sauce, melting beef.", "riz-sauce-tomate-boeuf", 1, "riz sauce tomate boeuf africain"),
    ],
    "cameroun": [
        ("poulet-dg", "Poulet DG", "Poulet DG", "Poulet, plantains et légumes sautés : le plat des grands jours.", "Chicken, plantain and vegetables for big days.", "poulet-dg", 1, "poulet DG"),
        ("ndole", "Ndolé", "Ndolé", "Feuilles amères, arachides, crevettes : le plat national.", "Bitter leaves, peanuts, shrimp: the national dish.", None, 1, "ndolé"),
        ("koki", "Koki", "Koki", "Gâteau de niébé cuit dans la feuille de bananier.", "Black-eyed pea cake steamed in banana leaf.", "koki", 1, "koki beans cameroon"),
        ("sauce-arachide-cameroun", "Sauce d’arachide au poisson", "Peanut sauce with fish", "Onctueuse, sur du riz blanc.", "Silky, over white rice.", "sauce-arachide-cameroun", 1, "sauce arachide riz"),
        ("eru", "Eru", "Eru", "Feuilles d’okok et waterleaf à l’huile de palme.", "Okok leaves and waterleaf in palm oil.", None, 1, "eru cameroon food"),
        ("achu", "Achu", "Achu soup", "Taro pilé et sa sauce jaune.", "Pounded taro and its yellow soup.", None, 1, "achu soup"),
        ("poisson-braise", "Poisson braisé", "Grilled fish", "Bar grillé au charbon, sauce verte, miondo.", "Charcoal sea bass, green sauce, miondo.", "poisson-braise", 1, "poisson braisé cameroun"),
        ("mbongo-tchobi", "Mbongo tchobi", "Mbongo tchobi", "Poisson en sauce noire d’épices brûlées.", "Fish in a black sauce of charred spices.", None, 1, "mbongo tchobi"),
        ("beignets-haricots", "Beignets haricots", "Puff-puff and beans", "Beignets chauds et haricots rouges, au réveil.", "Hot puff-puff and red beans for breakfast.", None, 1, "beignets haricots cameroun"),
        ("spaghetti-sardines", "Spaghetti aux sardines, sauce tomate", "Spaghetti with sardines and tomato sauce", "Le dépanneur préféré : sardines, tomate, oignon.", "The favourite quick fix: sardines, tomato, onion.", "spaghetti-sardines", 1, "spaghetti sardines tomate"),
        ("omelette-spaghetti", "Omelette spaghetti", "Spaghetti omelette", "Œufs, spaghettis, tomate et oignon, à la poêle.", "Eggs, spaghetti, tomato and onion, from the pan.", "omelette-spaghetti", 1, "omelette spaghetti cameroun"),
    ],
    "maroc": [
        ("tajine-poulet-olives", "Tajine de poulet aux olives", "Chicken and olive tagine", "Poulet fondant, olives, citron.", "Tender chicken, olives, lemon.", "tajine-poulet-olives", 1, "tajine poulet olives citron"),
        ("couscous-legumes", "Couscous aux sept légumes", "Seven-vegetable couscous", "Le plat du vendredi, à partager.", "Friday’s dish, made to share.", "couscous-legumes", 1, "couscous sept légumes maroc"),
        ("harira", "Harira", "Harira", "Soupe de tomates, lentilles et pois chiches.", "Tomato, lentil and chickpea soup.", "harira", 1, "harira"),
        ("pastilla", "Pastilla au poulet", "Chicken pastilla", "Feuilleté sucré-salé, amandes et cannelle.", "Sweet-savoury pie, almonds and cinnamon.", None, 1, "pastilla moroccan"),
        ("tajine-kefta", "Tajine de kefta aux œufs", "Kefta tagine with eggs", "Boulettes, sauce tomate, œufs coulants.", "Meatballs, tomato sauce, runny eggs.", None, 1, "tajine kefta oeufs"),
        ("tajine-agneau-pruneaux", "Tajine d’agneau aux pruneaux", "Lamb and prune tagine", "Agneau confit, pruneaux, amandes grillées.", "Slow lamb, prunes, toasted almonds.", None, 1, "tajine agneau pruneaux"),
        ("rfissa", "Rfissa", "Rfissa", "Poulet, lentilles et msemen parfumés au fenugrec.", "Chicken, lentils and torn msemen.", None, 1, "rfissa"),
        ("zaalouk", "Zaalouk", "Zaalouk", "Caviar d’aubergines et de tomates.", "Smoky eggplant and tomato salad.", None, 0, "zaalouk"),
        ("msemen", "Msemen", "Msemen", "Crêpes feuilletées, miel et beurre.", "Flaky pancakes, honey and butter.", None, 1, "msemen"),
        ("couscous-poulet-legumes", "Couscous au poulet et aux légumes", "Chicken and vegetable couscous", "Semoule légère, poulet fondant, bouillon parfumé.", "Fluffy couscous, tender chicken, fragrant broth.", "couscous-poulet-legumes", 1, "couscous poulet légumes maroc"),
    ],
    "haiti": [
        ("griot", "Griot et pikliz", "Griot and pikliz", "Porc mariné puis frit, chou piquant.", "Marinated fried pork, spicy slaw.", "griot", 1, "griot haitian pikliz"),
        ("riz-colle-pois", "Riz collé aux pois", "Rice and beans", "Riz et haricots rouges, thym et girofle.", "Rice and red beans, thyme and clove.", "riz-colle-pois", 1, "diri kole haitian rice beans"),
        ("soup-joumou", "Soup joumou", "Soup joumou", "La soupe de giraumon de l’indépendance, le 1er janvier.", "The squash soup of independence, on January 1.", "soup-joumou", 1, "soup joumou"),
        ("diri-djondjon", "Riz djondjon", "Djon djon rice", "Riz noir aux champignons d’Haïti.", "Black rice with Haitian mushrooms.", None, 1, "diri djon djon"),
        ("poul-an-sos", "Poulet en sauce", "Poul an sòs", "Poulet créole, épis et piment.", "Creole chicken with épis and chili.", None, 1, "poulet creole sauce haitian chicken"),
        ("tassot", "Tassot", "Tassot", "Bœuf ou cabri mariné et frit.", "Marinated fried beef or goat.", None, 1, "tassot haiti"),
        ("legim", "Légume haïtien", "Legim", "Aubergine, chou et chayote, mijotés à la viande.", "Eggplant, cabbage and chayote stew.", None, 1, "legim haitian"),
        ("bannann-peze", "Bananes pesées", "Bannann peze", "Plantains écrasés, frits deux fois.", "Twice-fried smashed plantains.", None, 1, "tostones plantain bannann peze"),
        ("akra", "Akra de malanga", "Malanga akra", "Beignets de malanga croustillants.", "Crisp malanga fritters.", None, 1, "accra malanga haitian"),
    ],
    "liban": [
        ("houmous", "Houmous", "Hummus", "Pois chiches, tahini, citron, huile d’olive.", "Chickpeas, tahini, lemon, olive oil.", "houmous", 0, "hummus lebanese plate"),
        ("taboule", "Taboulé libanais", "Tabbouleh", "Beaucoup de persil, peu de boulgour.", "Lots of parsley, little bulgur.", "taboule", 0, "tabbouleh"),
        ("fattouche", "Fattouche", "Fattoush", "Salade croquante au pain grillé et sumac.", "Crunchy salad with toasted bread and sumac.", "fattouche", 0, "fattoush"),
        ("kebbe", "Kebbé", "Kibbeh", "Boulgour et viande, farcis aux pignons.", "Bulgur and meat, stuffed with pine nuts.", None, 1, "kibbeh lebanese"),
        ("chich-taouk", "Chich taouk", "Shish taouk", "Poulet mariné au yaourt et à l’ail, grillé.", "Yogurt-garlic chicken, grilled.", None, 1, "shish taouk"),
        ("falafel", "Falafels", "Falafel", "Croustillants dehors, verts dedans.", "Crisp outside, green inside.", None, 1, "falafel plate"),
        ("moutabal", "Moutabal", "Moutabal", "Aubergine fumée, tahini et citron.", "Smoky eggplant, tahini, lemon.", None, 0, "baba ghanoush mutabbal"),
        ("manakich", "Manakich au zaatar", "Manakish", "Pain chaud, thym, sésame, huile d’olive.", "Hot flatbread, thyme, sesame, olive oil.", None, 1, "manakish zaatar"),
        ("moudjaddara", "Moudjaddara", "Mujaddara", "Lentilles, riz et oignons caramélisés.", "Lentils, rice, caramelized onions.", None, 1, "mujaddara"),
    ],
    "mexique": [
        ("tacos-poulet", "Tacos au poulet", "Chicken tacos", "Tortillas de maïs, poulet épicé, lime.", "Corn tortillas, spiced chicken, lime.", "tacos-poulet", 1, "chicken tacos"),
        ("guacamole", "Guacamole", "Guacamole", "Avocat, lime, coriandre, oignon.", "Avocado, lime, cilantro, onion.", "guacamole", 0, "guacamole molcajete"),
        ("huevos-rancheros", "Huevos rancheros", "Huevos rancheros", "Œufs sur tortilla, sauce tomate pimentée.", "Eggs on tortilla, spicy tomato sauce.", "huevos-rancheros", 1, "huevos rancheros"),
        ("tacos-al-pastor", "Tacos al pastor", "Tacos al pastor", "Porc à la broche, ananas, coriandre.", "Spit-roasted pork, pineapple, cilantro.", None, 1, "tacos al pastor"),
        ("mole-poblano", "Mole poblano", "Mole poblano", "Poulet en sauce de piments et de cacao.", "Chicken in chili and cocoa sauce.", None, 1, "mole poblano"),
        ("pozole", "Pozole", "Pozole", "Soupe de maïs, porc, radis et origan.", "Hominy and pork soup, radish, oregano.", None, 1, "pozole rojo"),
        ("enchiladas-verdes", "Enchiladas vertes", "Green enchiladas", "Tortillas roulées, sauce tomatillo, crème.", "Rolled tortillas, tomatillo sauce, cream.", None, 1, "enchiladas verdes"),
        ("chilaquiles", "Chilaquiles", "Chilaquiles", "Tortillas croustillantes, salsa, œuf.", "Crisp tortillas, salsa, egg.", None, 1, "chilaquiles"),
        ("tamales", "Tamales", "Tamales", "Pâte de maïs farcie, cuite dans sa feuille.", "Stuffed corn dough steamed in husks.", None, 1, "tamales mexicanos"),
    ],
    "italie": [
        ("pates-tomate-basilic", "Pâtes tomate et basilic", "Tomato basil pasta", "Trois ingrédients, un classique.", "Three ingredients, one classic.", "pates-tomate-basilic", 1, "spaghetti pomodoro basilico"),
        ("risotto-champignons", "Risotto aux champignons", "Mushroom risotto", "Crémeux, au parmesan.", "Creamy, with parmesan.", "risotto-champignons", 1, "risotto funghi"),
        ("frittata-courgette", "Frittata aux courgettes", "Zucchini frittata", "Omelette épaisse, dorée au four.", "Thick omelette, golden from the oven.", "frittata-courgette", 1, "frittata zucchine"),
        ("carbonara", "Carbonara", "Carbonara", "Guanciale, œuf, pecorino, poivre. Sans crème.", "Guanciale, egg, pecorino, pepper. No cream.", None, 1, "spaghetti carbonara"),
        ("lasagnes", "Lasagnes à la bolognaise", "Lasagne bolognese", "Couches de ragù et de béchamel.", "Layers of ragù and béchamel.", None, 1, "lasagne alla bolognese"),
        ("pizza-margherita", "Pizza margherita", "Pizza margherita", "Tomate, mozzarella, basilic.", "Tomato, mozzarella, basil.", None, 1, "pizza margherita"),
        ("osso-buco", "Osso buco", "Osso buco", "Jarret de veau fondant, gremolata.", "Tender veal shank, gremolata.", None, 1, "ossobuco"),
        ("gnocchi", "Gnocchis", "Gnocchi", "Petits oreillers de pomme de terre.", "Little potato pillows.", None, 1, "gnocchi di patate sugo"),
        ("tiramisu", "Tiramisu", "Tiramisu", "Café, mascarpone, cacao.", "Coffee, mascarpone, cocoa.", None, 0, "tiramisu"),
    ],
    "inde": [
        ("poulet-beurre", "Poulet au beurre", "Butter chicken", "Poulet, tomate, beurre et épices douces.", "Chicken, tomato, butter, gentle spice.", "poulet-beurre", 1, "butter chicken"),
        ("dal-lentilles", "Dal de lentilles", "Lentil dal", "Lentilles crémeuses, ail et cumin grillés.", "Creamy lentils, sizzled garlic and cumin.", "dal-lentilles", 1, "dal tadka"),
        ("chana-masala", "Chana masala", "Chana masala", "Pois chiches en sauce tomate épicée.", "Chickpeas in spiced tomato sauce.", "chana-masala", 1, "chana masala"),
        ("biryani", "Biryani", "Biryani", "Riz parfumé au safran, viande et oignons frits.", "Saffron rice, meat and fried onions.", None, 1, "chicken biryani"),
        ("palak-paneer", "Palak paneer", "Palak paneer", "Fromage frais dans les épinards.", "Fresh cheese in spinach.", None, 1, "palak paneer"),
        ("samosa", "Samosas", "Samosas", "Chaussons croustillants, pommes de terre et pois.", "Crisp pastries, potato and peas.", None, 1, "samosa chutney"),
        ("masala-dosa", "Masala dosa", "Masala dosa", "Grande crêpe de riz croustillante, farcie.", "Big crisp rice crêpe, stuffed.", None, 1, "masala dosa"),
        ("tandoori", "Poulet tandoori", "Tandoori chicken", "Mariné au yaourt, saisi au four.", "Yogurt-marinated, seared in the oven.", None, 1, "tandoori chicken"),
        ("naan", "Naan", "Naan", "Pain moelleux, bulles dorées.", "Soft bread, golden bubbles.", None, 1, "naan bread"),
    ],
    "vietnam": [
        ("pho-bo", "Phở au bœuf", "Beef phở", "Bouillon clair à l’anis, nouilles, bœuf.", "Clear anise broth, noodles, beef.", "pho-bo", 1, "phở bò"),
        ("com-chien", "Riz frit aux œufs", "Egg fried rice", "Le riz d’hier, encore meilleur.", "Yesterday’s rice, even better.", "com-chien", 1, "cơm chiên"),
        ("poulet-citronnelle", "Poulet à la citronnelle", "Lemongrass chicken", "Sauté, piment et citronnelle.", "Stir-fried with chili and lemongrass.", "poulet-citronnelle", 1, "gà xào sả ớt"),
        ("banh-mi", "Bánh mì", "Bánh mì", "Baguette croustillante, viande, herbes, légumes marinés.", "Crisp baguette, meat, herbs, pickles.", None, 0, "bánh mì"),
        ("goi-cuon", "Rouleaux de printemps", "Fresh spring rolls", "Crevettes et herbes dans une galette de riz.", "Shrimp and herbs in rice paper.", None, 0, "gỏi cuốn"),
        ("bun-cha", "Bún chả", "Bún chả", "Porc grillé, vermicelles, sauce nước chấm.", "Grilled pork, vermicelli, nước chấm.", None, 1, "bún chả"),
        ("nem-ran", "Nems", "Nem rán", "Rouleaux frits à la viande et aux champignons.", "Fried rolls with meat and mushrooms.", None, 1, "chả giò nem rán"),
        ("bun-bo-hue", "Bún bò Huế", "Bún bò Huế", "Soupe épicée de Huế, citronnelle et bœuf.", "Spicy Huế soup, lemongrass and beef.", None, 1, "bún bò Huế"),
        ("banh-xeo", "Bánh xèo", "Bánh xèo", "Crêpe croustillante au curcuma, crevettes.", "Crisp turmeric crêpe with shrimp.", None, 1, "bánh xèo"),
    ],
}


from dish_cravings import CRAVINGS


def main() -> None:
    path = Path("seed/cuisines.json")
    cuisines = json.loads(path.read_text())
    for c in cuisines:
        dishes = []
        for (id, nom, nom_en, ligne, ligne_en, recette, chaud, _) in D[c["id"]]:
            id = id.replace("é", "e")
            photo = f"assets/photos/{id}.jpg"
            dishes.append({"id": id, "nom": nom, "nom_en": nom_en, "ligne": ligne, "ligne_en": ligne_en,
                           "photo": photo if Path(photo).exists() else None, "chaud": bool(chaud), "recetteId": recette,
                           "envie": CRAVINGS[id][0], "envie_en": CRAVINGS[id][1]})
        c["specialites"] = dishes
        c["photo"] = c["photo"] or next((d["photo"] for d in dishes if d["photo"]), None)
    path.write_text(json.dumps(cuisines, ensure_ascii=False, indent=1) + "\n")
    recipes_path = Path("seed/recettes.json")
    recipes = json.loads(recipes_path.read_text())
    by_recipe = {d["recetteId"]: d for c in cuisines for d in c["specialites"] if d["recetteId"]}
    for r in recipes:
        r["photo"] = r.get("photo") or by_recipe.get(r["id"], {}).get("photo")
    recipes_path.write_text(json.dumps(recipes, ensure_ascii=False, indent=1) + "\n")


if __name__ == "__main__":
    main()
