-- Türkiye Kupası: use the same unique Article 8 tie-break as other rankings.
-- Keep the cup's cutoff separate so no historical rankings in other competitions change.
create or replace function invite_ranking_private.turkey_cup_ranking(p_season text,p_week integer)
returns jsonb language sql stable security invoker set search_path='' as $fn$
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
     coalesce(sum(public.turkey_cup_points(p.home_score,p.away_score,r.home_score,r.away_score,f.opportunity)),0)::integer as points,
     count(*) filter(where p.home_score=r.home_score and p.away_score=r.away_score)::integer as exact,
     count(*) filter(where sign(p.home_score-p.away_score)=sign(r.home_score-r.away_score))::integer as correct,
     count(*)::integer as predictions
   from public.turkey_cup_predictions p
   join public.turkey_cup_fixtures f on f.id=p.fixture_id
   join public.players pl on pl.name=p.player_name and coalesce(pl.is_active,true)
   left join public.turkey_cup_results r on r.fixture_id=f.id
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
$fn$;
revoke all on function invite_ranking_private.turkey_cup_ranking(text,integer) from public,anon,authenticated;

-- Preserve the completed round's invite eligibility if a result is later corrected.
create or replace function invite_ranking_private.freeze_turkey_cup_round()
returns trigger language plpgsql security invoker set search_path='' as $fn$
declare yr text; wk integer;
begin
 select f.season,f.week into yr,wk from public.turkey_cup_fixtures f where f.id=new.fixture_id;
 insert into invite_ranking_private.completed_round_cutoffs(competition,season,week,closed_at)
 select 'turkey_cup',f.season,f.week,max(r.updated_at)
 from public.turkey_cup_fixtures f left join public.turkey_cup_results r on r.fixture_id=f.id
 where f.season=yr and f.week=wk group by f.season,f.week
 having bool_and(r.fixture_id is not null) on conflict do nothing;
 return new;
end $fn$;
revoke all on function invite_ranking_private.freeze_turkey_cup_round() from public,anon,authenticated;
grant execute on function invite_ranking_private.freeze_turkey_cup_round() to service_role;
-- Existing manual result RPC owns the write; service_role may also record results.
-- Use a definer trigger (private schema, no direct anonymous execution) for cutoff writes.
alter function invite_ranking_private.freeze_turkey_cup_round() security definer;
create trigger invite_cutoff_turkey_cup after insert or update on public.turkey_cup_results
for each row execute function invite_ranking_private.freeze_turkey_cup_round();

insert into invite_ranking_private.completed_round_cutoffs(competition,season,week,closed_at)
select 'turkey_cup',f.season,f.week,max(r.updated_at)
from public.turkey_cup_fixtures f left join public.turkey_cup_results r on r.fixture_id=f.id
group by f.season,f.week having bool_and(r.fixture_id is not null) on conflict do nothing;

CREATE OR REPLACE FUNCTION public.turkey_cup_state(p_token text, p_season text, p_week integer DEFAULT NULL::integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_player text; v_week integer; v_fixtures jsonb; v_weeks jsonb; v_ranking jsonb; v_round_ranking jsonb; v_claims integer; v_total integer;
begin
 v_player:=public.friend_session_player(p_token);
 if v_player is null or not exists(select 1 from public.players p where p.name=v_player and coalesce(p.is_active,true)) then raise exception 'Geçerli oyuncu oturumu gerekli'; end if;
 select coalesce(p_week,max(f.week)),coalesce(jsonb_agg(distinct f.week order by f.week),'[]'::jsonb) into v_week,v_weeks from public.turkey_cup_fixtures f where f.season=p_season;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'home_team',f.home_team,'away_team',f.away_team,'kickoff',f.kickoff,'opportunity',f.opportunity,'locked',now()>=f.kickoff,'predicted_home',p.home_score,'predicted_away',p.away_score,'robot_applied',coalesce(p.robot_applied,false),'real_home',r.home_score,'real_away',r.away_score,'live_home',case when c.status in ('1H','HT','2H') then c.home_score end,'live_away',case when c.status in ('1H','HT','2H') then c.away_score end,'live_status',c.status,'points',case when r.fixture_id is not null then public.turkey_cup_points(p.home_score,p.away_score,r.home_score,r.away_score,f.opportunity) end) order by f.kickoff,f.id),'[]'::jsonb),count(*) into v_fixtures,v_total
 from public.turkey_cup_fixtures f
 left join public.turkey_cup_predictions p on p.fixture_id=f.id and p.player_name=v_player
 left join public.turkey_cup_results r on r.fixture_id=f.id
 left join public.live_score_cache c on c.competition='turkey_cup' and c.fixture_id=f.id
 where f.season=p_season and f.week=v_week;
 select count(*) into v_claims from public.turkey_cup_bot_claims c join public.turkey_cup_fixtures f on f.id=c.fixture_id where f.season=p_season and f.week=v_week and c.player_name=v_player;
 select invite_ranking_private.turkey_cup_ranking(p_season,null) into v_ranking;
 select invite_ranking_private.turkey_cup_ranking(p_season,v_week) into v_round_ranking;
 return jsonb_build_object('week',v_week,'weeks',v_weeks,'fixtures',v_fixtures,'ranking',v_ranking,'round_ranking',v_round_ranking,'bot_remaining',greatest(0,(v_total*2/3)-v_claims),'player_name',v_player);
end $function$;
-- Smoke-test both views on existing data; every row must have its own consecutive rank.
do $test$
declare c record; n integer; distinct_n integer; last_rank integer;
begin
 for c in select distinct f.season, f.week from public.turkey_cup_fixtures f
 union select distinct f.season,null::integer from public.turkey_cup_fixtures f
 loop
 select count(*),count(distinct (r->>'rank')::integer),coalesce(max((r->>'rank')::integer),0)
 into n,distinct_n,last_rank
 from jsonb_array_elements(invite_ranking_private.turkey_cup_ranking(c.season,c.week)) r;
 if n<>distinct_n or n<>last_rank then raise exception 'Türkiye Kupası sıralaması tekil değil';end if;
 end loop;
end $test$;
