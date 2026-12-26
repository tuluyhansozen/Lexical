import { withSupabase } from "@supabase/server";

/** Deletes the learner's account. The database removes everything that belongs to it. */
export default {
  fetch: withSupabase({ auth: "user" }, async (request, { supabaseAdmin: database, userClaims }) => {
    if (!userClaims || request.method !== "DELETE") {
      return Response.json({ code: "invalid" }, { status: 400 });
    }
    const { error } = await database.auth.admin.deleteUser(userClaims.id);
    if (error) throw error;
    return new Response(null, { status: 204 });
  }),
};
