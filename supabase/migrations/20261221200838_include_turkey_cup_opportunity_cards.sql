-- Include the existing Turkish Cup opportunity flag in the shared match-card API.
CREATE OR REPLACE FUNCTION public.get_opportunity_match_cards()
 RETURNS TABLE(competition text, fixture_id bigint, season text, week integer, home_team text, away_team text, kickoff timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
WITH all_fixtures AS (
 SELECT 'super_lig'::text competition,f.id,f.season,f.week,f.home_team,f.away_team,f.kickoff FROM public.fixtures f
 UNION ALL SELECT 'champions_league',f.id,f.season,f.week,f.home_team,f.away_team,f.kickoff FROM public.champions_league_fixtures f
 UNION ALL SELECT 'nations_league',f.id,f.season,f.week,f.home_team,f.away_team,f.kickoff FROM public.nations_league_fixtures f
), cards AS (
 SELECT f.competition,f.id,f.season,f.week,f.home_team,f.away_team,f.kickoff
 FROM all_fixtures f JOIN public.opportunity_matches o ON o.competition=f.competition AND o.fixture_id=f.id
 WHERE o.show_in_menu AND f.season=(SELECT max(latest.season) FROM all_fixtures latest WHERE latest.competition=f.competition)
 UNION ALL
 SELECT 'turkey_cup',f.id,f.season,f.week,f.home_team,f.away_team,f.kickoff
 FROM public.turkey_cup_fixtures f
 WHERE f.opportunity AND f.season=(SELECT max(latest.season) FROM public.turkey_cup_fixtures latest)
)
SELECT c.competition,c.id,c.season,c.week,c.home_team,c.away_team,c.kickoff FROM cards c
ORDER BY c.kickoff,c.competition,c.id
$function$;