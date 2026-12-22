CREATE OR REPLACE FUNCTION public.get_today_live_match_cards(p_now timestamp with time zone DEFAULT now())
 RETURNS TABLE(competition text, fixture_id bigint, home_team text, away_team text, kickoff timestamp with time zone, status text, elapsed smallint, home_score smallint, away_score smallint, fetched_at timestamp with time zone, exact_players text[], correct_players text[])
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with all_fixtures as (
    select 'super_lig'::text as competition, f.id as fixture_id, f.home_team, f.away_team, f.kickoff, r.status as result_status, r.home_score as result_home_score, r.away_score as result_away_score, r.updated_at as result_updated_at
    from public.fixtures f left join public.results r on r.fixture_id=f.id
    union all
    select 'champions_league'::text, f.id, f.home_team, f.away_team, f.kickoff, case when r.fixture_id is not null then 'finished'::text end, r.home_score, r.away_score, r.updated_at
    from public.champions_league_fixtures f left join public.champions_league_results r on r.fixture_id=f.id
    union all
    select 'nations_league'::text, f.id, f.home_team, f.away_team, f.kickoff, case when r.fixture_id is not null then 'finished'::text end, r.home_score, r.away_score, r.updated_at
    from public.nations_league_fixtures f left join public.nations_league_results r on r.fixture_id=f.id
    union all
    select 'turkey_cup'::text, f.id, f.home_team, f.away_team, f.kickoff, case when r.fixture_id is not null then 'finished'::text end, r.home_score, r.away_score, r.updated_at
    from public.turkey_cup_fixtures f left join public.turkey_cup_results r on r.fixture_id=f.id
  ), cards as (
    select f.*,
      coalesce(case when f.result_status='finished' then 'FT' end,c.status) as card_status,
      case when f.result_status='finished' then null else c.elapsed end as elapsed,
      coalesce(f.result_home_score,c.home_score)::smallint as card_home_score,
      coalesce(f.result_away_score,c.away_score)::smallint as card_away_score,
      coalesce(f.result_updated_at,c.fetched_at) as card_fetched_at
    from all_fixtures f
    left join public.live_score_cache c on c.competition=f.competition and c.fixture_id=f.fixture_id
  ), visible_cards as (
    select c.*
    from cards c
    cross join lateral (
      select date_trunc('day',p_now at time zone 'Europe/Istanbul') at time zone 'Europe/Istanbul' as local_day_start
    ) d
    where c.kickoff>=d.local_day_start
      or (
        c.kickoff<d.local_day_start
        and (
          (upper(coalesce(c.card_status,'')) in ('1H','HT','2H','ET','BT','P')
            and p_now>=c.kickoff and p_now<c.kickoff+interval '4 hours')
          or
          (upper(coalesce(c.card_status,'')) in ('FT','AET','PEN')
            and c.card_fetched_at is not null
            and p_now>=c.card_fetched_at and p_now<c.card_fetched_at+interval '1 hour')
        )
      )
  )
  select c.competition, c.fixture_id, c.home_team, c.away_team, c.kickoff,
    c.card_status, c.elapsed, c.card_home_score, c.card_away_score, c.card_fetched_at,
    case when p_now>=c.kickoff and c.card_home_score is not null and c.card_away_score is not null then coalesce((
      select array_agg(distinct x.player_name collate "tr-TR-x-icu" order by x.player_name collate "tr-TR-x-icu")
      from (
        select p.player_name from public.predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='super_lig' and p.fixture_id=c.fixture_id and p.home_score=c.card_home_score and p.away_score=c.card_away_score
        union all
        select p.player_name from public.champions_league_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='champions_league' and p.fixture_id=c.fixture_id and p.home_score=c.card_home_score and p.away_score=c.card_away_score
        union all
        select p.player_name from public.nations_league_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='nations_league' and p.fixture_id=c.fixture_id and p.home_score=c.card_home_score and p.away_score=c.card_away_score
        union all
        select p.player_name from public.turkey_cup_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='turkey_cup' and p.fixture_id=c.fixture_id and p.home_score=c.card_home_score and p.away_score=c.card_away_score
      ) x
    ),array[]::text[]) else array[]::text[] end,
    case when p_now>=c.kickoff and c.card_home_score is not null and c.card_away_score is not null then coalesce((
      select array_agg(distinct x.player_name collate "tr-TR-x-icu" order by x.player_name collate "tr-TR-x-icu")
      from (
        select p.player_name from public.predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='super_lig' and p.fixture_id=c.fixture_id and sign(p.home_score-p.away_score)=sign(c.card_home_score-c.card_away_score)
        union all
        select p.player_name from public.champions_league_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='champions_league' and p.fixture_id=c.fixture_id and sign(p.home_score-p.away_score)=sign(c.card_home_score-c.card_away_score)
        union all
        select p.player_name from public.nations_league_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='nations_league' and p.fixture_id=c.fixture_id and sign(p.home_score-p.away_score)=sign(c.card_home_score-c.card_away_score)
        union all
        select p.player_name from public.turkey_cup_predictions p join public.players pl on pl.name=p.player_name and pl.is_active=true where c.competition='turkey_cup' and p.fixture_id=c.fixture_id and sign(p.home_score-p.away_score)=sign(c.card_home_score-c.card_away_score)
      ) x
    ),array[]::text[]) else array[]::text[] end
  from visible_cards c
  order by c.kickoff,c.competition,c.fixture_id;
$function$;

CREATE OR REPLACE FUNCTION public.admin_update_live_score(p_token text, p_fixture_id bigint, p_home_score smallint, p_away_score smallint, p_elapsed smallint, p_finished boolean DEFAULT false, p_competition text DEFAULT 'super_lig'::text)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
 SET statement_timeout TO '15s'
AS $function$
declare
  v_player text;
  v_old_h smallint;
  v_old_a smallint;
  v_competition text := coalesce(nullif(p_competition,''),'super_lig');
begin
  v_player := public.friend_session_player(p_token);
  if v_player not in ('Erdal', 'İpek')
     or not exists (select 1 from public.players where name=v_player and is_active=true) then
    raise exception 'Yetkisiz işlem';
  end if;
  if v_competition not in ('super_lig','champions_league','nations_league','turkey_cup') then
    raise exception 'Geçersiz lig';
  end if;
  if p_home_score not between 0 and 20 or p_away_score not between 0 and 20
     or p_elapsed not between 0 and 130 then
    raise exception 'Geçersiz skor veya dakika';
  end if;
  if (v_competition='super_lig' and not exists(select 1 from public.fixtures where id=p_fixture_id))
     or (v_competition='champions_league' and not exists(select 1 from public.champions_league_fixtures where id=p_fixture_id))
     or (v_competition='nations_league' and not exists(select 1 from public.nations_league_fixtures where id=p_fixture_id))
     or (v_competition='turkey_cup' and not exists(select 1 from public.turkey_cup_fixtures where id=p_fixture_id)) then
    raise exception 'Maç bulunamadı';
  end if;

  -- The cache has a fixture-link FK. Reserve a negative provider ID for a
  -- manual-only Nations League fixture; disabled links never enter polling.
  if v_competition='nations_league' then
    insert into public.live_fixture_links(competition,fixture_id,provider_fixture_id,enabled)
    values(v_competition,p_fixture_id,-p_fixture_id,false)
    on conflict(competition,fixture_id) do nothing;
  end if;

  if v_competition='turkey_cup' then
    if p_finished and not exists(select 1 from public.turkey_cup_fixtures where id=p_fixture_id and now()>=kickoff+interval '90 minutes') then raise exception '90 dakika henüz tamamlanmadı'; end if;
    insert into public.live_fixture_links(competition,fixture_id,provider_fixture_id,enabled)
    values(v_competition,p_fixture_id,-1000000000-p_fixture_id,false)
    on conflict(competition,fixture_id) do update set enabled=false;
  end if;

  insert into public.live_score_cache(
    competition,fixture_id,status,elapsed,home_score,away_score,fetched_at,terminal_seen_count
  ) values(
    v_competition,p_fixture_id,
    case when p_finished then 'FT' when p_elapsed<=45 then '1H' else '2H' end,
    case when p_finished then null else p_elapsed end,
    p_home_score,p_away_score,now(),case when p_finished then 2 else 0 end
  ) on conflict(competition,fixture_id) do update
  set status=excluded.status,elapsed=excluded.elapsed,home_score=excluded.home_score,
      away_score=excluded.away_score,fetched_at=now(),terminal_seen_count=excluded.terminal_seen_count;

  if p_finished then
    if v_competition='super_lig' then
      select home_score::smallint,away_score::smallint into v_old_h,v_old_a
        from public.results where fixture_id=p_fixture_id;
      insert into public.results(fixture_id,home_score,away_score,status,updated_at)
      values(p_fixture_id,p_home_score,p_away_score,'finished',now())
      on conflict(fixture_id) do update set home_score=excluded.home_score,
        away_score=excluded.away_score,status='finished',updated_at=now();
    elsif v_competition='champions_league' then
      select home_score,away_score into v_old_h,v_old_a
        from public.champions_league_results where fixture_id=p_fixture_id;
      insert into public.champions_league_results(fixture_id,home_score,away_score,updated_at)
      values(p_fixture_id,p_home_score,p_away_score,now())
      on conflict(fixture_id) do update set home_score=excluded.home_score,
        away_score=excluded.away_score,updated_at=now();
    elsif v_competition='turkey_cup' then
      select home_score,away_score into v_old_h,v_old_a from public.turkey_cup_results where fixture_id=p_fixture_id;
      insert into public.turkey_cup_results(fixture_id,home_score,away_score,updated_at)
      values(p_fixture_id,p_home_score,p_away_score,now())
      on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,updated_at=now();
    else
      select home_score,away_score into v_old_h,v_old_a
        from public.nations_league_results where fixture_id=p_fixture_id;
      insert into public.nations_league_results(fixture_id,home_score,away_score,updated_at)
      values(p_fixture_id,p_home_score,p_away_score,now())
      on conflict(fixture_id) do update set home_score=excluded.home_score,
        away_score=excluded.away_score,updated_at=now();
    end if;
    insert into public.live_score_result_audit(
      competition,fixture_id,source,old_home_score,old_away_score,new_home_score,new_away_score
    ) values(v_competition,p_fixture_id,'manual_override',v_old_h,v_old_a,p_home_score,p_away_score);
  end if;
  return true;
end
$function$;

CREATE OR REPLACE FUNCTION public.get_soccersapi_poll_gate(p_now timestamp with time zone DEFAULT now())
 RETURNS TABLE(active_fixture_count integer, request_count integer, last_observation_at timestamp with time zone, remaining_window_minutes integer)
 LANGUAGE sql
 SET search_path TO 'pg_catalog', 'public'
AS $function$
  with all_fixtures as (
    select 'super_lig'::text competition, f.id fixture_id, f.kickoff,
      exists(
        select 1 from public.results r
        where r.fixture_id=f.id and r.home_score is not null and r.away_score is not null and r.status<>'scheduled'
      ) result_finalized
    from public.fixtures f
    union all
    select 'champions_league'::text, f.id, f.kickoff,
      exists(
        select 1 from public.champions_league_results r
        where r.fixture_id=f.id and r.home_score is not null and r.away_score is not null
      )
    from public.champions_league_fixtures f
    union all
    select 'nations_league'::text,f.id,f.kickoff,
      exists(select 1 from public.nations_league_results r where r.fixture_id=f.id and r.home_score is not null and r.away_score is not null)
    from public.nations_league_fixtures f
  ), pending as (
    select af.competition,af.fixture_id,af.kickoff,c.fetched_at,c.status,c.terminal_seen_count
    from all_fixtures af
    left join public.live_score_cache c
      on c.competition=af.competition and c.fixture_id=af.fixture_id
    where not af.result_finalized
      and (coalesce(c.status,'') not in ('FT','AET','PEN') or coalesce(c.terminal_seen_count,0)<2)
  ), active as (
    select count(*)::integer n,max(fetched_at) last_cache_at
    from pending
    where p_now>=kickoff and p_now<kickoff+interval '4 hours'
  ), usage as (
    select coalesce(sum(request_count),0)::integer n,
      max(last_requested_at) last_api_at
    from public.soccersapi_daily_usage
    where usage_date=(p_now at time zone 'Europe/Istanbul')::date
  ), remaining_minutes as (
    select count(distinct minute_mark)::integer n
    from pending p
    cross join lateral generate_series(
      date_trunc('minute',greatest(p_now,p.kickoff)),
      date_trunc('minute',p.kickoff+interval '4 hours'-interval '1 minute'),
      interval '1 minute'
    ) minute_mark
    where p_now>=p.kickoff and p.kickoff+interval '4 hours'>p_now
  )
  select active.n,usage.n,greatest(active.last_cache_at,usage.last_api_at),remaining_minutes.n
  from active,usage,remaining_minutes;
$function$;

CREATE OR REPLACE FUNCTION public.record_provider_observation(p_competition text, p_fixture_id bigint, p_status text, p_elapsed smallint, p_home_score smallint, p_away_score smallint, p_fetched_at timestamp with time zone DEFAULT now())
 RETURNS TABLE(terminal_seen_count smallint, terminal_signature text, should_finalize boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare v_terminal boolean:=p_status in ('FT','AET','PEN');
declare v_signature text:=case when p_status in ('FT','AET','PEN') then p_status||':'||p_home_score||':'||p_away_score end;
begin
  if p_competition not in ('super_lig','champions_league','nations_league','turkey_cup') or p_home_score not between 0 and 20 or p_away_score not between 0 and 20 then
    raise exception 'invalid live observation';
  end if;
  if p_competition='turkey_cup' then raise exception 'Turkey Cup is manual only'; end if;
  insert into public.live_score_cache(competition,fixture_id,status,elapsed,home_score,away_score,fetched_at,terminal_seen_count,terminal_signature)
  values(p_competition,p_fixture_id,p_status,p_elapsed,p_home_score,p_away_score,p_fetched_at,case when v_terminal then 1 else 0 end,v_signature)
  on conflict(competition,fixture_id) do update set
    status=excluded.status,elapsed=excluded.elapsed,home_score=excluded.home_score,away_score=excluded.away_score,fetched_at=excluded.fetched_at,
    terminal_seen_count=case when v_terminal and public.live_score_cache.terminal_signature=v_signature then public.live_score_cache.terminal_seen_count+1 when v_terminal then 1 else 0 end,
    terminal_signature=v_signature;
  return query select c.terminal_seen_count,c.terminal_signature,(c.terminal_seen_count>=1 and v_terminal) from public.live_score_cache c where c.competition=p_competition and c.fixture_id=p_fixture_id;
end;
$function$;

CREATE OR REPLACE FUNCTION public.finalize_live_score_result(p_competition text, p_fixture_id bigint)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
declare c public.live_score_cache%rowtype;
declare old_h smallint; declare old_a smallint;
declare v_source text;
begin
  if p_competition='turkey_cup' then return false; end if;
  perform pg_advisory_xact_lock(hashtextextended(p_competition||':'||p_fixture_id,0));
  select * into c from public.live_score_cache where competition=p_competition and fixture_id=p_fixture_id for update;
  if not found or c.terminal_seen_count<1 or c.status not in ('FT','AET','PEN') then return false; end if;
  if exists(select 1 from public.live_score_result_audit a where a.competition=p_competition and a.fixture_id=p_fixture_id and a.source='manual_override') then return false; end if;
  select provider into v_source from public.live_fixture_links where competition=p_competition and fixture_id=p_fixture_id;
  v_source:=coalesce(v_source,'api_football');
  if exists(select 1 from public.live_score_result_audit a where a.competition=p_competition and a.fixture_id=p_fixture_id and a.source=v_source and a.new_home_score=c.home_score and a.new_away_score=c.away_score) then return false; end if;
  if p_competition='super_lig' then
    select home_score,away_score into old_h,old_a from public.results where fixture_id=p_fixture_id;
    insert into public.results(fixture_id,home_score,away_score,status,updated_at) values(p_fixture_id,c.home_score,c.away_score,'finished',now())
    on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,status='finished',updated_at=now();
  elsif p_competition='champions_league' then
    select home_score,away_score into old_h,old_a from public.champions_league_results where fixture_id=p_fixture_id;
    insert into public.champions_league_results(fixture_id,home_score,away_score,updated_at) values(p_fixture_id,c.home_score,c.away_score,now())
    on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,updated_at=now();
  elsif p_competition='nations_league' then
    select home_score,away_score into old_h,old_a from public.nations_league_results where fixture_id=p_fixture_id;
    insert into public.nations_league_results(fixture_id,home_score,away_score,updated_at) values(p_fixture_id,c.home_score,c.away_score,now())
    on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,updated_at=now();
  elsif p_competition='turkey_cup' then
    if c.status<>'FT' then return false; end if;
    select home_score,away_score into old_h,old_a from public.turkey_cup_results where fixture_id=p_fixture_id;
    insert into public.turkey_cup_results(fixture_id,home_score,away_score,updated_at) values(p_fixture_id,c.home_score,c.away_score,now())
    on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,updated_at=now();
  else return false;
  end if;
  insert into public.live_score_result_audit(competition,fixture_id,source,old_home_score,old_away_score,new_home_score,new_away_score)
  values(p_competition,p_fixture_id,v_source,old_h,old_a,c.home_score,c.away_score);
  return true;
end;
$function$;
update public.live_fixture_links set enabled=false where competition='turkey_cup';
