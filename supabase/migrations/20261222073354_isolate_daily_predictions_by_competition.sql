CREATE OR REPLACE FUNCTION public.get_my_daily_match_predictions(p_token text)
 RETURNS TABLE(competition text, fixture_id bigint, week integer, home_score smallint, away_score smallint)
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'extensions'
AS $function$
  with me as (
    select public.friend_session_player(p_token) as player_name
  )
  select 'super_lig'::text as competition, p.fixture_id::bigint, p.week::integer, p.home_score::smallint, p.away_score::smallint
  from public.predictions p, me
  where p.player_name = me.player_name

  union all

  select 'champions_league'::text as competition, p.fixture_id::bigint, f.week::integer, p.home_score::smallint, p.away_score::smallint
  from public.champions_league_predictions p
  join public.champions_league_fixtures f on f.id = p.fixture_id
  cross join me
  where p.player_name = me.player_name

  union all

  select 'nations_league'::text as competition, p.fixture_id::bigint, f.week::integer, p.home_score::smallint, p.away_score::smallint
  from public.nations_league_predictions p
  join public.nations_league_fixtures f on f.id = p.fixture_id
  cross join me
  where p.player_name = me.player_name
  union all
  select 'turkey_cup'::text, p.fixture_id::bigint, f.week::integer, p.home_score::smallint, p.away_score::smallint
  from public.turkey_cup_predictions p join public.turkey_cup_fixtures f on f.id=p.fixture_id cross join me
  where p.player_name=me.player_name;
$function$;

CREATE OR REPLACE FUNCTION public.get_my_daily_match_predictions_v2(p_token text) RETURNS TABLE(competition text, fixture_id bigint, week integer, home_score smallint, away_score smallint, opportunity boolean) LANGUAGE sql SECURITY DEFINER SET search_path TO 'public','pg_temp' AS $$ SELECT p.competition,p.fixture_id,p.week,p.home_score,p.away_score, coalesce(f.opportunity,false) FROM public.get_my_daily_match_predictions(p_token) p LEFT JOIN public.turkey_cup_fixtures f ON p.competition='turkey_cup' AND f.id=p.fixture_id $$;
REVOKE ALL ON FUNCTION public.get_my_daily_match_predictions_v2(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_my_daily_match_predictions_v2(text) TO anon, authenticated, service_role;
