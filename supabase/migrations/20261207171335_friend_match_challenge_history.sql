create function public.get_my_friend_match_challenges(p_token text)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  me_id bigint;
  result jsonb;
begin
  select id into me_id from public.players
  where name = public.friend_session_player(p_token) and is_active is true;
  if me_id is null then
    raise exception 'Devam etmek için giriş yap.' using errcode = '42501';
  end if;

  with mine as (
    select d.id, d.fixture_id,
           case when d.creator_id = me_id then d.opponent_id else d.creator_id end as rival_id
    from security_private.friend_match_challenges d
    where d.opponent_id is not null and me_id in (d.creator_id, d.opponent_id)
  ), scored as (
    select d.id, d.rival_id, rival.name as rival_name, f.kickoff,
           concat_ws(' – ', f.home_team, f.away_team) as match_name,
           r.home_score, r.away_score,
           case when r.fixture_id is not null and my_pick.home_score is not null and my_pick.away_score is not null
             then public.league_super_match_points(f.id, f.week, my_pick.home_score, my_pick.away_score, r.home_score, r.away_score)
           end as my_points,
           case when r.fixture_id is not null and rival_pick.home_score is not null and rival_pick.away_score is not null
             then public.league_super_match_points(f.id, f.week, rival_pick.home_score, rival_pick.away_score, r.home_score, r.away_score)
           end as rival_points
    from mine d
    join public.players rival on rival.id = d.rival_id
    join public.fixtures f on f.id = d.fixture_id
    left join public.results r on r.fixture_id = f.id
      and lower(r.status) in ('finished','ft','aet','pen') and r.home_score is not null and r.away_score is not null
    left join public.predictions my_pick on my_pick.fixture_id = r.fixture_id
      and my_pick.week = f.week and my_pick.player_name = (select name from public.players where id = me_id)
    left join public.predictions rival_pick on rival_pick.fixture_id = r.fixture_id
      and rival_pick.week = f.week and rival_pick.player_name = rival.name
  ), ranked as (
    select *, row_number() over (partition by rival_id order by kickoff desc nulls last, id desc) as position
    from scored
  ), pairs as (
    select rival_id, rival_name, max(kickoff) as latest_match,
           count(*) filter (where my_points > rival_points) as my_wins,
           count(*) filter (where rival_points > my_points) as rival_wins,
           jsonb_agg(jsonb_build_object(
             'match', match_name, 'kickoff', kickoff, 'home_score', home_score, 'away_score', away_score,
             'my_points', my_points, 'rival_points', rival_points
           ) order by position) filter (where position <= 10) as matches
    from ranked group by rival_id, rival_name
  )
  select coalesce(jsonb_agg(
    jsonb_build_object('rival', rival_name, 'my_wins', my_wins, 'rival_wins', rival_wins, 'matches', matches)
    order by latest_match desc nulls last, rival_name, rival_id
  ), '[]'::jsonb) into result from pairs;

  return result;
end;
$$;

revoke all on function public.get_my_friend_match_challenges(text) from public;
grant execute on function public.get_my_friend_match_challenges(text) to anon, authenticated;
