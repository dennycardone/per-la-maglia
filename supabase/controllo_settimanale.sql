-- Per la Maglia · controllo della settimana (solo lettura): punti sospetti, errori, copie di sicurezza
-- "sospetti": chi ha fatto più di 3 milioni in un giorno (record vero 1,5) o partite sopra i record veri.
select json_build_object(
  'giorni_sospetti', (select json_agg(x) from (select (created_at at time zone 'Europe/Rome')::date giorno, player_id, max(nick) nome, max(team) squadra, count(*) partite, sum(score) punti
     from public.games where created_at > now() - interval '8 days' group by 1, 2 having sum(score) > 3000000) x),
  'partite_sospette', (select json_agg(x) from (select id, nick, team, score, goals, duration_s, created_at from public.games
     where created_at > now() - interval '8 days' and (score > 250000 or score > 320 * duration_s) order by score desc limit 20) x),
  'partite_doppie', (select count(*) from public.games a join public.games b on b.player_id = a.player_id and b.id > a.id and b.created_at - a.created_at < interval '1 hour'
     and b.team = a.team and b.score = a.score and b.shots = a.shots and b.duration_s = a.duration_s where a.score > 1000 and b.created_at > now() - interval '8 days'),
  'errori', (select json_agg(x) from (select left(msg, 160) errore, count(*) volte, count(distinct player_id) giocatori, max(at) ultimo from public.client_errors where at > now() - interval '8 days' group by 1 order by 2 desc limit 15) x),
  'ultima_copia', (select max(right(tablename, 8)) from pg_tables where schemaname = 'backup'),
  'partite_settimana', (select count(*) from public.games where created_at > now() - interval '7 days'),
  'giocatori_settimana', (select count(distinct player_id) from public.games where created_at > now() - interval '7 days')
) as controllo;
