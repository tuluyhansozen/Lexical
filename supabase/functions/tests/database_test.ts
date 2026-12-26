import { assertEquals, assertRejects } from "@std/assert";
import postgres from "postgres";

/** A database in which only this file's tests run. */
const address = Deno.env.get("TEST_DATABASE");

Deno.test({ name: "the database keeps the limits", ignore: !address }, async (test) => {
  const sql = postgres(address!, { max: 10, onnotice: () => {} });
  await sql.file(new URL("stand-in-for-supabase.sql", import.meta.url));
  for (const migration of Deno.readDirSync(new URL("../../migrations", import.meta.url))) {
    await sql.file(new URL(`../../migrations/${migration.name}`, import.meta.url));
  }

  const newLearner = async () => (await sql`insert into auth.users default values returning id`)[0]!.id;
  const start = async (learner: string, wait = "7 days", mostForEveryone = 1000) =>
    (await sql`select public.start_article(${learner}, 'B1', ${wait}, 2, ${mostForEveryone}) as decision`)[0]!
      .decision;
  const finish = (id: string, state = "ready") =>
    sql`update public.articles set state = ${state} where id = ${id}`;
  const age = (id: string, time: string) =>
    sql`update public.articles set created_at = now() - ${time}::interval where id = ${id}`;

  await test.step("one article for many requests at the same time", async () => {
    const learner = await newLearner();
    const answers = await Promise.all(Array.from({ length: 10 }, () => start(learner)));
    assertEquals(answers.filter((decision) => decision.answer === "start").length, 1);
    assertEquals(answers.filter((decision) => decision.answer === "writing").length, 9);
  });

  await test.step("the same article until the wait is over", async () => {
    const learner = await newLearner();
    const { article } = await start(learner);
    await finish(article.id);
    const again = await start(learner);
    assertEquals([again.answer, again.article.id], ["current", article.id]);

    await age(article.id, "2 days");
    assertEquals((await start(learner)).answer, "current");
    assertEquals((await start(learner, "1 day")).answer, "start");
  });

  await test.step("a stopped try doesn't block the learner", async () => {
    const learner = await newLearner();
    await age((await start(learner)).article.id, "6 minutes");
    assertEquals((await start(learner)).answer, "start");
  });

  await test.step("no more tries after too many failures", async () => {
    const learner = await newLearner();
    for (let failure = 0; failure < 2; failure++) await finish((await start(learner)).article.id, "failed");
    assertEquals((await start(learner)).answer, "refused");
  });

  await test.step("a limit for everyone together", async () => {
    assertEquals((await start(await newLearner(), "7 days", 1)).answer, "refused");
  });

  await test.step("a subscription belongs to one account", async () => {
    const [first, second] = [await newLearner(), await newLearner()];
    const claim = async (learner: string) =>
      (await sql`select public.claim_subscription(${learner}, '1000') as mine`)[0]!.mine;
    assertEquals([await claim(first), await claim(second), await claim(first)], [true, false, true]);
  });

  await test.step("deleting an account removes everything", async () => {
    const learner = await newLearner();
    const { article } = await start(learner);
    await sql`insert into public.article_reports values (${article.id}, 'Wrong')`;
    await sql`select public.claim_subscription(${learner}, '2000')`;
    await sql`delete from auth.users where id = ${learner}`;
    const left = await sql`
      select id::text from public.articles where user_id = ${learner}
      union all select reason from public.article_reports where article_id = ${article.id}
      union all select original_transaction_id from public.subscriptions where user_id = ${learner}`;
    assertEquals(left.length, 0);
  });

  await test.step("an app can't reach the tables or the rules", async () => {
    const learner = await newLearner();
    for (const role of ["anon", "authenticated"]) {
      for (
        const attempt of [
          `select * from public.articles`,
          `insert into public.subscriptions values ('3000', '${learner}')`,
          `select public.start_article('${learner}', 'B1', '0 days', 9, 9999)`,
          `select public.claim_subscription('${learner}', '3000')`,
        ]
      ) {
        await assertRejects(
          () =>
            sql.begin((
              transaction,
            ) => [transaction.unsafe(`set local role ${role}`), transaction.unsafe(attempt)]),
          Error,
          "permission denied",
        );
      }
    }
  });

  await sql.end();
});
