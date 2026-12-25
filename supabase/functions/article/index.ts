import Anthropic from "@anthropic-ai/sdk";
import { withSupabase } from "@supabase/server";
import { z } from "zod";
import { appleRoot } from "./apple-root.ts";
import {
  hoursBetweenArticles,
  mostArticlesPerDayForEveryone,
  mostFailuresPerDay,
  secondsToWrite,
  wordsPerArticle,
} from "./limits.ts";
import { runningSubscription } from "./premium.ts";
import { interestNames } from "./subjects.ts";
import { wordsWithIDs } from "./words.ts";
import { writeArticle } from "./writer.ts";

declare const EdgeRuntime: { waitUntil(work: Promise<unknown>): void };

const requestFormat = z.object({
  level: z.enum(["B1", "B2", "C1", "C2"]),
  /** Words that the learner is learning, by their number in the app's word list. */
  wordIDs: z.array(z.int()).max(wordsPerArticle.most),
  /** What the learner likes to read about. */
  interests: z.array(z.enum(interestNames)).max(interestNames.length),
  /** Apple's proof of a Premium subscription. */
  purchase: z.string().max(20_000).optional(),
});

/**
 * Gives a signed-in learner their current article. Writes a new one if the last is old enough.
 * Asking again is always safe: it never uses up a second article.
 */
export default {
  fetch: withSupabase({ auth: "user" }, async (request, { supabaseAdmin: database, userClaims }) => {
    const learner = userClaims?.id;
    const body = requestFormat.safeParse(await request.json().catch(() => undefined));
    if (!learner || !body.success) return problem(400, "invalid");
    const { level, interests, purchase } = body.data;
    const words = wordsWithIDs(body.data.wordIDs);
    if (words.length < wordsPerArticle.fewest) return problem(400, "too_few_words");

    const hours = hoursBetweenArticles[await isPremium() ? "premium" : "free"];
    const { data: decision } = await database.rpc("start_article", {
      learner,
      article_level: level,
      wait: `${hours} hours`,
      most_failures: mostFailuresPerDay,
      most_for_everyone: mostArticlesPerDayForEveryone,
    }).throwOnError();

    switch (decision.answer) {
      case "current":
        return Response.json(answer(decision.article));
      case "writing":
        return problem(409, "writing");
      case "refused":
        return problem(429, "refused");
    }

    // Goes on when the app closes the connection. The app then gets the article when it asks again.
    const work = write(decision.article.id);
    EdgeRuntime.waitUntil(work);
    const article = await work;
    return article ? Response.json(answer(article)) : problem(502, "failed");

    async function isPremium(): Promise<boolean> {
      if (!purchase) return false;
      const appleID = Number(Deno.env.get("APPLE_APP_ID")) || undefined;
      const subscription = await runningSubscription(purchase, [appleRoot], appleID);
      if (!subscription) return false;
      const { data } = await database
        .rpc("claim_subscription", { learner, transaction_id: subscription }).throwOnError();
      return data;
    }

    async function write(id: string) {
      try {
        const { data: earlier } = await database.from("articles").select("subject")
          .eq("user_id", learner).eq("state", "ready").order("created_at", { ascending: false })
          .throwOnError();
        const { article, subject, attempts, usage } = await writeArticle(new Anthropic(), {
          level,
          words,
          interests,
          earlierSubjects: earlier.map((row) => row.subject),
          deadline: Date.now() + secondsToWrite * 1000,
        });
        const { data } = await database.from("articles")
          .update({ ...article, state: article ? "ready" : "failed", subject, attempts, usage })
          .eq("id", id).select().single().throwOnError();
        return article && data;
      } catch (error) {
        console.error("Writing an article failed:", error);
        await database.from("articles").update({ state: "failed" }).eq("id", id);
      }
    }
  }),
};

/** With the times, in milliseconds since 1970, from which the learner can get their next article. */
function answer(row: Record<string, unknown>) {
  const { id, level, title, paragraphs, words, created_at } = row;
  const after = (hours: number) => new Date(String(created_at)).getTime() + hours * 3_600_000;
  const nextAt = { free: after(hoursBetweenArticles.free), premium: after(hoursBetweenArticles.premium) };
  return { id, level, title, paragraphs, words, nextAt };
}

function problem(status: number, code: string): Response {
  return Response.json({ code }, { status });
}
