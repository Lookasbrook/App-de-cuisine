type Lang = "fr" | "en";

/** An amount written in a step: « 1,5 litre », « 200 ml », « 4 c. à soupe ». Never a temperature, a time or a size. */
const AMOUNT = /(?<![\p{L}\d.,]|\d\s)(\d+(?:[.,]\d+)?)\s?(litres?|L|ml|kg|g|c\. à soupe|c\. à thé|tbsp|tsp)(?![\p{L}\d])/gu;

/** The same step for more or fewer people. Mirrors `scaleStep` in lib/features/recipe/domain/step_text.dart. */
export function scaleStep(text: string, factor: number, lang: Lang): string {
  if (factor === 1) return text;
  return text.replace(AMOUNT, (_, amount: string, unit: string) => {
    const value = Number(amount.replace(",", ".")) * factor;
    if (unit === "ml" || unit === "g") return measure(value, unit, lang);
    if (unit === "kg") return measure(value * 1000, "g", lang);
    if (unit.startsWith("c.") || unit.startsWith("t")) return `${quarters(value)} ${unit}`;
    return measure(value * 1000, "ml", lang);
  });
}

function measure(value: number, unit: "g" | "ml", lang: Lang): string {
  if (value < 1000) {
    const step = value >= 100 ? 10 : value >= 20 ? 5 : 1;
    const rounded = Math.round(value / step) * step;
    if (rounded < 1000) return `${rounded || 1} ${unit}`;
  }
  const big = Math.round(value / 100) / 10;
  const number = lang === "fr" ? String(big).replace(".", ",") : String(big);
  if (unit === "g") return `${number} kg`;
  return `${number} litre${(lang === "fr" ? big >= 2 : big !== 1) ? "s" : ""}`;
}

function quarters(value: number): string {
  const n = Math.max(1, Math.round(value * 4));
  return [n >= 4 ? String(Math.floor(n / 4)) : "", ["", "¼", "½", "¾"][n % 4]!].filter(Boolean).join(" ");
}
