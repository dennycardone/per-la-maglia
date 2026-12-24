-- Per la Maglia · 019 · le partite rimaste sul telefono entrano tutte insieme
-- Prima, dopo una partita accettata, la successiva doveva aspettare la propria durata: chi aveva giocato senza rete ne vedeva entrare una al minuto,
-- e se chiudeva il gioco le altre restavano sul telefono (il 24/12 è successo a un tifoso vero).
-- Ora conta la somma: nell'ultima ora (o da quando esiste il profilo) non si può aver giocato più di quel tempo. Il massimo di punti all'ora non cambia.
-- Cambia solo submit_game_v2, non tocca nessuna partita.
create or replace function public.submit_game_v2(p_league text, p_team text, p_score int, p_shots int, p_goals int, p_perfect int, p_top int,
                                                 p_best_streak int, p_duration numeric, p_nick text) returns bigint
language plpgsql security definer set search_path = public as $$
declare gid bigint; w numeric; room numeric; nk text; lg text; s text;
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
  -- the games of the last hour (or since the profile was born) cannot add up to more than that time: the ones kept on the phone go in together
  -- 'too fast' makes the phone keep the game and send it again later, so a real game is delayed, never lost (5 s of slack for the network)
  w := greatest(3600, p_duration);
  select least(w, extract(epoch from now() - created_at)) into room from auth.users where id = auth.uid();
  if p_duration + (select coalesce(sum(duration_s), 0) from games where player_id = auth.uid()
       and created_at - make_interval(secs => duration_s::double precision) > now() - make_interval(secs => w::double precision)) > room + 5 then raise exception 'too fast'; end if;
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
