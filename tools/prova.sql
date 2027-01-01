-- Prova di submit_game_v2, SOLO su un Postgres di prova con tutti gli script (mai sul database vero): psql -d prova -f tools/prova.sql
-- Serve una auth.uid() finta che legge current_setting('t.uid'). Alla fine annulla tutto.
\set ON_ERROR_STOP 1
begin;
create or replace function public.is_open(ts timestamptz) returns boolean language sql stable as $$ select true $$;
do $$
declare u uuid := gen_random_uuid(); v uuid := gen_random_uuid(); a bigint; b bigint; t text; e text;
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
  -- cinque partite rimaste sul telefono senza rete entrano tutte insieme, ma in un'ora non si gioca più di un'ora
  for i in 1..5 loop perform submit_game_v2('serie-a', t, 700 + i, 4, 3, 0, 0, 3, 45, 'Prova'); end loop;
  begin perform submit_game_v2('serie-a', t, 800, 4, 3, 0, 0, 3, 3500, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'too fast', 'più di un''ora di gioco in un''ora: too fast, invece ' || e;
  -- un profilo nato da 40 secondi può aver giocato 44 secondi (5 di margine), non 88
  insert into auth.users (id, created_at) values (v, now() - interval '40 seconds'); perform set_config('t.uid', v::text, true);
  perform submit_game_v2('serie-a', t, 700, 4, 3, 0, 0, 3, 44, 'Prova');
  begin perform submit_game_v2('serie-a', t, 701, 4, 3, 0, 0, 3, 44, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'too fast', 'profilo appena nato: too fast, invece ' || e; perform set_config('t.uid', u::text, true);
  begin perform submit_game_v2('serie-a', t, 999999, 4, 3, 0, 0, 3, 60, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'bad score', 'punti impossibili: bad score, invece ' || e;
  assert (select count(*) from games where player_id = u) = 7, 'devono restare 7 partite';
  -- una sola partita inventata "da 3 ore": prima passava con 8,7 milioni
  update games set created_at = now() - interval '4 hours' where player_id = u;
  begin perform submit_game_v2('serie-a', t, 8697625, 4300, 4300, 0, 0, 4300, 10750, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e = 'bad score', 'partita da 8,7 milioni: bad score, invece ' || e;
  begin perform submit_game_v2('serie-a', t, 60000, 80, 80, 0, 0, 80, 149, 'Prova'); e := 'ok'; exception when others then e := sqlerrm; end;
  assert e <> 'ok', 'piu'' di 400 punti al secondo non passa';
  assert submit_game_v2('serie-a', t, 189641, 244, 241, 0, 0, 241, 792.3, 'Prova') > 0, 'il record vero deve passare';
  assert not bad_text('C''è un tifoso in curva') and not bad_text('Raccogliono punti') and not bad_text('Forza Montenegro'), 'frasi pulite';
  -- Bundesliga (solo se 021 è stato eseguito): la partita va nel suo campionato, chi fa punti in 2. Bundesliga sale e un'altra scende
  if array_length(league_teams('bundesliga'), 1) = 18 then
    update games set created_at = created_at - interval '3 hours' where player_id = u;
    a := submit_game_v2('bundesliga', 'Union Berlin', 602, 4, 3, 0, 0, 3, 60, 'Prova');
    assert (select league from games where id = a) = 'bundesliga', 'partita in Bundesliga';
    assert not exists (select 1 from lt_moves(week_id(now())) where from_league like 'bundes%'), 'senza punti in 2. Bundesliga nessuno si muove';
    update games set created_at = created_at - interval '3 hours' where player_id = u;
    perform submit_game_v2('bundesliga2', 'St. Pauli', 603, 4, 3, 0, 0, 3, 60, 'Prova');
    assert (select string_agg(from_league || '>' || to_league, ' ' order by from_league) from lt_moves(week_id(now())) where from_league like 'bundes%') = 'bundesliga>bundesliga2 bundesliga2>bundesliga', 'una sale e una scende';
    assert (leagues_now()->'swaps'->>'de')::int = 1, 'numero di scambi';
    perform lt_ensure(now() + interval '7 days');
    assert (select count(*) from league_members where season = week_id(now() + interval '7 days') and league = 'bundesliga') = 18, 'settimana dopo';
    assert (select league from league_members where season = week_id(now() + interval '7 days') and team = 'St. Pauli') = 'bundesliga', 'St. Pauli promosso';
    assert (select count(*) from league_members where season = week_id(now() + interval '7 days')) = 96, 'le altre serie restano';
  end if;
  assert not (select bool_or(bad_text(x)) from unnest(array['Dicke Chance','Der Ball schwankt','Marsch nach vorn','Hurra Leute','Kurz vor Schluss','Forza nazionale','Wir sind besser','Che fico questo gol','Scunthorpe']) x), 'frasi tedesche pulite';
  assert (select bool_and(bad_text(x)) from unnest(array['du Arschloch','Scheiße','SCHEISSE','H u r e n s o h n','fick dich','Wichser','verfickt','sch31ss','you dick','what a prick','you tosser']) x), 'parolacce tedesche';
  assert bad_text('sei un c.o.g.l.i.o.n.e') and bad_text('n3gro') and bad_text('che merda'), 'parolacce';
  -- copia di sicurezza: si cancella per errore e si ripristina
  perform backup.fai(); b := (select count(*) from games); delete from games;
  execute format('insert into public.games overriding system value select * from backup.games_%s b where not exists (select 1 from public.games g where g.id = b.id)', to_char(now(), 'YYYYMMDD'));
  assert (select count(*) from games) = b and b > 0, 'ripristino dalla copia';
  create table backup.games_20200101 as table games; perform backup.fai();
  assert to_regclass('backup.games_20200101') is null, 'le copie vecchie si cancellano';
  assert not has_schema_privilege('anon', 'backup', 'usage') and not has_schema_privilege('authenticated', 'backup', 'usage'), 'copie private';
  raise notice 'tutto ok';
end $$;
rollback;
