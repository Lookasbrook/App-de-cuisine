import type { Recipe, Unit } from "./model.js";

/**
 * Grams of protein per 100 g, rounded, for the ingredients that matter. Usual food-table values: enough to rank dishes,
 * not to follow a diet, so the app always says « environ ». Anything absent counts as zero.
 */
const PER_100G: Record<string, number> = {
  poulet_cuisses: 18, poulet_poitrine: 23, poulet_entier: 13, boeuf_hache: 20, boeuf_ragout: 21, porc_hache: 18, porc_filet: 21,
  jambon: 18, jarret_jambon: 14, lard_sale: 9, bacon: 13, saucisse: 13, agneau_ragout: 19, dinde_hachee: 20, poisson_blanc: 18, saumon: 20,
  thon_conserve: 25, thon_frais: 24, sardines_conserve: 23, crevettes: 20, poisson_entier: 11, poisson_seche: 55, crevettes_sechees: 50, yete: 20,
  oeuf: 12, lait: 3, yogourt_nature: 4, fromage_cheddar: 24, fromage_grains: 23, mozzarella: 22, parmesan: 35, feta: 14, lait_evapore: 7,
  lait_concentre_sucre: 8, creme_sure: 3, tofu: 13, boisson_soya: 3, riz_long: 7, riz_brise: 7, riz_basmati: 8, riz_arborio: 7, pates: 13,
  nouilles_riz: 6, couscous: 13, couscous_mil: 10, boulgour: 12, fonio: 8, farine_ble: 10, semoule_mais: 8, flocons_avoine: 13, chapelure: 13,
  pain: 9, pain_pita: 9, tortilla_mais: 6, pate_tarte: 6, attieke: 1, pois_jaunes: 23, lentilles: 24, pois_chiches: 19, haricots_rouges: 22,
  haricots_blancs: 22, haricots_noirs: 21, niebe: 24, arachides: 26, beurre_arachide: 25, noix_cajou: 18, tahini: 17, graines_sesame: 18,
  petits_pois: 5, epinard: 3, brocoli: 3, champignon: 3, pomme_de_terre: 2, feuilles_manioc: 7, netetou: 35, lait_coco: 2,
};
/** Weight of one piece, in grams. */
const PIECE: Record<string, number> = {
  oeuf: 50, poulet_cuisses: 180, poulet_poitrine: 200, poulet_entier: 1500, poisson_entier: 500, saucisse: 100, pain: 40, pain_pita: 60,
  tortilla_mais: 30, pomme_de_terre: 170, jarret_jambon: 700, pate_tarte: 230, yete: 30, poisson_seche: 80,
};
const GRAMS: Record<Exclude<Unit, "unite">, number> = { g: 1, ml: 1, c_a_soupe: 12, c_a_the: 4, pincee: 0.5 };

export function proteinPerServing(recipe: Pick<Recipe, "ingredients" | "portionsDeBase">): number {
  const total = recipe.ingredients.filter((i) => !i.optionnel).reduce((sum, i) => {
    const grams = i.unite === "unite" ? i.quantite * (PIECE[i.ingredientId] ?? 0) : i.quantite * GRAMS[i.unite];
    return sum + (grams * (PER_100G[i.ingredientId] ?? 0)) / 100;
  }, 0);
  return Math.round(total / (recipe.portionsDeBase || 4));
}
