/**
 * Writes real articles with several Claude models, to compare them by quality, cost and time.
 * It costs money, so it is not part of the tests:
 *
 *     ANTHROPIC_API_KEY=… deno run -A tests/try-articles.ts <articles per model>
 */
import Anthropic from "@anthropic-ai/sdk";
import list from "../../../Sources/LexicalCore/Resources/words.json" with { type: "json" };
import type { ArticleLevel, LearningWord } from "../article/checks.ts";
import { interestNames } from "../article/subjects.ts";
import { wordsWithIDs } from "../article/words.ts";
import { type Usage, writeArticle, type WriterModel } from "../article/writer.ts";

/** US dollars for a million tokens, in and out. */
const prices = { opus: [4, 20], sonnet: [2, 10], haiku: [0.1, 0.5] } as const;
type Family = keyof typeof prices;

const writers: (WriterModel & { family: Family })[] = [
  { family: "opus", model: "claude-opus-5-6", effort: "low" },
  { family: "opus", model: "claude-opus-5-6", effort: "medium" },
  { family: "sonnet", model: "claude-sonnet-5-6", effort: "low" },
  { family: "sonnet", model: "claude-sonnet-5-6", effort: "medium" },
  { family: "haiku", model: "claude-haiku-5-5", effort: "medium" },
];
const levels: ArticleLevel[] = ["B1", "B2", "C1", "C2"];

const articlesPerWriter = Number(Deno.args[0] ?? 10);
const claude = new Anthropic();
// Every writer gets the same words and interests.
const tasks = Array.from({ length: articlesPerWriter }, (_, index) => {
  const level = levels[index % levels.length]!;
  return { level, words: learningWords(level), interests: [interestNames[index % interestNames.length]!] };
});

for (const { family, ...writer } of writers) {
  const results = await Promise.all(tasks.map(async (task) => {
    const start = Date.now();
    const result = await writeArticle(claude, {
      ...task,
      earlierSubjects: [],
      writer,
      deadline: start + 120_000,
    });
    const dollars = cost(result.usage.writer, family) + cost(result.usage.reviewer, "haiku");
    return { ...task, ...result, dollars, seconds: (Date.now() - start) / 1000 };
  }));

  const name = `${writer.model}, ${writer.effort} effort`;
  for (const { article, level, words, interests, subject, attempts, dollars, seconds } of results) {
    console.log(
      `\n### ${name}, ${level}, ${attempts} tries, $${dollars.toFixed(4)}, ${seconds.toFixed(0)} s`,
    );
    console.log(`Subject: ${interests}, ${subject}`);
    console.log(`Words: ${words.map((word) => word.text).join(", ")}`);
    console.log(article ? [`# ${article.title}`, ...article.paragraphs].join("\n") : "NO ARTICLE");
  }
  console.log(
    `\nSUMMARY ${name}: ${results.filter((result) => result.article).length} of ${results.length} written, ` +
      `${mean(results.map((result) => result.attempts)).toFixed(1)} tries, ` +
      `$${mean(results.map((result) => result.dollars)).toFixed(4)} and ` +
      `${mean(results.map((result) => result.seconds)).toFixed(0)} s each`,
  );
}

function learningWords(level: ArticleLevel): LearningWord[] {
  const ofLevel = list.filter((word) => word.level === level);
  return wordsWithIDs(
    Array.from({ length: 8 }, () => ofLevel[Math.floor(Math.random() * ofLevel.length)]!.id),
  );
}

function cost(usage: Usage, family: Family): number {
  const [input, output] = prices[family];
  return (usage.inputTokens * input + usage.outputTokens * output) / 1_000_000;
}

function mean(values: number[]): number {
  return values.reduce((sum, value) => sum + value, 0) / values.length;
}
