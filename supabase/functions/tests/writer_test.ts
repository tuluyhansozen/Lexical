import Anthropic from "@anthropic-ai/sdk";
import { assertEquals, assertNotEquals, assertStringIncludes } from "@std/assert";
import { writeArticle } from "../article/writer.ts";
import { wordsWithIDs } from "../article/words.ts";
import type { LearningWord } from "../article/checks.ts";

const words: LearningWord[] = ["study", "forecast", "garden", "colour", "stop"].map((text, id) => ({
  id,
  text,
  example: `An example with ${text}.`,
}));
const paragraph =
  "Anna studies the forecast every morning before she goes to work. Her small garden is full of " +
  "colour, and she waters it when the sun is low. On the way to the station she stopped at a shop and bought " +
  "some bread. It was warm, and the people in the street were happy to talk to her.";
const good = { title: "A morning in the garden", paragraphs: [paragraph, paragraph, paragraph] };
const suitable = { isSuitable: true, reason: "" };

/** Answers each request with the next reply, and keeps the requests. */
function fakeClaude(replies: (object | "refusal")[]) {
  const requests: Anthropic.MessageCreateParams[] = [];
  const claude = new Anthropic({
    apiKey: "test",
    fetch: (_url, init) => {
      requests.push(JSON.parse(String(init?.body)));
      const reply = replies.shift();
      return Promise.resolve(Response.json({
        id: "msg",
        type: "message",
        role: "assistant",
        model: "test",
        content: reply === "refusal" ? [] : [{ type: "text", text: JSON.stringify(reply) }],
        stop_reason: reply === "refusal" ? "refusal" : "end_turn",
        usage: { input_tokens: 10, output_tokens: 5 },
      }));
    },
  });
  return { claude, requests };
}
const write = (claude: Anthropic, deadline = Date.now() + 60_000) =>
  writeArticle(claude, { level: "B1", words, interests: ["space"], earlierSubjects: [], deadline });

Deno.test("returns an article that passes at the first try", async () => {
  const { claude, requests } = fakeClaude([good, suitable]);
  const result = await write(claude);
  assertEquals(result.article?.title, good.title);
  assertEquals(result.article?.words[0], { id: 0, forms: ["studies"] });
  assertEquals(result.attempts, 1);
  assertEquals(result.usage.writer, { inputTokens: 10, outputTokens: 5 });
  assertStringIncludes(JSON.stringify(requests[0]), "An example with forecast.");
  assertStringIncludes(JSON.stringify(requests[0]), `Interest: space\\nSubject: ${result.subject}`);
});

Deno.test("tells the writer what to change", async () => {
  const { claude, requests } = fakeClaude([
    { ...good, paragraphs: [paragraph] },
    good,
    { isSuitable: false, reason: "It names a real company." },
    good,
    suitable,
  ]);
  const result = await write(claude);
  assertEquals(result.attempts, 3);
  assertEquals(result.article?.title, good.title);
  assertStringIncludes(JSON.stringify(requests[1]?.messages.at(-1)), "at least 3 paragraphs");
  assertStringIncludes(JSON.stringify(requests[3]?.messages.at(-1)), "It names a real company.");
});

Deno.test("starts again with another subject after a refusal", async () => {
  const { claude, requests } = fakeClaude(["refusal", good, suitable]);
  assertEquals((await write(claude)).attempts, 2);
  assertEquals(requests[1]?.messages.length, 1);
  assertNotEquals(requests[1]?.messages, requests[0]?.messages);
});

Deno.test("returns no article if no draft passes or time runs out", async () => {
  const short = { ...good, paragraphs: [paragraph] };
  const { claude, requests } = fakeClaude([short, short, short, short]);
  assertEquals((await write(claude)).article, undefined);
  assertEquals(requests.length, 3);
  assertEquals((await write(claude, Date.now() + 1000)).article, undefined);
  assertEquals(requests.length, 3);
});

Deno.test("finds words by their number", () => {
  const [first] = wordsWithIDs([1896, 1896, -1]);
  assertEquals(first?.text, "aware");
  assertEquals(wordsWithIDs([1896, 1896, -1]).length, 1);
});
