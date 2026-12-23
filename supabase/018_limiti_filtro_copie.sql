-- Per la Maglia · 018 · punti finti, filtro parolacce, copie di sicurezza
-- 1) Una partita vale al massimo 500.000 punti e 400 punti al secondo (record veri a dicembre 2026: 189.641 e 262).
--    Prima una sola partita inventata "da 3 ore" poteva portare 8,7 milioni di punti.
-- 2) Il filtro non blocca più frasi pulite come "C'è un tifoso in curva", "Raccogliono punti", "Forza Montenegro" (stesse regole nel gioco).
-- 3) Ogni notte alle 03:17 UTC una copia di partite, giocatori, sfottò, inviti e serie nello schema privato "backup" (si tengono 7 giorni),
--    e via gli errori tecnici più vecchi di 60 giorni.
-- Non cancella nessuna partita.

-- 1)
create or replace function public.submit_game_v2(p_league text, p_team text, p_score int, p_shots int, p_goals int, p_perfect int, p_top int,
                                                 p_best_streak int, p_duration numeric, p_nick text) returns bigint
language plpgsql security definer set search_path = public as $$
declare gid bigint; last_at timestamptz; born timestamptz; nk text; lg text; s text;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  perform pg_advisory_xact_lock(hashtext('submit ' || auth.uid()::text));   -- one game at a time per player
  -- the phone sends a game again when the answer got lost: same as the player's last one = already saved, give back its id
  select g.id into gid from (select * from games where player_id = auth.uid() order by created_at desc, id desc limit 1) g
   where g.team = p_team and g.score = p_score and g.shots = p_shots and g.goals = p_goals and g.perfect = coalesce(p_perfect, 0)
     and g.top_bar = coalesce(p_top, 0) and g.best_streak = coalesce(p_best_streak, 0) and g.duration_s = p_duration;
  if gid is not null then return gid; end if;
  s := lt_ensure(now());
  select league into lg from league_members where season = s and team = p_team;
  if lg is null then raise exception 'bad team'; end if;
  if p_goals < 0 or p_goals > p_shots or p_shots - p_goals > 3 then raise exception 'bad shots'; end if;
  if p_perfect > p_goals or p_top > p_goals or p_best_streak > p_goals then raise exception 'bad details'; end if;
  if p_score < 0 or p_score > max_game_score(p_goals) then raise exception 'bad score'; end if;
  -- far above the real records (189,641 in one game, 262 a second): nobody honest gets here, a fake game cannot weigh millions
  if p_score > 500000 or p_score > 400 * p_duration then raise exception 'bad score'; end if;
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
create or replace function public.bad_text(t text) returns boolean
language sql immutable set search_path = public, pg_catalog as $$
  with n as (select translate(lower(coalesce(t, '')), '0134578@$€!|', 'oieastbaseii') as s)
  select s ~ '(cazz|minchi|vaffanc|stronz|puttan|troi[ae]|merd|(^|[^c])coglion|bastard|froci|ricchion|(^|[^a-z])negr[oi]|zoccol|porcodi|porcamadon|diocan|dioporc|culatton|bocchin|pompin|fott|incul|mignott|baldracc|fuck|shit|bitch|cunt|dick|pussy|asshole|nigg|faggot|whore|slut|motherf|wank|twat|retard)'
      or regexp_replace(s, '[^a-z]', '', 'g') ~ '(cazz|minchi|vaffanc|puttan|stronz|fuck|nigg|froci|diocan|porcodi|dioporc|merda|(^|[^c])coglion)'
  from n
$$;

-- 3)
create schema if not exists backup;   -- the game's API only shows "public": nobody can read this from outside
create or replace function backup.fai() returns void
language plpgsql set search_path = '' as $$
declare t text; d text := to_char(now(), 'YYYYMMDD');
begin
  -- shortcut: whole copies, fine up to about 50 MB of games (now 5); beyond that move to the paid plan's backups
  foreach t in array array['players', 'games', 'taunts', 'referrals', 'league_members'] loop
    execute format('drop table if exists backup.%I', t || '_' || d);
    execute format('create table backup.%I as table public.%I', t || '_' || d, t);
  end loop;
  for t in select tablename from pg_catalog.pg_tables where schemaname = 'backup' and right(tablename, 8) < to_char(now() - interval '7 days', 'YYYYMMDD') loop
    execute format('drop table backup.%I', t);
  end loop;
  delete from public.client_errors where at < now() - interval '60 days';
end $$;
revoke all on function backup.fai() from public;
create extension if not exists pg_cron;
select cron.schedule('copia-di-notte', '17 3 * * *', 'select backup.fai()');
select backup.fai();   -- la prima copia, subito

-- COME SI RIPRISTINANO partite cancellate per errore (metti la data della copia buona):
-- insert into public.games overriding system value select * from backup.games_20261223 b where not exists (select 1 from public.games g where g.id = b.id);
