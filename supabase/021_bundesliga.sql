-- Per la Maglia · 021 · Bundesliga
-- NON ANCORA ESEGUITO: la Bundesliga è pronta ma chiusa. Eseguirlo solo quando si apre, PRIMA di mettere BUNDESLIGA = true in index.html.
-- La Bundesliga sta da sola: nessuno sale e nessuno scende (lt_moves guarda solo Serie A, B e C). Le settimane dopo la copiano da sé (lt_ensure).
begin;
create or replace function public.league_teams(l text) returns text[]
language sql immutable set search_path = public, pg_catalog as $$
  select case l
    when 'serie-a' then array['Atalanta','Bologna','Cagliari','Como','Fiorentina','Frosinone','Genoa','Inter','Juventus','Lazio','Lecce','Milan','Monza','Napoli','Parma','Roma','Sassuolo','Torino','Udinese','Venezia']
    when 'serie-b' then array['Arezzo','Ascoli','Avellino','Benevento','Carrarese','Catanzaro','Cesena','Cremonese','Empoli','Hellas Verona','Juve Stabia','Mantova','Modena','Padova','Palermo','Pisa','Sampdoria','Südtirol','Vicenza','Virtus Entella']
    when 'serie-c' then array['Bari','Casertana','Catania','Cosenza','Crotone','Foggia','Lecco','Livorno','Monopoli','Novara','Perugia','Pescara','Potenza','Pro Vercelli','Ravenna','Reggiana','Salernitana','Spezia','Treviso','Union Brescia']
    when 'bundesliga' then array['Augsburg','Bayern','Bremen','Dortmund','Elversberg','Frankfurt','Freiburg','Gladbach','Hamburg','Hoffenheim','Köln','Leipzig','Leverkusen','Mainz','Paderborn','Schalke','Stuttgart','Union Berlin']
    else array[]::text[] end
$$;
create or replace function public.valid_team(t text) returns boolean
language sql immutable set search_path = public, pg_catalog as $$
  select t = any (public.league_teams('serie-a') || public.league_teams('serie-b') || public.league_teams('serie-c') || public.league_teams('bundesliga'))
$$;
alter table public.league_members drop constraint league_members_league_check;
alter table public.league_members add constraint league_members_league_check check (league in ('serie-a', 'serie-b', 'serie-c', 'bundesliga'));
insert into public.league_members (season, league, team)
  select public.lt_ensure(now()), 'bundesliga', unnest(public.league_teams('bundesliga')) on conflict do nothing;
commit;
