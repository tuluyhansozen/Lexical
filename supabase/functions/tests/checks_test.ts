import { assertEquals, assertStringIncludes } from "@std/assert";
import { type Draft, hardWords, type LearningWord, problems, usedWords } from "../article/checks.ts";
import { isFormOf, isWithinLevel, wordsOf } from "../article/vocabulary.ts";

const word = (id: number, text: string, alsoSpelled?: string): LearningWord => ({
  id,
  text,
  alsoSpelled,
  example: "",
});
const words = ["study", "forecast", "garden", "colour", "stop", "bakery"].map((text, id) => word(id, text));

/** Easy sentences that together use every word above. */
const sentences = [
  "Anna studies the forecast every morning before she goes to work.",
  "Her small garden is full of colour, and she waters it when the sun is low.",
  "On the way to the station she stopped at the bakery and bought some bread.",
  "It was warm, and the people in the street were happy to talk to her.",
];
const draft = (repeats: number): Draft => ({
  title: "A morning in the garden",
  paragraphs: Array.from({ length: repeats }, () => sentences.join(" ")),
});

Deno.test("finds the word that a form belongs to", () => {
  for (
    const [form, base] of [
      ["Studies", "study"],
      ["stopped", "stop"],
      ["making", "make"],
      ["went", "go"],
      ["wives", "wife"],
      ["happily", "happy"],
      ["teacher's", "teacher"],
      ["don’t", "do"],
      ["organised", "organize"],
    ] as const
  ) {
    assertEquals(isFormOf(form, base), true, `${form} is a form of ${base}`);
  }
  assertEquals(isFormOf("string", "str"), true); // Never looked up, because "str" is no word.
  assertEquals(isFormOf("station", "state"), false);
});

Deno.test("knows which words fit a level", () => {
  assertEquals(isWithinLevel("houses", "B1"), true);
  assertEquals(isWithinLevel("cloak", "B1"), false);
  assertEquals(isWithinLevel("cloak", "C1"), true);
  assertEquals(isWithinLevel("xylophonist", "C2"), false);
});

Deno.test("splits a text into words", () => {
  assertEquals(wordsOf("It’s 20 km, isn't it? A well-known café."), [
    "It's",
    "km",
    "isn't",
    "it",
    "A",
    "well",
    "known",
    "café",
  ]);
});

Deno.test("accepts a good article and lists the forms it uses", () => {
  assertEquals(problems(draft(3), "B1", words), []);
  assertEquals(usedWords(draft(3), words).map((used) => used.forms), [
    ["studies"],
    ["forecast"],
    ["garden"],
    ["colour"],
    ["stopped"],
    ["bakery"],
  ]);
});

Deno.test("accepts both spellings of a learner's word", () => {
  assertEquals(usedWords({ title: "", paragraphs: ["What a color!"] }, [word(1, "colour", "color")]), [
    { id: 1, forms: ["color"] },
  ]);
});

Deno.test("turns down articles that are too short, too long or in one piece", () => {
  assertStringIncludes(problems(draft(1), "B1", words).join(), "at least 3 paragraphs");
  assertStringIncludes(problems(draft(1), "B1", words).join(), "between 150 and 260");
  assertStringIncludes(problems(draft(9), "B1", words).join(), "between 150 and 260");
});

Deno.test("turns down an article that leaves out the learner's words", () => {
  const others = ["mountain", "guitar", "winter", "ticket"].map((text, id) => word(100 + id, text));
  assertStringIncludes(
    problems(draft(3), "B1", [...words.slice(0, 4), ...others]).join(),
    "Missing: mountain",
  );
});

Deno.test("turns down an article with too many hard words, but not because of names", () => {
  const hard = draft(3);
  hard.paragraphs = hard.paragraphs.map((paragraph) =>
    paragraph + " The opulent exterior hid a cloak and a dagger."
  );
  assertEquals(hardWords(hard, "B1", words).slice(0, 3), ["opulent", "exterior", "cloak"]);
  assertStringIncludes(problems(hard, "B1", words).join(), "too hard for level B1");

  const names = draft(3);
  names.paragraphs = names.paragraphs.map((paragraph) =>
    paragraph + " They met Xylandra and Quentin in Ljubljana."
  );
  assertEquals(hardWords(names, "B1", words), []);
});
