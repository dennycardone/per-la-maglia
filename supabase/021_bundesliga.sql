-- Per la Maglia · 021 · Bundesliga e 2. Bundesliga
-- NON ANCORA ESEGUITO: i campionati tedeschi sono pronti ma chiusi. Eseguirlo solo quando si aprono, PRIMA di mettere BUNDESLIGA = true in index.html.
-- Tra Bundesliga e 2. Bundesliga si sale e si scende con le stesse regole delle serie italiane. Le settimane dopo le copiano da sé (lt_ensure).
begin;
create or replace function public.league_teams(l text) returns text[]
language sql immutable set search_path = public, pg_catalog as $$
  select case l
    when 'serie-a' then array['Atalanta','Bologna','Cagliari','Como','Fiorentina','Frosinone','Genoa','Inter','Juventus','Lazio','Lecce','Milan','Monza','Napoli','Parma','Roma','Sassuolo','Torino','Udinese','Venezia']
    when 'serie-b' then array['Arezzo','Ascoli','Avellino','Benevento','Carrarese','Catanzaro','Cesena','Cremonese','Empoli','Hellas Verona','Juve Stabia','Mantova','Modena','Padova','Palermo','Pisa','Sampdoria','Südtirol','Vicenza','Virtus Entella']
    when 'serie-c' then array['Bari','Casertana','Catania','Cosenza','Crotone','Foggia','Lecco','Livorno','Monopoli','Novara','Perugia','Pescara','Potenza','Pro Vercelli','Ravenna','Reggiana','Salernitana','Spezia','Treviso','Union Brescia']
    when 'bundesliga' then array['Augsburg','Bayern','Bremen','Dortmund','Elversberg','Frankfurt','Freiburg','Gladbach','Hamburg','Hoffenheim','Köln','Leipzig','Leverkusen','Mainz','Paderborn','Schalke','Stuttgart','Union Berlin']
    when 'bundesliga2' then array['Bielefeld','Bochum','Braunschweig','Cottbus','Darmstadt','Dresden','Fürth','Hannover','Heidenheim','Hertha','Kaiserslautern','Karlsruhe','Kiel','Magdeburg','Nürnberg','Osnabrück','St. Pauli','Wolfsburg']
    else array[]::text[] end
$$;
create or replace function public.valid_team(t text) returns boolean
language sql immutable set search_path = public, pg_catalog as $$
  select t = any (public.league_teams('serie-a') || public.league_teams('serie-b') || public.league_teams('serie-c') || public.league_teams('bundesliga') || public.league_teams('bundesliga2'))
$$;
alter table public.league_members drop constraint league_members_league_check;
alter table public.league_members add constraint league_members_league_check check (league in ('serie-a', 'serie-b', 'serie-c', 'bundesliga', 'bundesliga2'));
insert into public.league_members (season, league, team)
  select public.lt_ensure(now()), l, unnest(public.league_teams(l)) from unnest(array['bundesliga', 'bundesliga2']) as l on conflict do nothing;
create or replace function public.lt_moves(p_season text) returns table (team text, from_league text, to_league text)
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
  pairs(hi, lo) as (values ('serie-a', 'serie-b'), ('serie-b', 'serie-c'), ('bundesliga', 'bundesliga2')),
  k as (select hi, lo, (select least(3, count(*)) from pts where league = lo and p > 0) as n from pairs)
  select team, hi, lo from r join k on league = hi where dn <= n
  union all select team, lo, hi from r join k on league = lo where up <= n
$$;
create or replace function public.leagues_now() returns json
language plpgsql security definer set search_path = public as $$
declare s text := lt_ensure(now()); prev text;
begin
  select max(season) into prev from league_members where season < s;
  return json_build_object(
    'season', s,
    'teams', (select json_agg(json_build_array(league, team) order by league, team) from league_members where season = s),
    'start', lt_start(),
    'hist', (select json_object_agg(team, hist) from league_members where season = s),
    'moved', case when prev is null or s <= lt_start() then '[]'::json else coalesce((select json_agg(json_build_array(team, from_league, to_league)) from lt_moves(prev)), '[]'::json) end,
    'next', case when is_open(now()) or s < lt_start() then null else coalesce((select json_agg(json_build_array(team, from_league, to_league)) from lt_moves(s)), '[]'::json) end,
    'swaps', case when s < lt_start() then null else (select json_build_object(
                'ab', least(3, count(distinct team) filter (where league = 'serie-b')),
                'bc', least(3, count(distinct team) filter (where league = 'serie-c')),
                'de', least(3, count(distinct team) filter (where league = 'bundesliga2')))
              from (select g.league, g.team from games g join league_members m on m.season = s and m.team = g.team and m.league = g.league
                     where g.season = s group by g.league, g.team having sum(g.score) > 0) x) end
  );
end $$;
commit;
