/**
 * Ribo without a model: fixed rules over the same content Gemini receives, for the emulator and the development project.
 * It only ever answers with dishes and actions built from that content.
 */
export interface ChatDish {
  id: string; titre: string; cuisineId: string; temps: number; faisabilite: number; manquants: string[]; proteines: number; ingredients: string[];
}
export interface ChatContent {
  message: string;
  langue: "fr" | "en";
  historique: { role: "moi" | "ribo"; texte: string }[];
  /** Best first for this person. */
  plats: ChatDish[];
  frigo: string[];
  cuisines: { id: string; noms: string[] }[];
  objectif: string;
  liste: { id: string; noms: string[] }[];
}
interface Answer {
  message: string;
  plats: string[];
  actions: { type: string; ids?: string[]; valeur?: string }[];
  suggestions: string[];
}

/** Lower case, no accents, singular words, padded with spaces so that ` mot ` matches whole words only. */
export function simple(text: string): string {
  const words = text.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/œ/g, "oe").split(/[^a-z0-9]+/).filter(Boolean);
  return ` ${words.map((w) => (w.length > 3 ? w.replace(/(es|s|x)$/, (m) => (m === "es" ? "e" : "")) : w)).join(" ")} `;
}

/** Ids named in the text; the longest name wins, so « beurre d'arachide » is not also « beurre ». */
export function named(text: string, list: { id: string; noms: string[] }[]): string[] {
  const names = list.flatMap((i) => i.noms.map((n) => ({ id: i.id, name: simple(n) }))).filter((n) => n.name.trim().length > 1)
    .sort((a, b) => b.name.length - a.name.length);
  let rest = simple(text);
  const found: string[] = [];
  for (const { id, name } of names) {
    if (!rest.includes(name)) continue;
    rest = rest.replaceAll(name, "  ");
    if (!found.includes(id)) found.push(id);
  }
  return found;
}

const ALLERGY_WORDS: { id: string; noms: string[] }[] = [
  { id: "arachides", noms: ["arachide", "cacahuète", "cacahouète", "peanut"] },
  { id: "fruits_a_coque", noms: ["noix", "fruits à coque", "amande", "noisette", "cajou", "nut", "tree nut", "almond", "cashew"] },
  { id: "sesame", noms: ["sésame", "sesame"] },
  { id: "lait", noms: ["lait", "produits laitiers", "fromage", "milk", "dairy", "cheese"] },
  { id: "oeufs", noms: ["œuf", "oeuf", "egg"] },
  { id: "poisson", noms: ["poisson", "fish"] },
  { id: "crustaces_mollusques", noms: ["fruits de mer", "crustacé", "mollusque", "crevette", "homard", "crabe", "shellfish", "seafood", "shrimp"] },
  { id: "soja", noms: ["soja", "soya", "soy"] },
  { id: "ble", noms: ["blé", "gluten", "wheat"] },
  { id: "moutarde", noms: ["moutarde", "mustard"] },
  { id: "sulfites", noms: ["sulfite", "sulphite"] },
];

/** Everyday words that cover several ingredients of the closed list, the most usual one first. */
const FAMILIES: { noms: [string, string]; ids: string[] }[] = [
  { noms: ["riz", "rice"], ids: ["riz_long", "riz_basmati", "riz_brise"] },
  { noms: ["poulet", "chicken"], ids: ["poulet_cuisses", "poulet_poitrine", "poulet_entier"] },
  { noms: ["bœuf", "beef"], ids: ["boeuf_ragout", "boeuf_hache"] },
  { noms: ["porc", "pork"], ids: ["porc_filet", "porc_hache"] },
  { noms: ["agneau", "lamb"], ids: ["agneau_ragout"] },
  { noms: ["poisson", "fish"], ids: ["poisson_entier", "poisson_blanc", "saumon", "thon_conserve", "sardines_conserve"] },
  { noms: ["haricots", "beans"], ids: ["haricots_rouges", "haricots_blancs", "haricots_noirs"] },
  { noms: ["piment", "chili"], ids: ["piment_frais", "piment_seche"] },
  { noms: ["huile", "oil"], ids: ["huile_vegetale"] },
  { noms: ["farine", "flour"], ids: ["farine_ble"] },
];

export function demoChat(data: ChatContent): Answer {
  const t = (fr: string, en: string) => (data.langue === "en" ? en : fr);
  const said = simple(data.message);
  const says = (pattern: RegExp) => pattern.test(said);
  const known = new Set(data.liste.map((i) => i.id));
  const families = new Map(FAMILIES.map((f) => [`famille:${f.noms[0]}`, { ...f, ids: f.ids.filter((id) => known.has(id)) }]).filter(([, f]) => (f as { ids: string[] }).ids.length > 0) as [string, { noms: [string, string]; ids: string[] }][]);
  const mentions = named(data.message, [...data.liste, ...[...families].map(([id, f]) => ({ id, noms: [...f.noms] }))]);
  /** One ingredient per word said: what goes into the kitchen or the list. */
  const ids = [...new Set(mentions.map((m) => families.get(m)?.ids[0] ?? m))];
  /** Every ingredient the words cover: what to look for, or to leave out. */
  const groups = mentions.map((m) => families.get(m)?.ids ?? [m]);
  /** « Pas de poisson » also covers dried fish and fish sauce: whatever carries the word in its name. */
  const carrying = (list: string[]) => list.flatMap((m) => {
    const word = families.get(m)?.noms[0];
    return word ? data.liste.filter((i) => simple(i.noms[0]!).includes(simple(word))).map((i) => i.id) : [];
  });
  const label = new Map(data.liste.map((i) => [i.id, (data.langue === "en" ? i.noms[1] ?? i.noms[0] : i.noms[0])!.toLowerCase()]));
  const names = (list: string[]) => list.map((id) => label.get(id) ?? id).join(", ");
  const saidNames = mentions.map((m) => { const f = families.get(m); return f ? f.noms[data.langue === "en" ? 1 : 0] : names([m]); }).join(", ");
  const top = (list: ChatDish[]) => list.slice(0, 3).map((p) => p.id);
  const answer = (message: string, more: Partial<Answer> = {}): Answer => ({ message, plats: [], actions: [], suggestions: [], ...more });
  const ideas = [t("Un plat rapide", "Something quick"), t("Avec ce que j’ai", "With what I have"), t("Riche en protéines", "High in protein")];

  if (says(/ (maigrir|minceur|perdre du poid|perdre du ventre|lose weight|slim|weight loss) /)) {
    return answer(
      t("Je ne fais pas de régime pour maigrir : parles-en à un professionnel de la santé. Je peux par contre te trouver un bon plat maison.",
        "I don’t do weight-loss diets: a health professional is the right person. I can still find you a good homemade dish."),
      { suggestions: ideas },
    );
  }
  if (says(/ (allergi\w*|intoleran\w*) /)) {
    const allergies = named(data.message, ALLERGY_WORDS);
    const removing = says(/ (plu|pas|not|no longer|retire|enleve|remove) /);
    if (removing || allergies.length === 0) {
      return answer(
        t("Pour ta sécurité, les allergies se vérifient et se retirent dans ton profil.", "To keep you safe, allergies are checked and removed in your profile."),
        { actions: [{ type: "ouvrir", valeur: "profil" }] },
      );
    }
    return answer(
      t("C’est important. Je peux l’ajouter à tes allergies : aucun plat qui en contient ne te sera proposé. Vérifie quand même les étiquettes.",
        "That matters. I can add it to your allergies: no dish containing it will be suggested. Still check the labels."),
      { actions: [{ type: "allergie", ids: allergies }] },
    );
  }
  const diet = says(/ (vegetarien\w*|vegetarian|vegan|vegetalien\w*) /) ? "vegetarien" : says(/ (pescetarien\w*|pescatarian) /) ? "pescetarien"
    : says(/ (san porc|halal|no pork|sans porc|pa de porc|pas de porc) /) ? "sans_porc" : null;
  if (diet) {
    return answer(
      t("Je peux régler ton alimentation pour que tous les plats la respectent.", "I can set your diet so that every dish respects it."),
      { actions: [{ type: "regime", valeur: diet }] },
    );
  }
  if (says(/ (masse|muscle\w*|muscu\w*|proteine|protein|bulk\w*) /)) {
    const rich = [...data.plats].sort((a, b) => b.proteines - a.proteines);
    const first = rich[0];
    return answer(
      first
        ? t(`Voici les plats les plus riches en protéines. ${first.titre} : environ ${first.proteines} g par portion, c’est une estimation.`,
          `Here are the dishes highest in protein. ${first.titre}: about ${first.proteines} g per serving, as an estimate.`)
        : t("Je n’ai pas encore de plat validé qui te convienne.", "I don’t have a checked dish that suits you yet."),
      { plats: top(rich), actions: data.objectif === "prise_de_masse" ? [] : [{ type: "objectif", valeur: "prise_de_masse" }] },
    );
  }
  if (ids.length > 0) {
    if (says(/ (n ai plu|plu de|fini|termine|out of|ran out|no more|jete) /)) {
      return answer(t(`Je peux retirer de ta cuisine : ${names(ids)}. Et l’ajouter à tes courses.`, `I can take out of your kitchen: ${names(ids)}. And add it to your shopping list.`),
        { actions: [{ type: "retirer_cuisine", ids }, { type: "ajouter_courses", ids }] });
    }
    if (says(/ (n aime pa|n aime pas|mange pa|mange pas|deteste|evite|don t like|don t eat|hate|avoid) /)) {
      return answer(t(`Compris. Je peux écarter tous les plats avec : ${saidNames}.`, `Got it. I can leave out every dish with: ${saidNames}.`),
        { actions: [{ type: "exclure", ids: [...new Set([...groups.flat(), ...carrying(mentions)])] }] });
    }
    if (says(/ (achete\w*|acheter|course|liste|buy|shopping|grocer\w*) /)) {
      return answer(t(`Je peux ajouter à tes courses : ${names(ids)}.`, `I can add to your shopping list: ${names(ids)}.`), { actions: [{ type: "ajouter_courses", ids }] });
    }
    const using = data.plats.map((p) => ({ p, hits: groups.filter((g) => g.some((id) => p.ingredients.includes(id))).length }))
      .filter((x) => x.hits > 0).sort((a, b) => b.hits - a.hits).map((x) => x.p);
    const owns = says(/ (j ai|jai|il me reste|reste|i have|i ve got|i got|left) /);
    return answer(
      using.length > 0
        ? t(`Voici des idées de plats avec : ${saidNames}.`, `Here are dish ideas with: ${saidNames}.`)
        : t(`Je n’ai pas encore de recette validée avec : ${saidNames}. Je préfère te le dire que d’en inventer une.`, `I don’t have a checked recipe with ${saidNames} yet. I’d rather tell you than make one up.`),
      { plats: top(using), actions: owns ? [{ type: "ajouter_cuisine", ids }] : [], suggestions: using.length > 0 ? [] : ideas },
    );
  }
  if (says(/ (photo|camera|picture|scanne\w*|scan) /)) {
    return answer(t("Prends ton frigo ou tes courses en photo : je reconnais les ingrédients et tu confirmes.", "Take a photo of your fridge or groceries: I spot the ingredients and you confirm."),
      { actions: [{ type: "ouvrir", valeur: "photo" }] });
  }
  const country = named(data.message, data.cuisines)[0];
  if (country) {
    const dishes = data.plats.filter((p) => p.cuisineId === country);
    return answer(
      dishes.length > 0 ? t("Bon choix ! Voici par quoi commencer.", "Good choice! Here is where to start.")
        : t("Je n’ai pas encore de plat validé pour toi dans cette cuisine, mais tu peux voir ses spécialités.", "I don’t have a checked dish for you in this cuisine yet, but you can see its specialities."),
      { plats: top(dishes), actions: [{ type: "ouvrir", valeur: `pays:${country}` }] },
    );
  }
  if (says(/ (course|shopping) /)) return answer(t("Voici ta liste de courses.", "Here is your shopping list."), { actions: [{ type: "ouvrir", valeur: "courses" }] });
  if (data.plats.length === 0) {
    return answer(t("Je n’ai pas encore de plat validé qui te convienne. Regarde les cuisines : de nouveaux plats arrivent.", "I don’t have a checked dish that suits you yet. Have a look at the cuisines: new dishes are coming."),
      { actions: [{ type: "ouvrir", valeur: "explorer" }] });
  }
  if (says(/ (rapide|vite|presse|quick|fast|hurry|minute|min) /)) {
    const limit = Number(/ (\d{2,3}) (?:min|minute) /.exec(said)?.[1] ?? 35);
    const quick = data.plats.filter((p) => p.temps <= limit);
    const fastest = [...data.plats].sort((a, b) => a.temps - b.temps);
    return answer(
      quick.length > 0 ? t(`Prêt en ${limit} minutes ou moins :`, `Ready in ${limit} minutes or less:`)
        : t(`Rien en ${limit} minutes, mais voici les plus rapides.`, `Nothing in ${limit} minutes, but here are the quickest.`),
      { plats: top(quick.length > 0 ? quick : fastest) },
    );
  }
  if (says(/ (bonjour|salut|bonsoir|allo|hello|hi|hey) /) && said.trim().split(" ").length <= 3) {
    return answer(t("Bonjour ! Dis-moi ce que tu as, ce dont tu as envie, ou le temps que tu as.", "Hi! Tell me what you have, what you feel like, or how much time you have."), { suggestions: ideas });
  }
  if (says(/ (manger|mange|cuisiner|cuisine|plat|recette|repa|diner|souper|dejeuner|faim|envie|idee|frigo|j ai|eat|cook|dish|recipe|dinner|lunch|hungry|idea|fridge|have) /)) {
    const best = data.plats[0]!;
    return answer(
      data.frigo.length === 0
        ? t("Ta cuisine est encore vide, alors voici des valeurs sûres. Une photo de ton frigo et je serai plus précis.", "Your kitchen is still empty, so here are safe bets. One photo of your fridge and I’ll be more precise.")
        : best.manquants.length === 0
          ? t(`${best.titre} : tu as tout ce qu’il faut.`, `${best.titre}: you have everything you need.`)
          : t(`Le plus proche de ce que tu as : ${best.titre}. Il te manque : ${names(best.manquants.slice(0, 3))}.`, `Closest to what you have: ${best.titre}. You’re missing ${names(best.manquants.slice(0, 3))}.`),
      {
        plats: top(data.plats),
        actions: data.frigo.length === 0 ? [{ type: "ouvrir", valeur: "photo" }]
          : best.manquants.length > 0 ? [{ type: "ajouter_courses", ids: best.manquants }] : [],
      },
    );
  }
  return answer(t("Je n’ai pas bien compris. Je parle surtout de cuisine : un ingrédient, un pays, une envie ?", "I didn’t quite get that. I mostly talk about cooking: an ingredient, a country, a craving?"), { suggestions: ideas });
}
