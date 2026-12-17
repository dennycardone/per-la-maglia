-- Per la Maglia · togli le partite registrate due volte
-- Fino a dicembre il telefono poteva inviare la stessa partita due volte se due invii partivano insieme.
-- Toglie la copia (stesso giocatore, stessa squadra, stessi punti, tiri, gol e durata, a meno di 10 secondi); tiene quella con lo sfottò, se c'è.
-- Prima esegui solo la parte "anteprima" per vederle, poi tutto il file. A dicembre 2026 erano 14, nessun vincitore di settimana cambia.
with d as (
  select case when exists (select 1 from public.taunts t where t.game_id = b.id) then a.id else b.id end as gid
    from public.games a join public.games b on b.player_id = a.player_id and b.id > a.id and b.created_at - a.created_at < interval '10 seconds'
     and a.team = b.team and a.score = b.score and a.shots = b.shots and a.goals = b.goals and a.duration_s = b.duration_s)
-- anteprima: select g.id, g.season, g.team, g.nick, g.score from public.games g where g.id in (select gid from d) order by g.id;
delete from public.games g using d where g.id = d.gid returning g.id, g.season, g.team, g.score;
