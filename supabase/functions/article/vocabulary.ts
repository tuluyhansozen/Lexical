import { irregularForms } from "./irregular.ts";
import listedWords from "./levels.json" with { type: "json" };

export const levels = ["A1", "A2", "B1", "B2", "C1", "C2"] as const;
export type Level = (typeof levels)[number];

/** The position of each listed word's level. A word with several uses has its easiest level. */
const levelOfWord = new Map<string, number>();
levels.forEach((level, index) => {
  for (const word of listedWords[level]) levelOfWord.set(word, index);
});

/** The words of a text as they stand there, without numbers and punctuation. */
export function wordsOf(text: string): string[] {
  return text.replaceAll("’", "'").match(/\p{L}+(?:'\p{L}+)*/gu) ?? [];
}

/** Whether the learner can be expected to know the word at this level. */
export function isWithinLevel(form: string, level: Level): boolean {
  const highest = levels.indexOf(level);
  return dictionaryForms(form).some((word) => (levelOfWord.get(word) ?? Infinity) <= highest);
}

/** Whether the published lists have the word at any level. */
export function isListed(form: string): boolean {
  return isWithinLevel(form, "C2");
}

/** Whether `form` is `word` or one of its forms, such as "studies" for "study". */
export function isFormOf(form: string, word: string): boolean {
  return dictionaryForms(form).includes(word.toLowerCase());
}

const contractions: [RegExp, string][] = [
  [/^won't$/, "will"],
  [/^can't$/, "can"],
  [/^shan't$/, "shall"],
  [/n't$/, ""],
  [/'(?:s|re|ve|ll|d|m)$/, ""],
  [/s'$/, "s"],
];

/** Endings and what may stand in their place in a dictionary. */
const endings: [RegExp, string[]][] = [
  [/ies$/, ["y", "ie"]],
  [/ves$/, ["f", "fe", "ve"]],
  [/es$/, ["", "e"]],
  [/s$/, [""]],
  [/ied$/, ["y", "ie"]],
  [/ed$/, ["", "e"]],
  [/ying$/, ["y", "ie"]],
  [/ing$/, ["", "e"]],
  [/ier$/, ["y"]],
  [/er$/, ["", "e"]],
  [/iest$/, ["y"]],
  [/est$/, ["", "e"]],
  [/ily$/, ["y"]],
  [/ically$/, ["ic", "ical"]],
  [/bly$/, ["ble"]],
  [/ly$/, ["", "e"]],
];

/** Every word that `form` could be a form of. Some are not real words, so look them up. */
function dictionaryForms(form: string): string[] {
  let base = form.toLowerCase().replaceAll("’", "'");
  for (const [pattern, replacement] of contractions) {
    if (pattern.test(base)) {
      base = base.replace(pattern, replacement);
      break;
    }
  }
  const found = new Set([base, ...(irregularForms.get(base) ?? [])]);
  for (const [ending, replacements] of endings) {
    if (!ending.test(base)) continue;
    for (const replacement of replacements) {
      const word = base.replace(ending, replacement);
      if (word.length < 2) continue;
      found.add(word);
      // "stopped" is a form of "stop".
      if (/([b-df-hj-np-tv-z])\1$/.test(word)) found.add(word.slice(0, -1));
    }
  }
  for (const word of [...found]) for (const spelling of americanSpellings(word)) found.add(spelling);
  return [...found];
}

/** The published lists mostly use American spelling. */
function americanSpellings(word: string): string[] {
  return [
    word.replace(/our/, "or"),
    word.replace(/is(e|ation)$/, "iz$1"),
    word.replace(/yse$/, "yze"),
    word.replace(/tre$/, "ter"),
    word.replace(/ogue$/, "og"),
  ].filter((spelling) => spelling !== word);
}
