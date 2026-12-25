import { assertEquals, assertNotEquals } from "@std/assert";
import { interestNames, nextSubject } from "../article/subjects.ts";

Deno.test("takes turns between the learner's interests and doesn't repeat a subject soon", () => {
  const read: { interest: string; subject: string }[] = [];
  for (let article = 0; article < 24; article++) {
    read.unshift(nextSubject(["space", "food", "music"], read.map((topic) => topic.subject)));
  }
  assertEquals(new Set(read.map((topic) => topic.subject)).size, 24);
  for (let start = 0; start < 24; start += 3) {
    const turn = read.slice(start, start + 3).map((topic) => topic.interest);
    assertEquals(turn.toSorted(), ["food", "music", "space"]);
  }
});

Deno.test("repeats the oldest subject once all were used", () => {
  const read: string[] = [];
  for (let article = 0; article < 9; article++) read.unshift(nextSubject(["space"], read).subject);
  assertEquals(read[0], read[8]);
  assertNotEquals(read[0], read[1]);
});

Deno.test("offers everything to a learner without interests", () => {
  const read: string[] = [];
  const interests = interestNames.map(() => {
    const topic = nextSubject([], read);
    read.unshift(topic.subject);
    return topic.interest;
  });
  assertEquals(new Set(interests).size, interestNames.length);
});

Deno.test("knows the same interests as the app", async () => {
  const app = await Deno.readTextFile(
    new URL("../../../Sources/LexicalCore/Articles/Interest.swift", import.meta.url),
  );
  const names = [...app.matchAll(/^ {4}case (.+)$/gm)].flatMap((match) => match[1]!.split(", "));
  assertEquals(names, interestNames);
});
