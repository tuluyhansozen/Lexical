-- Only the server functions read and write these tables, so there are no
-- policies that would let an app in.

create table public.articles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users on delete cascade,
  state text not null default 'writing' check (state in ('writing', 'ready', 'failed')),
  level text not null,
  -- What it is about, so that the next articles are about something else.
  subject text,
  title text,
  paragraphs text[],
  -- The learner's words in the text: [{"id": 12, "forms": ["studies"]}]
  words jsonb,
  -- What the article cost to write, for choosing limits and prices.
  attempts int,
  usage jsonb,
  created_at timestamptz not null default now()
);
create index on public.articles (user_id, created_at desc);
create index on public.articles (created_at);

create table public.article_reports (
  article_id uuid primary key references public.articles on delete cascade,
  reason text not null check (length(reason) <= 1000),
  created_at timestamptz not null default now()
);

-- Ties each subscription to one account, so that it can't be shared.
create table public.subscriptions (
  original_transaction_id text primary key,
  user_id uuid not null references auth.users on delete cascade
);
create index on public.subscriptions (user_id);

alter table public.articles enable row level security;
alter table public.article_reports enable row level security;
alter table public.subscriptions enable row level security;
revoke all on public.articles, public.article_reports, public.subscriptions from anon, authenticated;
grant all on public.articles, public.article_reports, public.subscriptions to service_role;

-- Decides in one step whether a learner gets a new article, so that several
-- requests at the same time can't get around a limit. Answers with:
--   current   the learner has had an article within the wait; `article` holds it
--   writing   an article is being written right now
--   refused   too many failed tries, or too many articles today for everyone together
--   start     a new article may be written; `article` holds its row
create function public.start_article(
  learner uuid,
  article_level text,
  wait interval,
  most_failures int,
  most_for_everyone int
) returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  found public.articles;
begin
  perform pg_advisory_xact_lock(hashtextextended(learner::text, 0));

  -- The server gives up long before this, so the function must have been stopped.
  update public.articles set state = 'failed'
  where user_id = learner and state = 'writing' and created_at < now() - interval '5 minutes';

  if exists (select from public.articles where user_id = learner and state = 'writing') then
    return jsonb_build_object('answer', 'writing');
  end if;

  select * into found from public.articles
  where user_id = learner and state = 'ready' and created_at > now() - wait
  order by created_at desc limit 1;
  if found.id is not null then
    return jsonb_build_object('answer', 'current', 'article', to_jsonb(found));
  end if;

  if (
    select count(*) from public.articles
    where user_id = learner and state = 'failed' and created_at > now() - interval '1 day'
  ) >= most_failures or (
    select count(*) from public.articles where created_at > now() - interval '1 day'
  ) >= most_for_everyone then
    return jsonb_build_object('answer', 'refused');
  end if;

  insert into public.articles (user_id, level) values (learner, article_level) returning * into found;
  return jsonb_build_object('answer', 'start', 'article', to_jsonb(found));
end;
$$;

-- True if the subscription belongs to this learner. The first account that uses it gets it.
create function public.claim_subscription(learner uuid, transaction_id text) returns boolean
language plpgsql
set search_path = ''
as $$
begin
  insert into public.subscriptions values (transaction_id, learner) on conflict do nothing;
  return exists (
    select from public.subscriptions where original_transaction_id = transaction_id and user_id = learner
  );
end;
$$;

revoke execute on function public.start_article, public.claim_subscription from public, anon, authenticated;
grant execute on function public.start_article, public.claim_subscription to service_role;
