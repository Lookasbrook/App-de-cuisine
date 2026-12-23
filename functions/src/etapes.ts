type Lang = "fr" | "en";

const NUMBER = String.raw`\d+\s\d+\/\d+|\d+\/\d+|\d+(?:[.,]\d+)?\s?[½¼¾]?|[½¼¾]`;
/**
 * An amount written in a step: « 1,5 litre », « 200 à 300 g », « 1/2 c. à thé ». Never a temperature, a time, a size,
 * nor « 50 g par personne », which is already right for any number of people.
 */
const AMOUNT = new RegExp(
  String.raw`(?<![\p{L}\d.,/½¼¾]|\d\s)(${NUMBER})(?:(\s?[-–]\s?|\s(?:à|to|ou|or)\s)(${NUMBER}))?\s?`
  + String.raw`(litres?|[Ll]|ml|kg|g|c\. à soupe|c\. à thé|tbsp|tsp|tasses?|cups?)(?![\p{L}\d’'])`
  + String.raw`(?!\s?(?:\/|par|per|a|chacun|each)\s?(?:personne|portion|convive|person|serving|assiette|plate|bol|bowl))`,
  "gu",
);

const PARTS: Record<string, number> = { "¼": 0.25, "½": 0.5, "¾": 0.75 };

/** « 1 1/2 », « 1 ½ », « 1,5 » : 1.5. */
function read(text: string): number {
  const fraction = /^(?:(\d+)\s)?(\d+)\/(\d+)$/.exec(text.trim());
  if (fraction) return Number(fraction[1] ?? 0) + Number(fraction[2]) / Number(fraction[3]);
  const part = PARTS[text.trim().slice(-1)] ?? 0;
  const whole = text.replace(/[½¼¾]/, "").trim().replace(",", ".");
  return (whole ? Number(whole) : 0) + part;
}

/** The same step for more or fewer people. Mirrors `scaleStep` in lib/features/recipe/domain/step_text.dart. */
export function scaleStep(text: string, factor: number, lang: Lang): string {
  if (factor === 1) return text;
  return text.replace(AMOUNT, (whole, low: string, between: string | undefined, high: string | undefined, unit: string) => {
    const values = [low, ...(high === undefined ? [] : [high])].map((n) => read(n) * factor);
    if (!values.every((v) => Number.isFinite(v) && v > 0)) return whole;
    const [first, last] = values.map((v) => measure(v, unit, lang)) as [[string, string], [string, string]?];
    if (!last) return first.join(" ");
    return first[1] === last[1] || first[1] === last[1].replace(/s$/, "")
      ? `${first[0]}${between}${last.join(" ")}` : `${first.join(" ")}${between}${last.join(" ")}`;
  });
}

/** The number, then its unit. Rounded like the list of ingredients (`formatQuantity`), so that both say the same. */
function measure(value: number, unit: string, lang: Lang): [string, string] {
  if (/^(tasse|cup)/.test(unit)) return [quarters(value), (unit.startsWith("t") ? value >= 2 : value > 1) ? `${unit.replace(/s$/, "")}s` : unit.replace(/s$/, "")];
  if (/^(c\.|tbsp|tsp)/.test(unit)) return [quarters(value), unit];
  if (unit === "ml" || unit === "g") return metric(value, unit, lang);
  return unit === "kg" ? metric(value * 1000, "g", lang) : metric(value * 1000, "ml", lang);
}

function metric(value: number, unit: "g" | "ml", lang: Lang): [string, string] {
  const step = value >= 100 ? 10 : value >= 20 ? 5 : 1;
  const rounded = Math.round(value / step) * step;
  if (rounded < 1000) return [String(rounded || 1), unit];
  const big = Math.round(rounded / 10) / 100;
  const number = lang === "fr" ? String(big).replace(".", ",") : String(big);
  return [number, unit === "g" ? "kg" : `litre${(lang === "fr" ? big >= 2 : big !== 1) ? "s" : ""}`];
}

function quarters(value: number): string {
  const n = Math.max(1, Math.round(value * 4));
  return [n >= 4 ? String(Math.floor(n / 4)) : "", ["", "¼", "½", "¾"][n % 4]!].filter(Boolean).join(" ");
}
