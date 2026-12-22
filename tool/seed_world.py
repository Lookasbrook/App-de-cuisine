"""Adds the world cuisines, their demo recipes, the missing ingredients, and allergen tags to seed/*.json.

Run from the project root: python3 tool/seed_world.py (idempotent: entries are replaced by id).

These recipes are classic home versions written as demonstration cards. The seed script loads them as validated
only on the emulator and on the dev project (--recettes-demo); in production every one starts as a draft until a
real cook of that cuisine corrects and validates it (CLAUDE.md §3: the AI never invents a recipe for a user).
"""
import json
from pathlib import Path

SEED = Path("seed")

# Health Canada's priority allergens, plus what a diet needs to know.
ALLERGENS = {
    "arachides": ["arachides", "beurre_arachide"],
    "fruits_a_coque": ["noix_cajou"],
    "sesame": ["tahini", "graines_sesame"],
    "lait": ["lait", "beurre", "creme_cuisson", "creme_sure", "yogourt_nature", "fromage_cheddar", "fromage_grains",
             "mozzarella", "parmesan", "lait_evapore", "lait_concentre_sucre", "feta"],
    "oeufs": ["oeuf", "mayonnaise"],
    "poisson": ["poisson_blanc", "saumon", "thon_conserve", "sardines_conserve", "poisson_entier", "poisson_seche",
                "sauce_poisson"],
    "crustaces_mollusques": ["crevettes", "crevettes_sechees", "yete"],
    "soja": ["tofu", "boisson_soya", "sauce_soya"],
    "ble": ["farine_ble", "pates", "chapelure", "pain", "pate_tarte", "couscous", "pain_pita", "boulgour",
            "sauce_soya", "cube_bouillon"],
    "moutarde": ["moutarde", "mayonnaise"],
    "sulfites": ["raisins_secs"],
}
ANIMAL = {
    "viande": ["poulet_cuisses", "poulet_poitrine", "poulet_entier", "boeuf_hache", "boeuf_ragout", "agneau_ragout",
               "dinde_hachee", "bouillon_poulet"],
    "porc": ["porc_hache", "porc_filet", "jambon", "jarret_jambon", "lard_sale", "bacon", "saucisse"],
    "poisson": ["poisson_blanc", "saumon", "thon_conserve", "sardines_conserve", "poisson_entier", "poisson_seche",
                "sauce_poisson"],
    "fruits_de_mer": ["crevettes", "crevettes_sechees", "yete"],
}


def ing(id, nom, nom_en, zone, rayon="supermarche", synonymes=(), substituts=()):
    return {"id": id, "nom": nom, "nom_en": nom_en, "synonymes": list(synonymes), "rayon": rayon,
            "zoneParDefaut": zone, "substituts": [{"ingredientId": s, "niveau": n} for s, n in substituts]}


NEW_INGREDIENTS = [
    ing("tortilla_mais", "Tortillas de maïs", "Corn tortillas", "garde_manger", synonymes=["tortillas"]),
    ing("haricots_noirs", "Haricots noirs", "Black beans", "garde_manger", substituts=[("haricots_rouges", "proche")]),
    ing("menthe", "Menthe fraîche", "Fresh mint", "frigo", substituts=[("persil", "depannage")]),
    ing("tahini", "Tahini (crème de sésame)", "Tahini", "garde_manger", "epicerie_specialisee", ["tahin"]),
    ing("graines_sesame", "Graines de sésame", "Sesame seeds", "epices"),
    ing("garam_masala", "Garam masala", "Garam masala", "epices", "epicerie_specialisee", substituts=[("cumin", "depannage")]),
    ing("sauce_poisson", "Sauce de poisson", "Fish sauce", "garde_manger", "epicerie_specialisee", ["nuoc-mâm"],
        [("sauce_soya", "proche")]),
    ing("nouilles_riz", "Nouilles de riz", "Rice noodles", "garde_manger", "epicerie_specialisee", ["vermicelles de riz"]),
    ing("pain_pita", "Pain pita", "Pita bread", "garde_manger", substituts=[("pain", "proche")]),
    ing("feta", "Feta", "Feta", "frigo"),
    ing("noix_cajou", "Noix de cajou", "Cashews", "garde_manger"),
    ing("boulgour", "Boulgour", "Bulgur", "garde_manger", substituts=[("couscous", "proche")]),
    ing("riz_arborio", "Riz arborio", "Arborio rice", "garde_manger", synonymes=["riz à risotto"], substituts=[("riz_long", "depannage")]),
    ing("citronnelle", "Citronnelle", "Lemongrass", "frigo", "epicerie_specialisee", substituts=[("lime", "depannage")]),
    ing("ras_el_hanout", "Ras el hanout", "Ras el hanout", "epices", "epicerie_specialisee", substituts=[("cumin", "depannage")]),
    ing("anis_etoile", "Anis étoilé", "Star anise", "epices", "epicerie_specialisee", ["badiane"]),
]

CUISINES = [
    ("burkina", "Burkina Faso", "Burkina Faso", "🇧🇫"), ("cote-ivoire", "Côte d’Ivoire", "Côte d’Ivoire", "🇨🇮"),
    ("cameroun", "Cameroun", "Cameroon", "🇨🇲"), ("maroc", "Maroc", "Morocco", "🇲🇦"), ("haiti", "Haïti", "Haiti", "🇭🇹"),
    ("liban", "Liban", "Lebanon", "🇱🇧"), ("mexique", "Mexique", "Mexico", "🇲🇽"), ("italie", "Italie", "Italy", "🇮🇹"),
    ("inde", "Inde", "India", "🇮🇳"), ("vietnam", "Vietnam", "Vietnam", "🇻🇳"),
]


def recipe(id, titre, cuisine, portions, temps, niveau, fonctions, ingredients, etapes):
    items = []
    for line in ingredients:
        parts = line.split()
        optional = parts[-1] == "?"
        if optional:
            parts = parts[:-1]
        items.append({"ingredientId": parts[0], "quantite": float(parts[1]) if "." in parts[1] else int(parts[1]),
                      "unite": parts[2], "optionnel": optional})
    steps = []
    for step in etapes:
        text, _, timer = step.partition(" @")
        steps.append({"texte": text, "minuteur": int(timer) * 60 if timer else None})
    return {"id": id, "titre": titre, "photo": None, "cuisineId": cuisine, "portionsDeBase": portions, "temps": temps,
            "niveau": niveau, "fonctionsRequises": fonctions, "ingredients": items, "etapes": steps,
            "statut": "validee", "validee_par": f"seed-ressource-{cuisine}", "validee_par_nom": "Fiche de démonstration",
            "version": 1}


P, M, F, G, R = "cuire_plaque", "mijoter", "cuire_four", "griller", "cuire_riz"
RECIPES = [
    # Sénégal
    recipe("thieboudienne", "Thiéboudienne", "senegal", 6, 120, "difficile", [P, M], [
        "riz_brise 600 g", "poisson_entier 1 unite", "concentre_tomate 4 c_a_soupe", "oignon 2 unite", "ail 4 unite",
        "persil 2 c_a_soupe", "carotte 2 unite", "manioc 300 g", "aubergine_africaine 2 unite ?", "chou_vert 0.25 unite",
        "gombo 6 unite ?", "yete 1 unite ?", "huile_vegetale 125 ml", "piment_frais 1 unite ?", "sel 1 c_a_soupe"], [
        "Pile l'ail, le persil, le piment et un peu de sel : c'est le rof. Farcis-en le poisson entaillé.",
        "Fais dorer le poisson dans l'huile chaude, puis réserve-le. @8",
        "Dans la même huile, fais revenir les oignons, ajoute le concentré délayé dans un peu d'eau, et laisse frire en remuant. @10",
        "Verse 2 litres d'eau, ajoute les légumes, le yet et le poisson. Laisse mijoter, et retire chaque légume dès qu'il est tendre. @40",
        "Retire le poisson. Lave le riz, mets-le dans la sauce (elle doit le couvrir) et cuis à couvert à feu doux. @30",
        "Sers le riz rouge avec le poisson et les légumes dessus. Gratte le fond : le xooñ croustillant se partage."]),
    # Burkina Faso
    recipe("riz-gras", "Riz gras", "burkina", 4, 75, "moyen", [P, M], [
        "riz_long 400 g", "boeuf_ragout 500 g", "oignon 2 unite", "tomate 3 unite", "concentre_tomate 2 c_a_soupe",
        "carotte 2 unite", "chou_vert 0.25 unite", "ail 3 unite", "huile_vegetale 4 c_a_soupe", "cube_bouillon 1 unite ?",
        "sel 1 c_a_the", "piment_frais 1 unite ?"], [
        "Coupe la viande en morceaux, sale-la et fais-la dorer dans l'huile chaude à feu vif. @8",
        "Ajoute les oignons émincés et l'ail écrasé, puis les tomates coupées et le concentré. Laisse réduire à feu moyen. @10",
        "Verse 1 litre d'eau, ajoute les carottes, le chou et le cube. Couvre et laisse mijoter jusqu'à ce que la viande soit tendre. @30",
        "Rince le riz, verse-le dans la sauce et mélange. L'eau doit le couvrir d'un doigt : ajoutes-en au besoin.",
        "Couvre et cuis à feu doux sans remuer jusqu'à ce que le riz ait tout absorbé. Goûte et rectifie le sel. @20"]),
    recipe("to-sauce-gombo", "Tô de maïs, sauce gombo", "burkina", 4, 60, "moyen", [P, M], [
        "semoule_mais 500 g", "gombo 300 g", "poisson_seche 100 g ?", "oignon 1 unite", "tomate 2 unite",
        "netetou 1 c_a_soupe", "huile_vegetale 2 c_a_soupe", "piment_frais 1 unite ?", "sel 1 c_a_the"], [
        "Sauce : fais revenir l'oignon dans l'huile, ajoute les tomates coupées, le soumbala et le poisson émietté. @8",
        "Ajoute les gombos coupés en rondelles et 500 ml d'eau. Laisse mijoter en remuant de temps en temps jusqu'à ce que la sauce file. @20",
        "Tô : porte 1,5 litre d'eau salée à ébullition. Délaye un tiers de la semoule dans un peu d'eau froide et verse-le en remuant : c'est la bouillie. @5",
        "Ajoute le reste de la semoule par petites quantités en tournant fort avec une spatule, jusqu'à une pâte ferme et lisse. Couvre 5 minutes à feu doux. @5",
        "Mouille un bol, moule des boules de tô et sers avec la sauce gombo bien chaude."]),
    recipe("poulet-braise-burkina", "Poulet braisé et alloco", "burkina", 4, 70, "facile", [G, P], [
        "poulet_cuisses 1000 g", "oignon 1 unite", "ail 3 unite", "gingembre 1 c_a_soupe", "moutarde 1 c_a_soupe",
        "lime 2 unite", "huile_vegetale 4 c_a_soupe", "plantain 3 unite", "sel 1 c_a_the", "piment_seche 1 pincee ?"], [
        "Mixe l'oignon, l'ail, le gingembre avec la moutarde, le jus des limes, la moitié de l'huile, le sel et le piment.",
        "Entaille le poulet, enrobe-le de cette marinade et laisse-le au frigo. @60",
        "Grille le poulet en le retournant souvent, jusqu'à 74 °C à cœur : le jus doit couler clair. @35",
        "Pendant ce temps, épluche les plantains bien mûrs, coupe-les en rondelles et fais-les dorer dans le reste de l'huile. @8",
        "Sers le poulet avec l'alloco et des rondelles d'oignon cru."]),
    # Côte d'Ivoire
    recipe("attieke-poisson", "Attiéké et poisson braisé", "cote-ivoire", 4, 45, "facile", [G], [
        "attieke 600 g", "poisson_entier 2 unite", "tomate 2 unite", "oignon 1 unite", "concombre 0.5 unite ?",
        "lime 2 unite", "ail 2 unite", "huile_vegetale 3 c_a_soupe", "piment_frais 1 unite ?", "sel 1 c_a_the"], [
        "Écaille et vide les poissons, entaille-les. Frotte-les avec l'ail écrasé, le jus d'une lime, le sel et l'huile. @15",
        "Grille-les 8 à 10 minutes de chaque côté : la chair doit se détacher de l'arête. @20",
        "Coupe tomates, oignon et concombre en petits dés. Arrose du jus de l'autre lime, sale, ajoute le piment.",
        "Réchauffe l'attiéké à la vapeur ou au micro-ondes avec 2 cuillères d'eau, puis égrène-le à la fourchette. @5",
        "Sers le poisson sur l'attiéké avec la garniture de légumes."]),
    recipe("kedjenou", "Kedjenou de poulet", "cote-ivoire", 4, 80, "facile", [M], [
        "poulet_cuisses 1000 g", "oignon 2 unite", "tomate 3 unite", "aubergine_africaine 3 unite ?", "ail 3 unite",
        "gingembre 1 c_a_soupe", "piment_frais 1 unite ?", "laurier 2 unite", "thym_seche 1 c_a_the", "sel 1 c_a_the"], [
        "Coupe le poulet en morceaux. Coupe les légumes en gros morceaux, écrase l'ail et le gingembre.",
        "Mets tout dans une cocotte avec le laurier, le thym et le sel, sans eau ni huile : le poulet cuit dans son jus.",
        "Ferme bien le couvercle et cuis à feu doux. Secoue la cocotte toutes les 10 minutes sans l'ouvrir. @60",
        "Vérifie la cuisson : la viande se détache de l'os. Sers avec du riz ou de l'attiéké."]),
    recipe("alloco-oeuf", "Alloco et œufs à la tomate", "cote-ivoire", 2, 25, "facile", [P], [
        "plantain 2 unite", "oeuf 4 unite", "tomate 2 unite", "oignon 1 unite", "huile_vegetale 5 c_a_soupe",
        "piment_frais 1 unite ?", "sel 1 pincee"], [
        "Épluche les plantains mûrs, coupe-les en biseau et fais-les dorer dans l'huile chaude. Égoutte-les. @8",
        "Dans un peu d'huile, fais revenir l'oignon puis les tomates coupées jusqu'à ce qu'elles fondent. @6",
        "Casse les œufs dans la poêle, sale, et brouille doucement jusqu'à ce qu'ils soient pris. @3",
        "Sers les œufs avec l'alloco bien chaud."]),
    # Cameroun
    recipe("poulet-dg", "Poulet DG", "cameroun", 4, 70, "moyen", [P, M], [
        "poulet_cuisses 1000 g", "plantain 3 unite", "carotte 2 unite", "haricots_verts 200 g", "poivron_vert 1 unite",
        "tomate 2 unite", "oignon 2 unite", "ail 3 unite", "gingembre 1 c_a_soupe", "huile_vegetale 6 c_a_soupe",
        "sel 1 c_a_the"], [
        "Coupe le poulet, sale-le et fais-le dorer dans 2 cuillères d'huile. Réserve. @10",
        "Fais dorer les plantains coupés en rondelles dans 3 cuillères d'huile. Réserve. @8",
        "Dans la même marmite, fais revenir oignon, ail et gingembre, puis ajoute les tomates mixées. @8",
        "Remets le poulet, ajoute carottes, haricots et poivron coupés, et un verre d'eau. Couvre et laisse mijoter. @25",
        "Ajoute les plantains, mélange délicatement et cuis encore 5 minutes à découvert. @5"]),
    recipe("koki", "Koki de niébé", "cameroun", 4, 90, "difficile", [M, "mixer"], [
        "niebe 400 g", "huile_palme 125 ml", "piment_frais 1 unite ?", "sel 1 c_a_the", "cube_bouillon 1 unite ?"], [
        "Fais tremper le niébé dans l'eau froide, puis frotte-le entre tes mains pour enlever les peaux. Rince. @120",
        "Mixe-le avec un peu d'eau tiède jusqu'à une pâte lisse et mousseuse.",
        "Fais tiédir l'huile de palme sans la faire fumer, puis incorpore-la à la pâte avec le sel, le cube et le piment.",
        "Verse la pâte dans des papillotes de papier aluminium bien fermées (ou des feuilles de bananier si tu en as).",
        "Cuis-les à la vapeur jusqu'à ce que la pâte soit ferme au toucher. @60"]),
    recipe("sauce-arachide-cameroun", "Sauce d'arachide au poisson", "cameroun", 4, 50, "facile", [M], [
        "poisson_blanc 600 g", "beurre_arachide 200 g", "tomate 2 unite", "oignon 1 unite", "ail 2 unite",
        "epinard 200 g ?", "huile_vegetale 2 c_a_soupe", "sel 1 c_a_the"], [
        "Fais revenir l'oignon et l'ail dans l'huile, ajoute les tomates mixées et laisse réduire. @8",
        "Délaye le beurre d'arachide dans 500 ml d'eau tiède et verse-le dans la marmite. Laisse mijoter en remuant : l'huile remonte en surface. @20",
        "Ajoute le poisson coupé en morceaux et les épinards, sale, et cuis à feu doux sans trop remuer. @12",
        "Sers avec du riz, du plantain ou du manioc."]),
    # Maroc
    recipe("tajine-poulet-olives", "Tajine de poulet aux olives", "maroc", 4, 75, "moyen", [M], [
        "poulet_cuisses 1000 g", "oignon 2 unite", "ail 3 unite", "gingembre 1 c_a_the", "curcuma 1 c_a_the",
        "olives_vertes 150 g", "citron 1 unite", "coriandre 1 c_a_soupe", "persil 1 c_a_soupe", "huile_olive 3 c_a_soupe",
        "sel 1 c_a_the", "poivre_noir 1 pincee"], [
        "Frotte le poulet avec l'ail écrasé, le gingembre, le curcuma, le sel, le poivre et l'huile.",
        "Fais-le dorer dans le tajine ou une cocotte avec les oignons émincés. @10",
        "Ajoute 250 ml d'eau, couvre et laisse mijoter à feu doux. @40",
        "Ajoute les olives rincées et le citron coupé en quartiers. Laisse réduire la sauce à découvert. @15",
        "Parsème de coriandre et de persil hachés au moment de servir."]),
    recipe("harira", "Harira", "maroc", 6, 90, "moyen", [M], [
        "lentilles 150 g", "pois_chiches 400 g", "tomates_conserve 800 ml", "agneau_ragout 300 g ?", "oignon 1 unite",
        "celeri 2 unite", "coriandre 2 c_a_soupe", "persil 2 c_a_soupe", "farine_ble 3 c_a_soupe", "ras_el_hanout 1 c_a_the",
        "huile_olive 2 c_a_soupe", "citron 1 unite", "sel 1 c_a_the"], [
        "Dans une grande marmite, fais revenir dans l'huile l'oignon, le céleri haché et la viande en petits dés. @8",
        "Ajoute les tomates, les épices, la moitié des herbes et 2 litres d'eau. Porte à ébullition.",
        "Ajoute les lentilles rincées et laisse mijoter à couvert. @40",
        "Ajoute les pois chiches égouttés. Délaye la farine dans un verre d'eau froide et verse-la en remuant pour épaissir. @10",
        "Ajoute le reste des herbes. Sers avec un quartier de citron."]),
    recipe("couscous-legumes", "Couscous aux sept légumes", "maroc", 6, 80, "moyen", [M], [
        "couscous 500 g", "carotte 3 unite", "navet 2 unite", "courgette 2 unite", "courge_butternut 300 g",
        "chou_vert 0.25 unite", "pois_chiches 400 g", "tomate 2 unite", "oignon 1 unite", "ras_el_hanout 1 c_a_soupe",
        "beurre 30 g", "huile_olive 3 c_a_soupe", "sel 1 c_a_the"], [
        "Fais revenir l'oignon dans l'huile avec les épices, ajoute les tomates râpées et 1,5 litre d'eau. @5",
        "Ajoute les carottes, les navets et le chou. Laisse mijoter. @20",
        "Ajoute la courge, les courgettes et les pois chiches, et cuis jusqu'à ce que tout soit tendre. @20",
        "Verse sur le couscous autant d'eau bouillante salée que de graine, couvre 5 minutes, puis égrène avec le beurre. @5",
        "Dresse le couscous en dôme, les légumes dessus, et arrose de bouillon."]),
    # Haïti
    recipe("griot", "Griot et pikliz", "haiti", 4, 120, "moyen", [M, P], [
        "porc_filet 1000 g", "orange 2 unite", "lime 2 unite", "oignon 1 unite", "ail 4 unite", "persil 2 c_a_soupe",
        "thym_seche 1 c_a_the", "piment_frais 1 unite ?", "chou_vert 0.25 unite", "carotte 1 unite",
        "vinaigre_blanc 250 ml", "huile_vegetale 125 ml", "sel 1 c_a_the"], [
        "Pikliz : émince finement le chou, la carotte et un peu de piment, couvre de vinaigre salé et garde au frigo.",
        "Coupe le porc en cubes. Mixe oignon, ail, persil, thym avec le jus des oranges et des limes : c'est l'épis. Fais mariner. @60",
        "Mets le porc et sa marinade dans une marmite avec un verre d'eau. Couvre et laisse mijoter jusqu'à ce qu'il soit tendre. @45",
        "Égoutte les morceaux et fais-les frire dans l'huile chaude jusqu'à ce qu'ils soient bien dorés. @10",
        "Sers le griot avec le pikliz, du riz collé ou des bananes pesées."]),
    recipe("riz-colle-pois", "Riz collé aux pois", "haiti", 6, 70, "facile", [M], [
        "riz_long 500 g", "haricots_rouges 400 g", "oignon 1 unite", "ail 2 unite", "thym_seche 1 c_a_the",
        "clou_girofle 2 unite", "huile_vegetale 3 c_a_soupe", "lait_coco 200 ml ?", "sel 1 c_a_the"], [
        "Égoutte les haricots en gardant leur jus. Fais-les revenir dans l'huile avec l'oignon et l'ail. @5",
        "Mesure le jus des haricots, complète avec de l'eau (et le lait de coco) pour faire 1 litre. Ajoute thym, clous et sel. Porte à ébullition.",
        "Verse le riz rincé, mélange une fois, et laisse cuire à feu moyen jusqu'à ce que le liquide affleure. @10",
        "Couvre et cuis à feu très doux sans remuer. @20"]),
    recipe("soup-joumou", "Soup joumou", "haiti", 8, 150, "moyen", [M], [
        "courge_butternut 1000 g", "boeuf_ragout 600 g", "pomme_de_terre 3 unite", "carotte 2 unite", "chou_vert 0.25 unite",
        "navet 1 unite", "poireau 1 unite", "pates 150 g", "lime 2 unite", "ail 3 unite", "persil 2 c_a_soupe",
        "thym_seche 1 c_a_the", "sel 1 c_a_soupe"], [
        "Frotte la viande avec le jus des limes, l'ail et le persil hachés. Laisse reposer. @30",
        "Fais cuire la viande dans 3 litres d'eau. Écume. @45",
        "Cuis la courge à part dans un peu d'eau, puis mixe-la et verse la purée dans la marmite.",
        "Ajoute les pommes de terre, carottes, chou, navet et poireau coupés, le thym et le sel. Laisse mijoter. @30",
        "Ajoute les pâtes et cuis jusqu'à ce qu'elles soient tendres. @10"]),
    # Liban
    recipe("houmous", "Houmous", "liban", 4, 15, "facile", ["mixer"], [
        "pois_chiches 400 g", "tahini 4 c_a_soupe", "citron 1 unite", "ail 1 unite", "huile_olive 3 c_a_soupe",
        "cumin 1 pincee", "paprika 1 pincee ?", "sel 1 c_a_the"], [
        "Égoutte les pois chiches en gardant un peu de leur eau.",
        "Mixe-les avec le tahini, le jus du citron, l'ail, le cumin et le sel.",
        "Ajoute leur eau cuillère par cuillère jusqu'à une crème très lisse.",
        "Étale dans une assiette, creuse un sillon, arrose d'huile d'olive et saupoudre de paprika."]),
    recipe("taboule", "Taboulé libanais", "liban", 4, 30, "facile", [], [
        "persil 4 c_a_soupe", "menthe 2 c_a_soupe", "boulgour 60 g", "tomate 3 unite", "oignon_vert 3 unite",
        "citron 2 unite", "huile_olive 4 c_a_soupe", "sel 1 c_a_the"], [
        "Rince le boulgour et laisse-le gonfler dans le jus des citrons. @15",
        "Hache très finement le persil et la menthe, sans les écraser : c'est le cœur du plat.",
        "Coupe les tomates en petits dés et émince les oignons verts.",
        "Mélange le tout avec l'huile et le sel juste avant de servir."]),
    recipe("fattouche", "Fattouche", "liban", 4, 20, "facile", [F], [
        "pain_pita 2 unite", "laitue 1 unite", "tomate 2 unite", "concombre 1 unite", "poivron_vert 1 unite",
        "oignon_vert 3 unite", "menthe 1 c_a_soupe", "persil 2 c_a_soupe", "citron 1 unite", "huile_olive 5 c_a_soupe",
        "sel 1 c_a_the"], [
        "Coupe le pain pita en carrés, huile-les et fais-les griller au four jusqu'à ce qu'ils croustillent. @8",
        "Coupe les légumes en morceaux, hache les herbes.",
        "Fouette le jus du citron, l'huile et le sel.",
        "Mélange légumes, herbes et vinaigrette, puis ajoute le pain grillé au dernier moment."]),
    # Mexique
    recipe("tacos-poulet", "Tacos au poulet", "mexique", 4, 35, "facile", [P], [
        "tortilla_mais 12 unite", "poulet_poitrine 600 g", "oignon 1 unite", "coriandre 3 c_a_soupe", "lime 2 unite",
        "avocat 1 unite", "cumin 1 c_a_the", "paprika 1 c_a_the", "huile_vegetale 2 c_a_soupe", "sel 1 c_a_the",
        "piment_frais 1 unite ?"], [
        "Coupe le poulet en lanières, enrobe-le de cumin, paprika, sel et du jus d'une lime.",
        "Saisis-le à feu vif dans l'huile jusqu'à ce qu'il ne soit plus rose au centre. @8",
        "Hache l'oignon et la coriandre, coupe l'avocat en tranches.",
        "Réchauffe les tortillas à sec dans une poêle, 30 secondes de chaque côté.",
        "Garnis chaque tortilla de poulet, oignon, coriandre et avocat. Sers avec des quartiers de lime."]),
    recipe("huevos-rancheros", "Huevos rancheros", "mexique", 2, 25, "facile", [P], [
        "oeuf 4 unite", "tortilla_mais 4 unite", "tomates_conserve 400 ml", "oignon 1 unite", "ail 1 unite",
        "haricots_noirs 200 g", "piment_frais 1 unite ?", "coriandre 1 c_a_soupe", "huile_vegetale 2 c_a_soupe",
        "sel 1 pincee"], [
        "Fais revenir l'oignon et l'ail dans l'huile, ajoute les tomates et le piment, et laisse épaissir. @10",
        "Réchauffe les haricots noirs écrasés à la fourchette avec un peu d'eau. @5",
        "Fais cuire les œufs au plat. @4",
        "Sur chaque tortilla chaude, étale les haricots, pose un œuf, nappe de sauce et parsème de coriandre."]),
    recipe("guacamole", "Guacamole", "mexique", 4, 10, "facile", [], [
        "avocat 3 unite", "lime 1 unite", "oignon 0.5 unite", "tomate 1 unite", "coriandre 2 c_a_soupe",
        "piment_frais 1 unite ?", "sel 1 c_a_the"], [
        "Écrase la chair des avocats à la fourchette avec le jus de la lime et le sel.",
        "Ajoute l'oignon, la tomate et le piment hachés fin, puis la coriandre.",
        "Goûte et rectifie. Sers tout de suite avec des tortillas grillées."]),
    # Italie
    recipe("pates-tomate-basilic", "Pâtes à la tomate et au basilic", "italie", 4, 25, "facile", [P], [
        "pates 400 g", "tomates_conserve 800 ml", "ail 2 unite", "basilic 2 c_a_soupe", "huile_olive 4 c_a_soupe",
        "parmesan 50 g ?", "sel 1 c_a_soupe"], [
        "Fais chauffer doucement l'huile avec l'ail écrasé, sans le laisser brunir. @2",
        "Ajoute les tomates écrasées et une pincée de sel. Laisse mijoter à feu moyen. @15",
        "Cuis les pâtes dans une grande casserole d'eau bouillante salée selon le paquet. Garde une tasse d'eau de cuisson. @10",
        "Mélange les pâtes à la sauce avec un peu d'eau de cuisson. Ajoute le basilic déchiré et le parmesan râpé."]),
    recipe("risotto-champignons", "Risotto aux champignons", "italie", 4, 40, "moyen", [P], [
        "riz_arborio 300 g", "champignon 300 g", "oignon 1 unite", "bouillon_legumes 1200 ml", "beurre 40 g",
        "parmesan 60 g", "huile_olive 2 c_a_soupe", "sel 1 pincee", "poivre_noir 1 pincee"], [
        "Garde le bouillon chaud sur un feu doux.",
        "Fais revenir les champignons émincés dans l'huile, sale, et réserve. @6",
        "Fais fondre l'oignon haché dans la moitié du beurre, ajoute le riz et remue jusqu'à ce qu'il devienne nacré. @3",
        "Ajoute le bouillon louche par louche en remuant : attends qu'il soit absorbé avant d'en remettre. @18",
        "Hors du feu, ajoute les champignons, le reste du beurre et le parmesan. Couvre une minute et sers."]),
    recipe("frittata-courgette", "Frittata aux courgettes", "italie", 4, 25, "facile", [P, F], [
        "oeuf 6 unite", "courgette 2 unite", "oignon 1 unite", "parmesan 40 g", "huile_olive 2 c_a_soupe",
        "basilic 1 c_a_soupe ?", "sel 1 pincee", "poivre_noir 1 pincee"], [
        "Fais revenir l'oignon et les courgettes en fines rondelles dans l'huile, dans une poêle qui va au four. @8",
        "Bats les œufs avec le parmesan, le sel, le poivre et le basilic.",
        "Verse sur les légumes et laisse prendre à feu doux sans remuer. @6",
        "Termine sous le gril du four jusqu'à ce que le dessus soit doré. @4"]),
    # Inde
    recipe("dal-lentilles", "Dal de lentilles", "inde", 4, 40, "facile", [M], [
        "lentilles 250 g", "oignon 1 unite", "tomate 2 unite", "ail 3 unite", "gingembre 1 c_a_soupe",
        "curcuma 1 c_a_the", "cumin 1 c_a_the", "garam_masala 1 c_a_the", "huile_vegetale 2 c_a_soupe",
        "coriandre 1 c_a_soupe ?", "sel 1 c_a_the"], [
        "Rince les lentilles et cuis-les dans 1 litre d'eau avec le curcuma jusqu'à ce qu'elles se défassent. @25",
        "Dans une poêle, fais crépiter le cumin dans l'huile, puis ajoute l'oignon, l'ail et le gingembre. @6",
        "Ajoute les tomates coupées et le garam masala, et laisse compoter. @6",
        "Verse ce mélange sur les lentilles, sale, et laisse mijoter encore un peu. Parsème de coriandre. @5"]),
    recipe("poulet-beurre", "Poulet au beurre", "inde", 4, 60, "moyen", [P, M], [
        "poulet_cuisses 800 g", "yogourt_nature 125 ml", "tomates_conserve 400 ml", "beurre 50 g", "creme_cuisson 125 ml",
        "oignon 1 unite", "ail 3 unite", "gingembre 1 c_a_soupe", "garam_masala 2 c_a_the", "paprika 1 c_a_the",
        "sel 1 c_a_the"], [
        "Coupe le poulet en morceaux et fais-le mariner avec le yogourt, la moitié des épices et le sel. @30",
        "Fais-le dorer dans la moitié du beurre et réserve. @8",
        "Dans le reste du beurre, fais fondre l'oignon, l'ail et le gingembre, puis ajoute les tomates et le reste des épices. Laisse réduire. @12",
        "Mixe la sauce si tu la veux lisse, remets le poulet et la crème, et laisse mijoter jusqu'à ce qu'il soit cuit. @15"]),
    recipe("chana-masala", "Chana masala", "inde", 4, 35, "facile", [M], [
        "pois_chiches 800 g", "oignon 2 unite", "tomate 3 unite", "ail 3 unite", "gingembre 1 c_a_soupe",
        "cumin 1 c_a_the", "curcuma 1 c_a_the", "garam_masala 2 c_a_the", "huile_vegetale 3 c_a_soupe", "citron 0.5 unite",
        "coriandre 1 c_a_soupe ?", "sel 1 c_a_the"], [
        "Fais revenir les oignons hachés dans l'huile jusqu'à ce qu'ils soient bien dorés. @10",
        "Ajoute l'ail, le gingembre et les épices, remue une minute, puis les tomates coupées. @6",
        "Ajoute les pois chiches égouttés et un verre d'eau. Laisse mijoter en écrasant quelques pois pour épaissir. @15",
        "Termine avec le jus du citron et la coriandre."]),
    # Vietnam
    recipe("pho-bo", "Phở au bœuf", "vietnam", 4, 150, "difficile", [M], [
        "boeuf_ragout 600 g", "nouilles_riz 400 g", "oignon 2 unite", "gingembre 3 c_a_soupe", "anis_etoile 3 unite",
        "cannelle 1 unite", "clou_girofle 3 unite", "sauce_poisson 3 c_a_soupe", "sucre 1 c_a_soupe", "oignon_vert 3 unite",
        "coriandre 2 c_a_soupe", "basilic 1 c_a_soupe ?", "lime 2 unite", "sel 1 c_a_the"], [
        "Fais griller à sec les oignons coupés en deux et le gingembre jusqu'à ce qu'ils noircissent un peu. @8",
        "Mets la viande dans 3 litres d'eau, porte à ébullition et écume bien.",
        "Ajoute oignons, gingembre, anis, cannelle et clous. Laisse frémir à petit feu. @120",
        "Assaisonne le bouillon avec la sauce de poisson, le sucre et le sel. Retire la viande et coupe-la en tranches fines.",
        "Trempe les nouilles dans l'eau chaude, répartis-les dans les bols avec la viande, verse le bouillon brûlant et garnis d'herbes et de lime."]),
    recipe("com-chien", "Riz frit aux œufs", "vietnam", 2, 20, "facile", [P], [
        "riz_long 300 g", "oeuf 2 unite", "oignon_vert 3 unite", "ail 2 unite", "petits_pois 100 g", "carotte 1 unite",
        "sauce_poisson 1 c_a_soupe", "sauce_soya 1 c_a_soupe ?", "huile_vegetale 2 c_a_soupe"], [
        "Utilise du riz cuit la veille et bien froid : il ne collera pas.",
        "Fais sauter l'ail, la carotte en petits dés et les petits pois dans l'huile très chaude. @3",
        "Pousse les légumes sur le côté, casse les œufs et brouille-les. @2",
        "Ajoute le riz et fais sauter en remuant sans arrêt. Assaisonne avec les sauces et ajoute l'oignon vert. @5"]),
    recipe("poulet-citronnelle", "Poulet à la citronnelle", "vietnam", 4, 40, "moyen", [P], [
        "poulet_cuisses 700 g", "citronnelle 3 unite", "ail 3 unite", "oignon 1 unite", "sauce_poisson 2 c_a_soupe",
        "sucre 1 c_a_soupe", "piment_frais 1 unite ?", "huile_vegetale 2 c_a_soupe", "coriandre 1 c_a_soupe ?"], [
        "Hache très finement la citronnelle et l'ail. Mélange avec la sauce de poisson et le sucre.",
        "Coupe le poulet en morceaux et fais-le mariner dans ce mélange. @20",
        "Saisis-le dans l'huile chaude, puis ajoute l'oignon émincé et le piment. @8",
        "Ajoute 4 cuillères d'eau, couvre et cuis jusqu'à ce que la sauce caramélise légèrement. @10",
        "Parsème de coriandre et sers avec du riz."]),
]


def save(name, data):
    (SEED / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")


def by_id(items, extra):
    known = {x["id"]: x for x in items}
    for x in extra:
        known[x["id"]] = {**known.get(x["id"], {}), **x}
    return list(known.values())


if __name__ == "__main__":
    ingredients = by_id(json.loads((SEED / "ingredients.json").read_text()), NEW_INGREDIENTS)
    ids = {i["id"] for i in ingredients}
    for tags in (ALLERGENS, ANIMAL):
        for values in tags.values():
            missing = set(values) - ids
            assert not missing, f"unknown ingredients: {missing}"
    for i in ingredients:
        i["allergenes"] = sorted(a for a, members in ALLERGENS.items() if i["id"] in members)
        i["animal"] = next((a for a, members in ANIMAL.items() if i["id"] in members), None)
    save("ingredients", ingredients)

    cuisines = json.loads((SEED / "cuisines.json").read_text())
    cuisines = by_id(cuisines, [{"id": id, "photo": None, "nom": nom, "nom_en": nom_en, "pays": nom, "drapeau": flag,
                                 "actif": True, "ressourcesIds": [f"seed-ressource-{id}"]} for id, nom, nom_en, flag in CUISINES])
    save("cuisines", cuisines)

    for r in RECIPES:
        for item in r["ingredients"]:
            assert item["ingredientId"] in ids, (r["id"], item["ingredientId"])
        assert item["unite"] in {"g", "ml", "unite", "c_a_soupe", "c_a_the", "pincee"}, (r["id"], item)
    save("recettes", by_id(json.loads((SEED / "recettes.json").read_text()), RECIPES))
    print(len(ingredients), "ingrédients,", len(cuisines), "cuisines,", len(RECIPES) + 5, "recettes")
