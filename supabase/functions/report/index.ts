import { withSupabase } from "@supabase/server";
import { z } from "zod";

const requestFormat = z.object({ articleID: z.uuid(), reason: z.string().trim().min(1).max(1000) });

/** Keeps a learner's report of a bad article. Only the learner it was written for can report it. */
export default {
  fetch: withSupabase({ auth: "user" }, async (request, { supabaseAdmin: database, userClaims }) => {
    const body = requestFormat.safeParse(await request.json().catch(() => undefined));
    if (!userClaims || !body.success) return Response.json({ code: "invalid" }, { status: 400 });

    const { data: article } = await database.from("articles").select("id")
      .eq("id", body.data.articleID).eq("user_id", userClaims.id).maybeSingle().throwOnError();
    if (!article) return Response.json({ code: "not_found" }, { status: 404 });

    await database.from("article_reports")
      .upsert({ article_id: article.id, reason: body.data.reason }).throwOnError();
    return new Response(null, { status: 204 });
  }),
};
