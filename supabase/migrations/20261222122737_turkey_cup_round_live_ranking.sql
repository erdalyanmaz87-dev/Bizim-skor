-- Round rankings use manual provisional 90-minute live scores; season rankings only use official results.
CREATE OR REPLACE FUNCTION invite_ranking_private.turkey_cup_ranking(p_season text, p_week integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO ''
AS $function$
 with cutoff as (
   select coalesce(
     (select c.closed_at from invite_ranking_private.completed_round_cutoffs c
       where c.competition='turkey_cup' and c.season=p_season and c.week=p_week),
     (select max(r.updated_at) from public.turkey_cup_fixtures f
       join public.turkey_cup_results r on r.fixture_id=f.id
       where f.season=p_season and (p_week is null or f.week=p_week)),
     now()) as at
 ), invites as (
   select lower(i.inviter_name) as player_key,count(distinct lower(i.invited_name)) as invite_count
   from cutoff c cross join lateral invite_ranking_private.eligible(c.at) i
   group by lower(i.inviter_name)
 ), scored as (
   select p.player_name,pl.created_at,
     coalesce(sum(public.turkey_cup_points(p.home_score,p.away_score,coalesce(r.home_score,c.home_score),coalesce(r.away_score,c.away_score),f.opportunity)),0)::integer as points,
     count(*) filter(where p.home_score=coalesce(r.home_score,c.home_score) and p.away_score=coalesce(r.away_score,c.away_score))::integer as exact,
     count(*) filter(where sign(p.home_score-p.away_score)=sign(coalesce(r.home_score,c.home_score)-coalesce(r.away_score,c.away_score)))::integer as correct,
     count(*)::integer as predictions
   from public.turkey_cup_predictions p
   join public.turkey_cup_fixtures f on f.id=p.fixture_id
   join public.players pl on pl.name=p.player_name and coalesce(pl.is_active,true)
   left join public.turkey_cup_results r on r.fixture_id=f.id
   left join public.live_score_cache c on p_week is not null
     and c.competition='turkey_cup' and c.fixture_id=f.id
     and r.fixture_id is null and f.kickoff<=now()
     and c.status in ('1H','HT','2H')
     and c.home_score between 0 and 20 and c.away_score between 0 and 20
   where f.season=p_season and (p_week is null or f.week=p_week)
   group by p.player_name,pl.created_at
 ), ranked as (
   select s.player_name,s.points,s.exact,s.correct,s.predictions,
     row_number() over(order by s.points desc,coalesce(i.invite_count,0) desc,
       s.exact desc,s.correct desc,s.created_at asc nulls last,
       s.player_name collate "tr-TR-x-icu",s.player_name collate "C") as rank
   from scored s left join invites i on i.player_key=lower(s.player_name)
 )
 select coalesce(jsonb_agg(to_jsonb(ranked) order by rank),'[]'::jsonb) from ranked
$function$;
revoke all on function invite_ranking_private.turkey_cup_ranking(text,integer) from public,anon,authenticated;
