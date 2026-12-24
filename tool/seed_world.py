"""Adds the world cuisines, the missing ingredients and the allergen tags to seed/*.json.

Run from the project root: python3 tool/seed_world.py (idempotent: entries are replaced by id).

The recipes themselves live in seed/recettes.json only: this script reads them and never writes them.

They are classic home versions written as demonstration cards. The seed script loads them as validated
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
                "sauce_poisson", "thon_frais"],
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
                "sauce_poisson", "thon_frais"],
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
    cuisines = by_id(cuisines, [{"id": id, "nom": nom, "nom_en": nom_en, "pays": nom, "drapeau": flag,
                                 "actif": True, "ressourcesIds": [f"seed-ressource-{id}"]} for id, nom, nom_en, flag in CUISINES])
    for c in cuisines:
        c.setdefault("photo", None)  # Chosen by tool/seed_dishes.py: never reset here.
    save("cuisines", cuisines)

    recipes = json.loads((SEED / "recettes.json").read_text())
    for r in recipes:
        for item in r["ingredients"]:
            assert item["ingredientId"] in ids, (r["id"], item["ingredientId"])
    print(len(ingredients), "ingrédients,", len(cuisines), "cuisines,", len(recipes), "recettes")
