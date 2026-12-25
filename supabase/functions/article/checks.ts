import { isFormOf, isListed, isWithinLevel, type Level, wordsOf } from "./vocabulary.ts";

/** A word the learner is learning. */
export type LearningWord = { id: number; text: string; alsoSpelled?: string; example: string };
export type Draft = { title: string; paragraphs: string[] };
/** Where the article uses a word: every form of it that appears in the text. */
export type UsedWord = { id: number; forms: string[] };

export type ArticleLevel = Exclude<Level, "A1" | "A2">;

/** The number of words in an article, from the shortest to the longest allowed. */
export const lengths: Record<ArticleLevel, [number, number]> = {
  B1: [150, 260],
  B2: [180, 320],
  C1: [220, 380],
  C2: [240, 420],
};
export const fewestWordsUsed = 5;
const mostHardWords = 0.05;

/** The words of the learner that a draft uses. */
export function usedWords(draft: Draft, words: LearningWord[]): UsedWord[] {
  const forms = [...new Set(draft.paragraphs.flatMap(wordsOf))];
  return words
    .map((word) => ({ id: word.id, forms: forms.filter((form) => isWord(form, word)) }))
    .filter((used) => used.forms.length > 0);
}

/** What is wrong with a draft, in words that the writer can act on. Empty if it passes. */
export function problems(draft: Draft, level: ArticleLevel, words: LearningWord[]): string[] {
  const found: string[] = [];
  const text = draft.paragraphs.flatMap(wordsOf);
  const [shortest, longest] = lengths[level];

  if (wordsOf(draft.title).length === 0 || draft.title.length > 80) {
    found.push("The title must have between 1 and 80 characters.");
  }
  if (draft.paragraphs.length < 3 || draft.paragraphs.some((paragraph) => paragraph.trim() === "")) {
    found.push("The article needs at least 3 paragraphs, none of them empty.");
  }
  if (text.length < shortest || text.length > longest) {
    found.push(`It has ${text.length} words. It must have between ${shortest} and ${longest}.`);
  }

  const used = new Set(usedWords(draft, words).map((word) => word.id));
  if (used.size < fewestWordsUsed) {
    const missing = words.filter((word) => !used.has(word.id)).map((word) => word.text);
    found.push(`It uses only ${used.size} of the learner's words. Missing: ${missing.join(", ")}.`);
  }

  const hard = hardWords(draft, level, words);
  const allowed = Math.floor(text.length * mostHardWords);
  if (hard.length > allowed) {
    found.push(
      `${hard.length} words are too hard for level ${level}, and at most ${allowed} may be. ` +
        `Replace most of these with simpler ones: ${[...new Set(hard)].join(", ")}.`,
    );
  }
  return found;
}

/** Every use of a word above the learner's level. Names and the learner's own words don't count. */
export function hardWords(draft: Draft, level: ArticleLevel, words: LearningWord[]): string[] {
  return draft.paragraphs.flatMap((paragraph) =>
    sentencesOf(paragraph).flatMap((sentence) =>
      wordsOf(sentence).filter((form, index) =>
        !isName(form, index === 0) &&
        !isWithinLevel(form, level) &&
        !words.some((word) => isWord(form, word))
      )
    )
  );
}

function sentencesOf(paragraph: string): string[] {
  return paragraph.split(/(?<=[.!?]["”']?)\s+/);
}

/** The first word of a sentence always has a capital, so there only an unlisted word is taken for a name. */
function isName(form: string, startsSentence: boolean): boolean {
  return /^\p{Lu}/u.test(form) && !(startsSentence && isListed(form));
}

function isWord(form: string, word: LearningWord): boolean {
  return isFormOf(form, word.text) || (word.alsoSpelled !== undefined && isFormOf(form, word.alsoSpelled));
}
