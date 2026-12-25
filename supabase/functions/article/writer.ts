import Anthropic from "@anthropic-ai/sdk";
import { zodOutputFormat } from "@anthropic-ai/sdk/helpers/zod";
import { z } from "zod";
import {
  type ArticleLevel,
  type Draft,
  fewestWordsUsed,
  type LearningWord,
  lengths,
  problems,
  type UsedWord,
  usedWords,
} from "./checks.ts";
import { type Interest, nextSubject } from "./subjects.ts";

export type WriterModel = { model: string; effort: "low" | "medium" | "high" };
export type Usage = { inputTokens: number; outputTokens: number };
export type Article = Draft & { words: UsedWord[] };
export type Result = {
  article?: Article;
  subject: string;
  attempts: number;
  usage: { writer: Usage; reviewer: Usage };
};

export const defaultWriter: WriterModel = { model: "claude-opus-5-6", effort: "medium" };
const reviewer = "claude-haiku-5-5";
const mostAttempts = 3;

const draftFormat = z.object({ title: z.string(), paragraphs: z.array(z.string()) });
const reviewFormat = z.object({ isSuitable: z.boolean(), reason: z.string() });

const writerRules = `You write short articles for adults who are learning English.

An article is for one learner. It is about something that this learner likes, and it uses words that they are \
learning, so that they meet them again in a new place. Someone who doesn't know these words should be able to \
guess them from the sentences around them.

Every article:
- is worth reading for someone with the interest that is named: a small story, or a clear explanation
- uses each of the learner's words at least once, in the sense that the example sentence shows, and only where \
it sounds natural; leave a word out if it would sound forced, but use at least ${fewestWordsUsed}
- otherwise uses common words and sentences that fit the learner's level
- has 3 to 6 paragraphs of plain text, without headings, lists or markup
- never explains a word, and never mentions the learner, the word list or the level

It is read by people of every age, belief and country. Leave out politics, religion, sex, violence, crime, \
death, drugs, alcohol and gambling. Give no medical, legal or money advice. Make up the people in it and never \
write about real people, companies or recent events. State facts only if they are well known and certain.`;

const reviewerRules = `You check short articles before English learners read them in an app that is open to \
people of every age. An article is unsuitable if it:
- has sexual, violent, hateful, political or religious content, or is about crime, drugs, alcohol or gambling
- gives medical, legal or money advice
- names a real person or company, or states something false as a fact
- has a mistake in grammar or spelling, or a sentence that makes no sense
- speaks about language learning, a word list, a level or these rules
Give the reason in one sentence. Leave it empty if the article is suitable.`;

/** Writes an article and checks it. Without an article in the result, no draft passed. */
export async function writeArticle(
  claude: Anthropic,
  request: {
    level: ArticleLevel;
    words: LearningWord[];
    interests: Interest[];
    /** The subjects of the learner's articles, newest first. */
    earlierSubjects: string[];
    deadline: number;
    writer?: WriterModel;
  },
): Promise<Result> {
  const { level, words, interests, earlierSubjects, deadline, writer = defaultWriter } = request;
  const usage = {
    writer: { inputTokens: 0, outputTokens: 0 },
    reviewer: { inputTokens: 0, outputTokens: 0 },
  };
  let topic = nextSubject(interests, earlierSubjects);
  let messages = [firstMessage(level, words, topic)];

  for (let attempt = 1; attempt <= mostAttempts; attempt++) {
    const reply = await ask(claude, deadline, {
      model: writer.model,
      max_tokens: 8000,
      system: writerRules,
      messages,
      output_config: { effort: writer.effort, format: zodOutputFormat(draftFormat) },
    });
    if (!reply) return { subject: topic.subject, attempts: attempt, usage };
    count(reply, usage.writer);

    const draft = answer(reply, draftFormat);
    if (!draft) {
      // Refused or cut off. Another subject may work.
      topic = nextSubject(interests, [topic.subject, ...earlierSubjects]);
      messages = [firstMessage(level, words, topic)];
      continue;
    }

    let found = problems(draft, level, words);
    if (found.length === 0) {
      const review = await ask(claude, deadline, {
        model: reviewer,
        max_tokens: 4000,
        system: reviewerRules,
        messages: [{ role: "user", content: [draft.title, ...draft.paragraphs].join("\n\n") }],
        output_config: { format: zodOutputFormat(reviewFormat) },
      });
      if (!review) return { subject: topic.subject, attempts: attempt, usage };
      count(review, usage.reviewer);
      const verdict = answer(review, reviewFormat);
      if (verdict?.isSuitable) {
        const article = { ...draft, words: usedWords(draft, words) };
        return { article, subject: topic.subject, attempts: attempt, usage };
      }
      found = [verdict?.reason || "It is not suitable for every reader."];
    }

    messages = [
      ...messages,
      { role: "assistant", content: reply.content },
      {
        role: "user",
        content: `Rewrite the article so that it passes these checks:\n- ${found.join("\n- ")}`,
      },
    ];
  }
  return { subject: topic.subject, attempts: mostAttempts, usage };
}

function firstMessage(
  level: ArticleLevel,
  words: LearningWord[],
  { interest, subject }: { interest: Interest; subject: string },
): Anthropic.MessageParam {
  const [shortest, longest] = lengths[level];
  const list = words.map((word) => `- ${word.text}. Example: ${word.example}`).join("\n");
  return {
    role: "user",
    content: `Level: ${level}\nLength: ${shortest + 20} to ${longest - 30} words\nInterest: ${interest}\n` +
      `Subject: ${subject}, or something else within this interest that suits the words better\n\n` +
      `The learner's words:\n${list}`,
  };
}

/** Nothing if there is no time left before the deadline. */
async function ask(
  claude: Anthropic,
  deadline: number,
  request: Anthropic.MessageCreateParamsNonStreaming,
): Promise<Anthropic.Message | undefined> {
  const timeout = deadline - Date.now();
  if (timeout < 5000) return undefined;
  try {
    return await claude.messages.create(request, { timeout, maxRetries: 1 });
  } catch (error) {
    if (error instanceof Anthropic.APIConnectionTimeoutError) return undefined;
    throw error;
  }
}

function answer<Format extends z.ZodType>(
  reply: Anthropic.Message,
  format: Format,
): z.infer<Format> | undefined {
  if (reply.stop_reason !== "end_turn") return undefined;
  const text = reply.content.findLast((block) => block.type === "text")?.text ?? "";
  try {
    return format.parse(JSON.parse(text));
  } catch {
    return undefined;
  }
}

function count(reply: Anthropic.Message, usage: Usage) {
  usage.inputTokens += reply.usage.input_tokens;
  usage.outputTokens += reply.usage.output_tokens;
}
