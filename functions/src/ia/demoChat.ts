/**
 * Ribo without a model: fixed rules over the content that chatPayload.ts shortens for Gemini, for the emulator and the development project.
 * It only ever answers with dishes and actions built from that content.
 */
export interface ChatDish {
  id: string; titre: string; cuisineId: string; temps: number; faisabilite: number; manquants: string[]; proteines: number; ingredients: string[];
  /** Cooking functions this person's kitchen lacks. */
  appareilsManquants?: string[];
}
export interface ChatContent {
  message: string;
  langue: "fr" | "en";
  /** `plats` and `ingredients`: what was shown with that answer. */
  historique: { role: "moi" | "ribo"; texte: string; plats?: string[]; ingredients?: string[] }[];
  /** Best first for this person. */
  plats: ChatDish[];
  frigo: string[];
  /** Part of `frigo` that expires within three days. */
  aUtiliserVite?: string[];
  cuisines: { id: string; noms: string[] }[];
  objectif: string;
  /** `remplacants`: what can stand in for it, for this person. */
  liste: { id: string; noms: string[]; remplacants?: string[] }[];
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
  { id: "fruits_a_coque", noms: ["noix", "fruits à coque", "amande", "noisette", "cajou", "pistache", "pacane", "pécan", "macadamia", "praliné", "walnut", "pecan", "pistachio", "hazelnut", "nut", "tree nut", "almond", "cashew"] },
  { id: "sesame", noms: ["sésame", "tahini", "tahin", "sesame"] },
  { id: "lait", noms: ["lait", "produits laitiers", "fromage", "beurre", "crème", "yogourt", "yaourt", "milk", "dairy", "cheese", "butter", "cream", "yogurt"] },
  { id: "oeufs", noms: ["œuf", "oeuf", "mayonnaise", "egg"] },
  { id: "poisson", noms: ["poisson", "thon", "saumon", "sardine", "anchois", "morue", "fish", "tuna", "salmon", "anchovy", "anchovies", "cod"] },
  { id: "crustaces_mollusques", noms: ["fruits de mer", "crustacé", "mollusque", "crevette", "homard", "crabe", "calmar", "moule", "huître", "pétoncle", "escargot", "crab", "lobster", "squid", "mussel", "oyster", "scallop", "shellfish", "seafood", "shrimp"] },
  { id: "soja", noms: ["soja", "soya", "tofu", "soy"] },
  { id: "ble", noms: ["blé", "gluten", "wheat"] },
  { id: "moutarde", noms: ["moutarde", "mustard"] },
  { id: "sulfites", noms: ["sulfite", "sulphite"] },
];

/** Everyday words that cover several ingredients of the closed list, the most usual one first. */
export const FAMILIES: { noms: [string, string]; ids: string[] }[] = [
  { noms: ["riz", "rice"], ids: ["riz_long", "riz_basmati", "riz_brise"] },
  { noms: ["poulet", "chicken"], ids: ["poulet_cuisses", "poulet_poitrine", "poulet_entier"] },
  { noms: ["bœuf", "beef"], ids: ["boeuf_ragout", "boeuf_hache"] },
  { noms: ["porc", "pork"], ids: ["porc_filet", "porc_hache"] },
  { noms: ["agneau", "lamb"], ids: ["agneau_ragout"] },
  { noms: ["poisson", "fish"], ids: ["poisson_entier", "poisson_blanc", "saumon", "thon_frais", "thon_conserve", "sardines_conserve"] },
  { noms: ["haricots", "beans"], ids: ["haricots_rouges", "haricots_blancs", "haricots_noirs"] },
  { noms: ["piment", "chili"], ids: ["piment_frais", "piment_seche"] },
  { noms: ["huile", "oil"], ids: ["huile_vegetale"] },
  { noms: ["farine", "flour"], ids: ["farine_ble"] },
];

/** First words of a title that name a kind of dish, not that dish. */
const GENERIC: Record<string, true> = { soupe: true, soup: true, sauce: true, tajine: true, tacos: true, riz: true, pâtes: true, poulet: true, salade: true, frittata: true, crêpes: true, chicken: true, beef: true, lentil: true, tomato: true, mushroom: true, zucchini: true, butter: true, peanut: true, rice: true, maple: true, egg: true, lemongrass: true, grilled: true, ragoût: true };

export function demoChat(asked: ChatContent): Answer {
  // « Une autre idée » : not the dishes already shown.
  const shown = new Set(asked.historique.flatMap((m) => m.plats ?? []));
  const others = asked.plats.filter((p) => !shown.has(p.id));
  const data = / (autre|other|another) /.test(simple(asked.message)) && others.length > 0 ? { ...asked, plats: others } : asked;
  const t = (fr: string, en: string) => (data.langue === "en" ? en : fr);
  const said = simple(data.message);
  const says = (pattern: RegExp) => pattern.test(said);
  const known = new Set(data.liste.map((i) => i.id));
  const families = new Map(FAMILIES.map((f) => [`famille:${f.noms[0]}`, { ...f, ids: f.ids.filter((id) => known.has(id)) }]).filter(([, f]) => (f as { ids: string[] }).ids.length > 0) as [string, { noms: [string, string]; ids: string[] }][]);
  const written = named(data.message, [...data.liste, ...[...families].map(([id, f]) => ({ id, noms: [...f.noms] }))]);
  // « Avec ça » : what the last photo showed.
  const seen = says(/ (avec (tout )?ca|with (thi|that|these|those|it)) /) ? asked.historique.findLast((m) => m.ingredients)?.ingredients ?? [] : [];
  const mentions = written.length > 0 ? written : seen;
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
  const saidNames = mentions.slice(0, 6).map((m) => { const f = families.get(m); return f ? f.noms[data.langue === "en" ? 1 : 0] : names([m]); }).join(", ");
  const top = (list: ChatDish[]) => list.slice(0, 3).map((p) => p.id);
  const answer = (message: string, more: Partial<Answer> = {}): Answer => ({ message, plats: [], actions: [], suggestions: [], ...more });
  const ideas = [t("Un plat rapide", "Something quick"), t("Avec ce que j’ai", "With what I have"), t("Riche en protéines", "High in protein")];

  if (says(/ (maigrir|minceur|perdre du poid|perdre du ventre|lose weight|slim|weight loss) /)) {
    return answer(
      t("Pas de régime pour maigrir ici : parles-en à un professionnel de la santé. Pour un bon plat maison, il y a le choix.",
        "No weight-loss diets here: a health professional is the right person. For a good homemade dish, there is plenty."),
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
      t("À ajouter à tes allergies ? Aucun plat qui en contient ne te sera proposé. Vérifie quand même les étiquettes.",
        "Add it to your allergies? No dish containing it will be suggested. Still check the labels."),
      { actions: [{ type: "allergie", ids: allergies }] },
    );
  }
  const diet = says(/ (vegetarien\w*|vegetarian|vegan|vegetalien\w*) /) ? "vegetarien" : says(/ (pescetarien\w*|pescatarian) /) ? "pescetarien"
    : says(/ (san porc|halal|no pork|sans porc|pa de porc|pas de porc) /) ? "sans_porc" : null;
  if (diet) {
    return answer(
      t("Confirme, et tous les plats respecteront ton alimentation.", "Confirm, and every dish will respect your diet."),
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
        : t("Pas encore de plat validé qui te convienne.", "No checked dish suits you yet."),
      { plats: top(rich), actions: data.objectif === "prise_de_masse" ? [] : [{ type: "objectif", valeur: "prise_de_masse" }] },
    );
  }
  if (written.length === 0 && says(/ (perime\w*|perdre|gaspill\w*|expir\w*|utiliser vite|use up|waste) /)) {
    const soon = data.aUtiliserVite ?? [];
    const saving = data.plats.map((p) => ({ p, hits: soon.filter((id) => p.ingredients.includes(id)).length })).filter((x) => x.hits > 0)
      .sort((a, b) => b.hits - a.hits).map((x) => x.p);
    return saving.length > 0
      ? answer(t(`À utiliser vite : ${names(soon.slice(0, 4))}.`, `To use soon: ${names(soon.slice(0, 4))}.`), { plats: top(saving) })
      : answer(t("Rien d’urgent dans ta cuisine d’après les dates notées.", "Nothing urgent in your kitchen, going by the dates noted."), { suggestions: ideas });
  }
  const replacing = says(/ (remplace\w*|remplacer|substitu\w*|a la place|replace\w*|swap|instead) /);
  const avoiding = says(/ (n aime pa|n aime pas|aime pa|mange pa|mange pas|deteste|evite|don t like|don t eat|hate|avoid) /);
  const finished = says(/ (n ai plu|plu de|fini|termine|out of|ran out|no more|jete) /);
  // A dish called by its name. « Je n’aime pas le yassa », « remplacer le citron du yassa » are not a request for it.
  const firstWord = (p: ChatDish) => p.titre.split(" ")[0]!;
  const dish = avoiding || (ids.length > 0 && (replacing || finished)) ? undefined : named(data.message, data.plats.map((p) => {
    const word = firstWord(p);
    // « Le yassa » is enough, unless the word also names a food or another dish.
    const alone = word.length > 3 && !(word.toLowerCase() in GENERIC) && named(word, [...data.liste, ...FAMILIES.map((f) => ({ id: f.noms[0], noms: [...f.noms] }))]).length === 0
      && asked.plats.filter((x) => simple(firstWord(x)) === simple(word)).length === 1;
    return { id: p.id, noms: alone ? [p.titre, word] : [p.titre] };
  }))[0];
  if (dish) {
    const p = asked.plats.find((x) => x.id === dish)!;
    if (says(/ (achete\w*|acheter|course|liste|manque|buy|shopping|grocer\w*|missing) /)) {
      return p.manquants.length === 0
        ? answer(t(`Tu as tout pour : ${p.titre}.`, `You have everything for: ${p.titre}.`), { plats: [dish] })
        : answer(t(`Ce qui te manque pour : ${p.titre}. À confirmer.`, `What you’re missing for: ${p.titre}. Confirm to add it.`), { plats: [dish], actions: [{ type: "courses_plat", valeur: dish }] });
    }
    return answer(t(`Voici : ${p.titre}.`, `Here it is: ${p.titre}.`), {
      plats: [dish],
      actions: says(/ (commence\w*|on fait|on cuisine|cuisiner|start|cook) /) ? [{ type: "ouvrir", valeur: `cuisiner:${dish}` }] : [],
    });
  }
  if (ids.length > 0) {
    if (replacing) {
      // What follows « remplacer » is what is missing; the rest of the sentence may name the dish or the idea they had.
      const after = /(?:rempla[cç]\w*|replace|swap|substitute|à la place d[eu’']|instead of)\s*(?:for\s)?(.+?)(?:\s(?:par|avec|with|by|dans|in|pour|for)\s|[?.!]|$)/i.exec(data.message)?.[1] ?? "";
      const asking = named(after, data.liste);
      const id = (asking.length > 0 ? asking : ids).find((i) => data.liste.find((x) => x.id === i)?.remplacants?.length);
      if (id) return answer(t("Des remplacements vérifiés, ceux que tu as déjà en premier.", "Checked substitutes, the ones you already have first."), { actions: [{ type: "remplacer", valeur: id }] });
      return answer(t(`Aucun remplacement vérifié pour : ${names(ids)}. L’app n’en invente pas.`, `No checked substitute for: ${names(ids)}. The app doesn’t make them up.`), { suggestions: ideas });
    }
    if (finished) {
      return answer(t(`À retirer de ta cuisine : ${names(ids)}. À ajouter à tes courses aussi ?`, `To take out of your kitchen: ${names(ids)}. Add it to your shopping list too?`),
        { actions: [{ type: "retirer_cuisine", ids }, { type: "ajouter_courses", ids }] });
    }
    if (avoiding) {
      return answer(t(`À écarter : tous les plats avec : ${saidNames}.`, `To leave out: every dish with: ${saidNames}.`),
        { actions: [{ type: "exclure", ids: [...new Set([...groups.flat(), ...carrying(mentions)])] }] });
    }
    if (says(/ (achete\w*|acheter|course|liste|buy|shopping|grocer\w*) /)) {
      return answer(t(`À ajouter à tes courses : ${names(ids)}.`, `To add to your shopping list: ${names(ids)}.`), { actions: [{ type: "ajouter_courses", ids }] });
    }
    const using = data.plats.map((p) => ({ p, hits: groups.filter((g) => g.some((id) => p.ingredients.includes(id))).length }))
      .filter((x) => x.hits > 0).sort((a, b) => b.hits - a.hits).map((x) => x.p);
    const owns = says(/ (j ai|jai|il me reste|reste|i have|i ve got|i got|left) /);
    return answer(
      using.length > 0
        ? t(`Voici des idées de plats avec : ${saidNames}.`, `Here are dish ideas with: ${saidNames}.`)
        : t(`Pas encore de recette validée avec : ${saidNames}. L’app n’en invente pas.`, `No checked recipe with ${saidNames} yet. The app doesn’t make them up.`),
      { plats: top(using), actions: owns ? [{ type: "ajouter_cuisine", ids }] : [], suggestions: using.length > 0 ? [] : ideas },
    );
  }
  if (says(/ (photo|camera|picture|scanne\w*|scan) /)) {
    return answer(t("Prends ton frigo ou tes courses en photo : l’IA reconnaît les ingrédients et tu confirmes.", "Take a photo of your fridge or groceries: the AI spots the ingredients and you confirm."),
      { actions: [{ type: "ouvrir", valeur: "photo" }] });
  }
  const country = named(data.message, data.cuisines)[0];
  if (country) {
    const dishes = data.plats.filter((p) => p.cuisineId === country);
    return answer(
      dishes.length > 0 ? t("Bon choix ! Voici par quoi commencer.", "Good choice! Here is where to start.")
        : t("Pas encore de plat validé pour toi dans cette cuisine, mais tu peux voir ses spécialités.", "No checked dish for you in this cuisine yet, but you can see its specialities."),
      { plats: top(dishes), actions: [{ type: "ouvrir", valeur: `pays:${country}` }] },
    );
  }
  if (says(/ (course|shopping) /)) return answer(t("Voici ta liste de courses.", "Here is your shopping list."), { actions: [{ type: "ouvrir", valeur: "courses" }] });
  if (data.plats.length === 0) {
    return answer(t("Pas encore de plat validé qui te convienne. Regarde les cuisines : de nouveaux plats arrivent.", "No checked dish suits you yet. Have a look at the cuisines: new dishes are coming."),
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
    return answer(t("Écris un ingrédient, une envie, ou le temps que tu as.", "Type an ingredient, a craving, or how much time you have."), { suggestions: ideas });
  }
  if (says(/ (manger|mange|cuisiner|cuisine|plat|recette|repa|diner|souper|dejeuner|faim|envie|idee|frigo|j ai|eat|cook|dish|recipe|dinner|lunch|hungry|idea|fridge|have) /)) {
    const best = data.plats[0]!;
    return answer(
      data.frigo.length === 0
        ? t("Ta cuisine est encore vide, alors voici des valeurs sûres. Une photo de ton frigo, et ce sera plus précis.", "Your kitchen is still empty, so here are safe bets. One photo of your fridge makes it more precise.")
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
  return answer(t("Rien trouvé. Essaie un ingrédient, un pays ou une envie.", "Nothing found. Try an ingredient, a country or a craving."), { suggestions: ideas });
}
