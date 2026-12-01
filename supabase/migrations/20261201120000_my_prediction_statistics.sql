create or replace function public.get_my_prediction_statistics(
  p_token text, p_competition text, p_season text
) returns table (
  fixture_id bigint, week integer, kickoff timestamptz, home_team text, away_team text,
  predicted_home integer, predicted_away integer, real_home integer, real_away integer,
  category integer, points bigint
)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_player text := public.friend_session_player(p_token);
begin
  if v_player is null then
    raise exception 'Oturum geçersiz veya süresi dolmuş';
  end if;
  case p_competition
    when 'super_lig' then
      return query
      select f.id, f.week, f.kickoff, f.home_team, f.away_team,
        p.home_score, p.away_score, r.home_score, r.away_score,
        public.prediction_base_points_v2(p.home_score,p.away_score,r.home_score,r.away_score)::integer,
        public.league_super_match_points(f.id,f.week,p.home_score,p.away_score,r.home_score,r.away_score)
      from public.predictions p
      join public.fixtures f on f.id=p.fixture_id
      join public.results r on r.fixture_id=f.id
      where p.player_name=v_player and f.season=p_season and f.kickoff<=now()
        and p.home_score is not null and p.away_score is not null
        and r.home_score is not null and r.away_score is not null
        and lower(r.status) in ('finished','ft','aet','pen')
      order by f.kickoff desc, f.id desc;
    when 'champions_league' then
      return query
      select f.id, f.week, f.kickoff, f.home_team, f.away_team,
        p.home_score::integer, p.away_score::integer, r.home_score::integer, r.away_score::integer,
        public.prediction_base_points_v2(p.home_score::integer,p.away_score::integer,r.home_score::integer,r.away_score::integer)::integer,
        public.champions_match_points(f.id,p.home_score,p.away_score,r.home_score,r.away_score)
      from public.champions_league_predictions p
      join public.champions_league_fixtures f on f.id=p.fixture_id
      join public.champions_league_results r on r.fixture_id=f.id
      where p.player_name=v_player and f.season=p_season and f.kickoff<=now()
        and p.home_score is not null and p.away_score is not null
        and r.home_score is not null and r.away_score is not null
      order by f.kickoff desc, f.id desc;
    else raise exception 'Geçersiz turnuva';
  end case;
end;
$$;

revoke all on function public.get_my_prediction_statistics(text,text,text) from public;
grant execute on function public.get_my_prediction_statistics(text,text,text) to anon, authenticated;
