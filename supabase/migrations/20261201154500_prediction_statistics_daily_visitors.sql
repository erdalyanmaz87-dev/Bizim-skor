create table security_private.prediction_statistics_visits (
  player_id bigint primary key references public.players(id) on delete cascade,
  opened_at timestamptz not null
);

create index prediction_statistics_visits_opened_at_idx
  on security_private.prediction_statistics_visits (opened_at desc);

alter table security_private.prediction_statistics_visits enable row level security;
revoke all on table security_private.prediction_statistics_visits from public, anon, authenticated;

create or replace function public.get_my_prediction_statistics(
  p_token text, p_competition text, p_season text
) returns table (
  fixture_id bigint, week integer, kickoff timestamptz, home_team text, away_team text,
  predicted_home integer, predicted_away integer, real_home integer, real_away integer,
  category integer, points bigint
)
language plpgsql volatile security definer set search_path = '' as $$
declare
  v_player text := public.friend_session_player(p_token);
  v_opened_at timestamptz := statement_timestamp();
  v_day_start timestamptz := date_trunc('day', v_opened_at, 'Europe/Istanbul');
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

  insert into security_private.prediction_statistics_visits as visits (player_id, opened_at)
  select p.id, v_opened_at
  from public.players p
  where p.name = v_player
    and not exists (
      select 1
      from security_private.prediction_statistics_visits existing
      where existing.player_id = p.id and existing.opened_at >= v_day_start
    )
  on conflict (player_id) do update
    set opened_at = excluded.opened_at
    where visits.opened_at < v_day_start;
end;
$$;

create function public.get_admin_prediction_statistics_visitors(p_token text)
returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_today date := (statement_timestamp() at time zone 'Europe/Istanbul')::date;
  v_day_start timestamptz := v_today::timestamp at time zone 'Europe/Istanbul';
  v_day_end timestamptz := (v_today + 1)::timestamp at time zone 'Europe/Istanbul';
begin
  if public.is_support_admin(p_token) is not true then
    raise exception 'Yetkisiz işlem' using errcode = '42501';
  end if;

  return (select jsonb_build_object(
    'day_ends_at', v_day_end,
    'players', coalesce(jsonb_agg(
      jsonb_build_object('player_name', p.name, 'opened_at', v.opened_at)
      order by v.opened_at desc, p.id
    ), '[]'::jsonb)
  )
  from security_private.prediction_statistics_visits v
  join public.players p on p.id = v.player_id
  where v.opened_at >= v_day_start and v.opened_at < v_day_end);
end;
$$;

revoke all on function public.get_admin_prediction_statistics_visitors(text) from public;
grant execute on function public.get_admin_prediction_statistics_visitors(text) to anon, authenticated;
