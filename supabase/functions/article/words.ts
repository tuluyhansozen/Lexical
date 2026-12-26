import type { LearningWord } from "./checks.ts";
// The app's own word list. The app sends only the numbers of words, so no
// text from a phone ever reaches the writer.
import list from "../../../Sources/LexicalCore/Resources/words.json" with { type: "json" };

type ListedWord = { id: number; text: string; alsoSpelled?: string; examples: { text: string }[] };

const wordsByID = new Map(
  (list as ListedWord[]).map((word): [number, LearningWord] => [word.id, {
    id: word.id,
    text: word.text,
    alsoSpelled: word.alsoSpelled,
    example: word.examples[0]?.text ?? "",
  }]),
);

/** Leaves out numbers that aren't in the list, and repeated ones. */
export function wordsWithIDs(ids: number[]): LearningWord[] {
  return [...new Set(ids)].flatMap((id) => wordsByID.get(id) ?? []);
}
