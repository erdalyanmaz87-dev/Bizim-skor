create or replace function public.get_my_friend_match_challenges(p_token text)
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
    where me_id in (d.creator_id, d.opponent_id)
  ), scored as (
    select d.id, d.rival_id, rival.name as rival_name, f.kickoff,
           concat_ws(' – ', f.home_team, f.away_team) as match_name,
           r.home_score, r.away_score,
           case when d.rival_id is null then coalesce(statement_timestamp() < (
             select min(w.kickoff) from public.fixtures w
             where w.season is not distinct from f.season and w.week = f.week
           ), false) end as invite_open,
           case when r.fixture_id is not null and my_pick.home_score is not null and my_pick.away_score is not null
             then public.league_super_match_points(f.id, f.week, my_pick.home_score, my_pick.away_score, r.home_score, r.away_score)
           end as my_points,
           case when r.fixture_id is not null and rival_pick.home_score is not null and rival_pick.away_score is not null
             then public.league_super_match_points(f.id, f.week, rival_pick.home_score, rival_pick.away_score, r.home_score, r.away_score)
           end as rival_points
    from mine d
    left join public.players rival on rival.id = d.rival_id
    join public.fixtures f on f.id = d.fixture_id
    left join public.results r on r.fixture_id = f.id and d.rival_id is not null
      and lower(r.status) in ('finished','ft','aet','pen') and r.home_score is not null and r.away_score is not null
    left join public.predictions my_pick on my_pick.fixture_id = r.fixture_id
      and my_pick.week = f.week and my_pick.player_name = (select name from public.players where id = me_id)
    left join public.predictions rival_pick on rival_pick.fixture_id = r.fixture_id
      and rival_pick.week = f.week and rival_pick.player_name = rival.name
    where d.rival_id is not null or (
      -- Once a later week starts, a postponed match cannot keep old invites visible.
      not exists (
        select 1 from public.fixtures later
        where later.season is not distinct from f.season
          and later.week > f.week and later.kickoff <= statement_timestamp()
      )
      and exists (
        select 1 from public.fixtures current_week
        where current_week.season is not distinct from f.season and current_week.week = f.week
          and not exists (
            select 1 from public.results completed
            where completed.fixture_id = current_week.id
              and lower(completed.status) in ('finished','ft','aet','pen')
              and completed.home_score is not null and completed.away_score is not null
          )
      )
    )
  ), pairs as (
    select rival_id, rival_name, max(kickoff) as latest_match,
           count(*) filter (where my_points > rival_points) as my_wins,
           count(*) filter (where rival_points > my_points) as rival_wins,
           jsonb_agg(jsonb_build_object(
             'id', id, 'open', invite_open, 'match', match_name, 'kickoff', kickoff, 'home_score', home_score, 'away_score', away_score,
             'my_points', my_points, 'rival_points', rival_points
           ) order by kickoff desc nulls last, id desc) as matches
    from scored group by rival_id, rival_name
  )
  select coalesce(jsonb_agg(
    jsonb_build_object('rival', rival_name, 'my_wins', my_wins, 'rival_wins', rival_wins, 'matches', matches)
    order by latest_match desc nulls last, rival_name, rival_id
  ), '[]'::jsonb) into result from pairs;

  return result;
end;
$$;
