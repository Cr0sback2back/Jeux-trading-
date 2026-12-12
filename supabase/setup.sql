-- BourseLab : base de données des comptes en ligne (à coller une seule fois dans Supabase → SQL Editor → Run)

-- Une ligne par joueur : sa partie complète + quelques chiffres pour le classement
create table if not exists public.games (
  user_id uuid primary key references auth.users (id) on delete cascade,
  pseudo text not null check (char_length(pseudo) between 3 and 20),
  data jsonb not null,
  value numeric not null default 0,
  start numeric not null default 10000,
  perf numeric not null default 0,
  updated_at timestamptz not null default now()
);

alter table public.games enable row level security;

-- Chaque joueur ne peut lire et modifier QUE sa propre partie
drop policy if exists "lire sa partie" on public.games;
create policy "lire sa partie" on public.games for select to authenticated using (auth.uid() = user_id);
drop policy if exists "creer sa partie" on public.games;
create policy "creer sa partie" on public.games for insert to authenticated with check (auth.uid() = user_id);
drop policy if exists "modifier sa partie" on public.games;
create policy "modifier sa partie" on public.games for update to authenticated using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Classement public : seulement le pseudo et les résultats (pas le détail des parties)
create or replace view public.leaderboard as
  select pseudo, perf, value, updated_at from public.games;
grant select on public.leaderboard to anon, authenticated;
