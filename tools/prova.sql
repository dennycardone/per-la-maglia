-- Prova di submit_game_v2, SOLO su un Postgres di prova con tutti gli script (mai sul database vero): psql -d prova -f tools/prova.sql
-- Serve una auth.uid() finta che legge current_setting('t.uid'). Alla fine annulla tutto.
\set ON_ERROR_STOP 1
begin;
create or replace function public.is_open(ts timestamptz) returns boolean language sql stable as $$ select true $$;
do $$
declare u uuid := gen_random_uuid(); a bigint; b bigint; t text; e text;
begin
  insert into auth.users (id, created_at) values (u, now() - interval '1 day');
  perform set_config('t.uid', u::text, true); t := (league_teams('serie-a'))[1];
  a := submit_game_v2('serie-a', t, 600, 4, 3, 0, 0, 3, 60, 'Prova');
  b := submit_game_v2('serie-a', t, 600, 4, 3, 0, 0, 3, 60, 'Prova');
  assert a = b, 'rimandata subito: deve tornare lo stesso numero';
  update games set created_at = now() - interval '2 hours' where id = a;
  assert submit_game_v2('serie-a', t, 600, 4, 3, 0, 0, 3, 60, 'Prova') = a, 'rimandata due ore dopo: stesso numero';
  b := submit_game_v2('serie-a', t, 601, 4, 3, 0, 0, 3, 60, 'Prova');
  assert b <> a, 'una partita diversa si salva';
  begin perform submit_game_v2('serie-a', t, 700, 4, 3, 0, 0, 3, 60, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'too fast', 'subito dopo un''altra: too fast, invece ' || e;
  begin perform submit_game_v2('serie-a', t, 999999, 4, 3, 0, 0, 3, 60, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'bad score', 'punti impossibili: bad score, invece ' || e;
  assert (select count(*) from games where player_id = u) = 2, 'devono restare 2 partite';
  raise notice 'tutto ok';
end $$;
rollback;
