-- GN Math — Supabase setup
-- Paste this whole file into Supabase → SQL Editor → New query → Run.
-- It is safe to run more than once.

-- One row per game launch, kept forever. This is what "Most played" sums.
create table if not exists public.plays (
  id         bigint generated always as identity primary key,
  game_id    integer not null,
  created_at timestamptz not null default now()
);
create index if not exists plays_created_idx on public.plays (created_at);
create index if not exists plays_game_idx    on public.plays (game_id);

-- One rating per browser per game (upserted).
create table if not exists public.ratings (
  game_id    integer  not null,
  session_id text     not null,
  value      smallint not null check (value between 1 and 5),
  updated_at timestamptz not null default now(),
  primary key (game_id, session_id)
);

-- One vote per browser per game, counted from the last 7 days.
create table if not exists public.votes (
  game_id    integer not null,
  session_id text    not null,
  created_at timestamptz not null default now(),
  primary key (game_id, session_id)
);
create index if not exists votes_created_idx on public.votes (created_at);

-- Who is online right now (heartbeat every 30 seconds).
create table if not exists public.presence (
  session_id text primary key,
  last_seen  timestamptz not null default now()
);
create index if not exists presence_seen_idx on public.presence (last_seen);

-- Games added with the "+" button. The HTML lives here so every PC sees it.
create table if not exists public.custom_games (
  id         bigint generated always as identity primary key,
  name       text not null,
  author     text,
  cover      text,
  html       text not null,
  created_at timestamptz not null default now()
);
create index if not exists custom_games_created_idx on public.custom_games (created_at);

-- Row Level Security.
alter table public.plays        enable row level security;
alter table public.ratings      enable row level security;
alter table public.votes        enable row level security;
alter table public.presence     enable row level security;
alter table public.custom_games enable row level security;

-- Drop first so this file can be run again without errors.
drop policy if exists "plays read"      on public.plays;
drop policy if exists "plays insert"    on public.plays;
drop policy if exists "ratings read"    on public.ratings;
drop policy if exists "ratings insert"  on public.ratings;
drop policy if exists "ratings update"  on public.ratings;
drop policy if exists "votes read"      on public.votes;
drop policy if exists "votes insert"    on public.votes;
drop policy if exists "votes update"    on public.votes;
drop policy if exists "presence read"   on public.presence;
drop policy if exists "presence insert" on public.presence;
drop policy if exists "presence update" on public.presence;
drop policy if exists "games read"      on public.custom_games;
drop policy if exists "games insert"    on public.custom_games;
drop policy if exists "games delete"    on public.custom_games;

create policy "plays read"   on public.plays    for select to anon using (true);
create policy "plays insert" on public.plays    for insert to anon with check (true);

create policy "ratings read"   on public.ratings for select to anon using (true);
create policy "ratings insert" on public.ratings for insert to anon with check (true);
create policy "ratings update" on public.ratings for update to anon using (true) with check (true);

create policy "votes read"   on public.votes for select to anon using (true);
create policy "votes insert" on public.votes for insert to anon with check (true);
create policy "votes update" on public.votes for update to anon using (true) with check (true);

create policy "presence read"   on public.presence for select to anon using (true);
create policy "presence insert" on public.presence for insert to anon with check (true);
create policy "presence update" on public.presence for update to anon using (true) with check (true);

-- Custom games can be read by everyone and added/removed by the site.
create policy "games read"   on public.custom_games for select to anon using (true);
create policy "games insert" on public.custom_games for insert to anon with check (true);
create policy "games delete" on public.custom_games for delete to anon using (true);

-- Table privileges (Supabase usually does this already; harmless to repeat).
grant select, insert                 on public.plays        to anon;
grant select, insert, update         on public.ratings      to anon;
grant select, insert, update         on public.votes        to anon;
grant select, insert, update         on public.presence     to anon;
grant select, insert, delete         on public.custom_games to anon;
grant usage, select on all sequences in schema public to anon;

-- Aggregated counts.
-- New Supabase projects block PostgREST's count() / avg() aggregates, so the
-- site calls these small functions instead. Safe to run more than once.
create or replace function public.get_all_play_counts()
returns table (game_id integer, plays bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select p.game_id, count(*)::bigint as plays
  from public.plays p
  group by p.game_id;
$$;

create or replace function public.get_play_counts(since timestamptz)
returns table (game_id integer, plays bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select p.game_id, count(*)::bigint as plays
  from public.plays p
  where p.created_at >= since
  group by p.game_id;
$$;

create or replace function public.get_rating_summary()
returns table (game_id integer, avg numeric, ratings bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select r.game_id, avg(r.value)::numeric as avg, count(*)::bigint as ratings
  from public.ratings r
  group by r.game_id;
$$;

create or replace function public.get_vote_counts(since timestamptz)
returns table (game_id integer, votes bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select v.game_id, count(*)::bigint as votes
  from public.votes v
  where v.created_at >= since
  group by v.game_id;
$$;

create or replace function public.get_online_count(since timestamptz)
returns table (online bigint)
language sql
stable
security invoker
set search_path = public
as $$
  select count(*)::bigint as online
  from public.presence p
  where p.last_seen >= since;
$$;

grant execute on function public.get_all_play_counts()          to anon;
grant execute on function public.get_play_counts(timestamptz)    to anon;
grant execute on function public.get_rating_summary()            to anon;
grant execute on function public.get_vote_counts(timestamptz)    to anon;
grant execute on function public.get_online_count(timestamptz)   to anon;
