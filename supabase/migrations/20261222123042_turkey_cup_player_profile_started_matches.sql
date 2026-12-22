-- Türkiye Kupası player details are scoped to started fixtures only.
create function invite_ranking_private.turkey_cup_player_detail(p_player_name text,p_season text,p_week integer)
returns jsonb language sql stable security invoker set search_path='' as $$
 with target as (
   select name from public.players where name=p_player_name and coalesce(is_active,true)
 ), standings as (
   select value as ranking from jsonb_array_elements(invite_ranking_private.turkey_cup_ranking(p_season,p_week)) where value->>'player_name'=(select name from target)
 ), matches as (
   select f.id,f.week,f.home_team,f.away_team,f.kickoff,f.opportunity,
     p.home_score as predicted_home,p.away_score as predicted_away,coalesce(p.robot_applied,false) as robot_applied,
     coalesce(r.home_score,c.home_score) as score_home,coalesce(r.away_score,c.away_score) as score_away,
     case when r.fixture_id is not null then 'finished' when c.fixture_id is not null then 'live' else 'pending' end as status,
     case when p.fixture_id is not null and (r.fixture_id is not null or c.fixture_id is not null)
       then public.turkey_cup_points(p.home_score,p.away_score,coalesce(r.home_score,c.home_score),coalesce(r.away_score,c.away_score),f.opportunity) end as points
   from public.turkey_cup_fixtures f cross join target t
   left join public.turkey_cup_predictions p on p.fixture_id=f.id and p.player_name=t.name
   left join public.turkey_cup_results r on r.fixture_id=f.id
   left join public.live_score_cache c on c.competition='turkey_cup' and c.fixture_id=f.id and r.fixture_id is null
     and c.status in ('1H','HT','2H') and c.home_score between 0 and 20 and c.away_score between 0 and 20
   where f.season=p_season and (p_week is null or f.week=p_week) and f.kickoff<=now()
 )
 select jsonb_build_object('player_name',t.name,'week',p_week,'ranking',(select ranking from standings),
   'matches',coalesce((select jsonb_agg(to_jsonb(m) order by m.week,m.kickoff,m.id) from matches m),'[]'::jsonb))
 from target t
$$;
revoke all on function invite_ranking_private.turkey_cup_player_detail(text,text,integer) from public,anon,authenticated;
create function public.turkey_cup_player_profile(p_token text,p_player_name text,p_season text,p_week integer default null)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare v_viewer text; v_detail jsonb;
begin
 v_viewer:=public.friend_session_player(p_token);
 if v_viewer is null or not exists(select 1 from public.players p where p.name=v_viewer and coalesce(p.is_active,true)) then
   raise exception 'Geçerli oyuncu oturumu gerekli';
 end if;
 v_detail:=invite_ranking_private.turkey_cup_player_detail(p_player_name,p_season,p_week);
 if v_detail is null or v_detail->'ranking'='null'::jsonb then raise exception 'Oyuncu bu sıralamada bulunamadı'; end if;
 return v_detail;
end $$;
revoke all on function public.turkey_cup_player_profile(text,text,text,integer) from public,anon,authenticated;
grant execute on function public.turkey_cup_player_profile(text,text,text,integer) to anon,authenticated,service_role;
