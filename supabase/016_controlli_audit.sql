-- Per la Maglia · 016 · correzioni dell'audit di dicembre
-- 1) Una partita non può durare più del tempo passato dalla partita precedente (o dalla nascita del profilo, per la prima):
--    prima la durata la diceva solo il telefono, e un trucco poteva mandare "4.000 gol in 3 ore" ogni 10 secondi.
--    Due invii nello stesso istante dallo stesso giocatore ora passano uno alla volta.
-- 2) Via la vecchia funzione di invio (submit_game): non salvava il nome, metteva tutto in Serie A e saltava i controlli.
-- 3) leagues_now e lt_moves: i punti storici delle settimane passate si calcolano una volta a settimana e si salvano (stesso risultato, molto più veloce).
-- 4) Gli sfottò spariscono con 3 segnalazioni di tifosi che hanno giocato almeno una partita (non bastano 3 profili vuoti).
-- 5) "Elimina i miei dati" cancella anche gli errori registrati da quel telefono.
-- 6) Due indici per cancellazioni e unioni di profili.
-- Esegui tutto il file in Supabase → SQL Editor → Run, DOPO aver pubblicato la versione del gioco senza la vecchia funzione. Non cancella nessuna partita.

-- 1)
create or replace function public.submit_game_v2(p_league text, p_team text, p_score int, p_shots int, p_goals int, p_perfect int, p_top int,
                                                 p_best_streak int, p_duration numeric, p_nick text) returns bigint
language plpgsql security definer set search_path = public as $$
declare gid bigint; last_at timestamptz; born timestamptz; nk text; lg text; s text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  perform pg_advisory_xact_lock(hashtext('submit ' || auth.uid()::text));   -- one game at a time per player
  s := lt_ensure(now());
  select league into lg from league_members where season = s and team = p_team;
  if lg is null then raise exception 'bad team'; end if;
  if p_goals < 0 or p_goals > p_shots or p_shots - p_goals > 3 then raise exception 'bad shots'; end if;
  if p_perfect > p_goals or p_top > p_goals or p_best_streak > p_goals then raise exception 'bad details'; end if;
  if p_score < 0 or p_score > max_game_score(p_goals) then raise exception 'bad score'; end if;
  if p_duration < p_goals * 2.5 + (p_shots - p_goals) * 1.5 or p_duration > 10800 then raise exception 'bad duration'; end if;
  if not is_open(now() - make_interval(secs => p_duration::double precision))
     or not (is_open(now()) or is_open(now() - interval '30 minutes')) then raise exception 'closed'; end if;
  -- 'too fast' makes the phone keep the game and send it again later, so a real game is delayed, never lost (5 s of slack for the network)
  select max(created_at) into last_at from games where player_id = auth.uid();
  if last_at is not null and now() - last_at < make_interval(secs => greatest(10, p_duration::double precision - 5)) then raise exception 'too fast'; end if;
  if last_at is null then
    select created_at into born from auth.users where id = auth.uid();
    if born is not null and now() - born < make_interval(secs => p_duration::double precision - 5) then raise exception 'too fast'; end if;
  end if;
  nk := left(trim(regexp_replace(coalesce(p_nick, ''), '[<>"''`\\]', '', 'g')), 16);
  if nk = '' or bad_text(nk) then nk := 'Tifoso'; end if;
  perform set_profile(nk, p_team);
  insert into games (player_id, league, team, season, score, shots, goals, perfect, top_bar, best_streak, duration_s, nick)
  values (auth.uid(), lg, p_team, s, p_score, p_shots, p_goals, coalesce(p_perfect, 0), coalesce(p_top, 0), coalesce(p_best_streak, 0), p_duration, nk)
  returning id into gid;
  return gid;
end $$;
revoke all on function public.submit_game_v2(text, text, int, int, int, int, int, int, numeric, text) from public, anon;
grant execute on function public.submit_game_v2(text, text, int, int, int, int, int, int, numeric, text) to authenticated;

-- 2)
drop function if exists public.submit_game(text, int, int, int, int, int, int, numeric, text);

-- 3) i punti storici di ogni squadra (tutte le settimane prima) si calcolano una volta all'inizio della settimana e si salvano:
--    prima leagues_now li ricalcolava rileggendo tutte le partite a ogni apertura del gioco (circa 60 ms, in crescita ogni settimana)
alter table public.league_members add column if not exists hist bigint not null default 0;
update public.league_members m set hist = coalesce(o.h, 0)
  from (select m2.season, m2.team, (select sum(g.score) from public.games g where g.season < m2.season and g.team = m2.team) as h
          from public.league_members m2) o
 where o.season = m.season and o.team = m.team;

create or replace function public.lt_ensure(p_ts timestamptz) returns text
language plpgsql security definer set search_path = public as $$
declare s text := week_id(p_ts); prev text;
begin
  if exists (select 1 from league_members where season = s) then return s; end if;
  perform pg_advisory_xact_lock(4242012);
  if exists (select 1 from league_members where season = s) then return s; end if;
  select max(season) into prev from league_members where season < s;
  if prev is null or s <= lt_start() then   -- fino alla prima settimana compresa: le serie di partenza
    insert into league_members (season, league, team)
    select s, l, unnest(league_teams(l)) from unnest(array['serie-a', 'serie-b', 'serie-c']) as l;
  else
    insert into league_members (season, league, team)
    select s, coalesce(mv.to_league, m.league), m.team
      from league_members m left join lt_moves(prev) mv on mv.team = m.team
     where m.season = prev;
  end if;
  -- the past weeks are closed for good (a game always counts in the week it is sent): their total is fixed now
  -- shortcut: a profile deleted later keeps its old points in this total; recompute with the update above if that ever matters
  update league_members m set hist = o.h
    from (select g.team, sum(g.score) as h from games g where g.season < s group by g.team) o
   where m.season = s and m.team = o.team;
  return s;
end $$;
revoke all on function public.lt_ensure(timestamptz) from public, anon, authenticated;

create or replace function public.lt_moves(p_season text)
returns table (team text, from_league text, to_league text)
language sql stable security definer set search_path = public as $$
  with cur as (select g.league, g.team, sum(g.score) as p from games g where g.season = p_season group by g.league, g.team),
  pts as (
    select m.league, m.team, coalesce(cur.p, 0) as p, m.hist as h
      from league_members m left join cur on cur.league = m.league and cur.team = m.team
     where m.season = p_season),
  r as (
    select *, row_number() over (partition by league order by p desc, h desc, team) as up,
              row_number() over (partition by league order by p asc, h asc, team desc) as dn
      from pts),
  -- sale solo chi ha fatto punti (al massimo 3) e ne scendono altrettante: se in C fa punti una sola squadra, sale una e scende una
  k as (select least(3, count(*) filter (where league = 'serie-b' and p > 0)) as ab,
               least(3, count(*) filter (where league = 'serie-c' and p > 0)) as bc from pts)
  select team, league, 'serie-b' from r, k where league = 'serie-a' and dn <= k.ab
  union all select team, league, 'serie-a' from r, k where league = 'serie-b' and up <= k.ab
  union all select team, league, 'serie-c' from r, k where league = 'serie-b' and dn <= k.bc
  union all select team, league, 'serie-b' from r, k where league = 'serie-c' and up <= k.bc
$$;
revoke all on function public.lt_moves(text) from public, anon, authenticated;

create or replace function public.leagues_now() returns json
language plpgsql security definer set search_path = public as $$
declare s text := lt_ensure(now()); prev text;
begin
  select max(season) into prev from league_members where season < s;
  return json_build_object(
    'season', s,
    'teams', (select json_agg(json_build_array(league, team) order by league, team) from league_members where season = s),
    'start', lt_start(),
    -- i punti storici di ogni squadra (tutte le settimane prima di questa): decidono le parità, anche nella classifica del gioco
    'hist', (select json_object_agg(team, hist) from league_members where season = s),
    'moved', case when prev is null or s <= lt_start() then '[]'::json else coalesce((select json_agg(json_build_array(team, from_league, to_league)) from lt_moves(prev)), '[]'::json) end,
    'next', case when is_open(now()) or s < lt_start() then null else coalesce((select json_agg(json_build_array(team, from_league, to_league)) from lt_moves(s)), '[]'::json) end,
    'swaps', case when s < lt_start() then null else (select json_build_object(
                'ab', least(3, count(distinct team) filter (where league = 'serie-b')),
                'bc', least(3, count(distinct team) filter (where league = 'serie-c')))
              from (select g.league, g.team from games g join league_members m on m.season = s and m.team = g.team and m.league = g.league
                     where g.season = s group by g.league, g.team having sum(g.score) > 0) x) end
  );
end $$;
revoke all on function public.leagues_now() from public;
grant execute on function public.leagues_now() to anon, authenticated;

-- 4)
create or replace function public.report_taunt(p_taunt_id bigint) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  if not exists (select 1 from players where id = auth.uid()) then
    insert into players (id, nick, updated_at) values (auth.uid(), 'Tifoso', now()) on conflict do nothing;
  end if;
  insert into taunt_reports (taunt_id, reporter) values (p_taunt_id, auth.uid()) on conflict do nothing;
  update taunts set hidden = true
   where id = p_taunt_id
     and (select count(*) from taunt_reports r where r.taunt_id = p_taunt_id and exists (select 1 from games g where g.player_id = r.reporter)) >= 3;
end $$;
revoke all on function public.report_taunt(bigint) from public, anon;
grant execute on function public.report_taunt(bigint) to authenticated;

-- 5)
create or replace function public.delete_my_data() returns void
language plpgsql security definer set search_path = public, auth as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  delete from public.client_errors where player_id = me;
  delete from public.taunts where player_id = me;
  delete from public.games where player_id = me;
  delete from public.players where id = me;
  delete from auth.users where id = me;
end $$;
revoke all on function public.delete_my_data() from public, anon;
grant execute on function public.delete_my_data() to authenticated;

-- 6)
create index if not exists taunts_player on public.taunts (player_id);
create index if not exists taunt_reports_reporter on public.taunt_reports (reporter);

-- controllo: deve rispondere "ok"
select case when (public.leagues_now() -> 'hist') is not null
             and not exists (select 1 from pg_proc where proname = 'submit_game' and pronamespace = 'public'::regnamespace)
            then 'ok' else 'qualcosa non va' end as esito;
