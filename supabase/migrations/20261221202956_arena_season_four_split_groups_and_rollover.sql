alter table public.league_memberships drop constraint league_memberships_league_code_check;
alter table public.league_memberships add constraint league_memberships_league_code_check check (league_code in ('champions','elite','gold','silver','bronze','bronze_a','bronze_b'));
alter table public.league_memberships drop constraint league_memberships_starting_league_code_check;
alter table public.league_memberships add constraint league_memberships_starting_league_code_check check (starting_league_code in ('champions','elite','gold','silver','bronze','bronze_a','bronze_b'));
alter table public.league_history drop constraint league_history_from_league_check;
alter table public.league_history add constraint league_history_from_league_check check (from_league in ('champions','elite','gold','silver','bronze','bronze_a','bronze_b'));
alter table public.league_history drop constraint league_history_to_league_check;
alter table public.league_history add constraint league_history_to_league_check check (to_league in ('champions','elite','gold','silver','bronze','bronze_a','bronze_b'));

CREATE OR REPLACE FUNCTION public.league_movement_plan(p_period_id bigint)
 RETURNS TABLE(promote_elite integer, promote_gold integer, promote_silver integer, promote_bronze integer, regular_down_champions integer, regular_down_elite integer, regular_down_gold integer, regular_down_silver integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_slots jsonb; v_q_ce integer:=0; v_q_eg integer:=0; v_q_gs integer:=0; v_q_sb integer:=0;
  v_inactive_champions integer:=0; v_inactive_elite integer:=0; v_inactive_gold integer:=0; v_inactive_silver integer:=0;
  v_eligible_champions integer:=0; v_eligible_elite integer:=0; v_eligible_gold integer:=0; v_eligible_silver integer:=0; v_eligible_bronze integer:=0;
  v_regular_down_champions integer:=0; v_regular_down_elite integer:=0; v_regular_down_gold integer:=0; v_regular_down_silver integer:=0;
  v_actual_down_champions integer:=0; v_actual_down_elite integer:=0; v_actual_down_gold integer:=0; v_actual_down_silver integer:=0;
  v_promote_elite integer:=0; v_promote_gold integer:=0; v_promote_silver integer:=0; v_promote_bronze integer:=0;
begin
  select lp.locked_promotion_slots into v_slots from public.league_periods lp where lp.id=p_period_id;
  if v_slots is null then raise exception 'Lig dönemi bulunamadı'; end if;
  v_q_ce:=coalesce((v_slots->>'champions_elite')::integer,0); v_q_eg:=coalesce((v_slots->>'elite_gold')::integer,0);
  v_q_gs:=coalesce((v_slots->>'gold_silver')::integer,0); v_q_sb:=coalesce((v_slots->>'silver_bronze')::integer,0);

  select
    count(*) filter(where league_code='champions' and (not is_eligible or public.arena_forced_relegation(p_period_id,player_id)))::integer,
    count(*) filter(where league_code='elite' and (not is_eligible or public.arena_forced_relegation(p_period_id,player_id)))::integer,
    count(*) filter(where league_code='gold' and (not is_eligible or public.arena_forced_relegation(p_period_id,player_id)))::integer,
    count(*) filter(where league_code='silver' and (not is_eligible or public.arena_forced_relegation(p_period_id,player_id)))::integer,
    count(*) filter(where league_code='champions' and is_eligible and not public.arena_forced_relegation(p_period_id,player_id))::integer,
    count(*) filter(where league_code='elite' and is_eligible and not public.arena_forced_relegation(p_period_id,player_id))::integer,
    count(*) filter(where league_code='gold' and is_eligible and not public.arena_forced_relegation(p_period_id,player_id))::integer,
    count(*) filter(where league_code='silver' and is_eligible and not public.arena_forced_relegation(p_period_id,player_id))::integer,
    count(*) filter(where league_code in ('bronze','bronze_a','bronze_b') and is_eligible and not public.arena_forced_relegation(p_period_id,player_id))::integer
  into v_inactive_champions,v_inactive_elite,v_inactive_gold,v_inactive_silver,
    v_eligible_champions,v_eligible_elite,v_eligible_gold,v_eligible_silver,v_eligible_bronze
  from public.league_memberships where period_id=p_period_id;

  v_regular_down_champions:=least(v_eligible_champions,greatest(0,greatest(v_q_ce,v_inactive_champions)-v_inactive_champions));
  v_actual_down_champions:=v_inactive_champions+v_regular_down_champions; v_promote_elite:=least(v_eligible_elite,v_actual_down_champions);
  v_regular_down_elite:=least(greatest(0,v_eligible_elite-v_promote_elite),greatest(0,greatest(v_q_eg,v_inactive_elite)-v_inactive_elite));
  v_actual_down_elite:=v_inactive_elite+v_regular_down_elite; v_promote_gold:=least(v_eligible_gold,v_actual_down_elite);
  v_regular_down_gold:=least(greatest(0,v_eligible_gold-v_promote_gold),greatest(0,greatest(v_q_gs,v_inactive_gold)-v_inactive_gold));
  v_actual_down_gold:=v_inactive_gold+v_regular_down_gold; v_promote_silver:=least(v_eligible_silver,v_actual_down_gold);
  v_regular_down_silver:=least(greatest(0,v_eligible_silver-v_promote_silver),greatest(0,greatest(v_q_sb,v_inactive_silver)-v_inactive_silver));
  v_actual_down_silver:=v_inactive_silver+v_regular_down_silver; v_promote_bronze:=least(v_eligible_bronze,v_actual_down_silver); if exists(select 1 from public.league_memberships where period_id=p_period_id and league_code in ('bronze_a','bronze_b')) then v_promote_bronze:=least(3,v_promote_bronze); end if;
  return query select v_promote_elite,v_promote_gold,v_promote_silver,v_promote_bronze,v_regular_down_champions,v_regular_down_elite,v_regular_down_gold,v_regular_down_silver;
end;
$function$;


CREATE OR REPLACE FUNCTION public.refresh_league_memberships(p_period_id bigint)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_status text;
  v_period_no integer;
  v_starts_at timestamptz;
  v_ends_at timestamptz;
  v_locked jsonb;
  v_slots jsonb;
  v_baseline_count integer;
  v_changed integer:=0;
begin
  select status,period_no,starts_at,ends_at,locked_capacities,locked_promotion_slots
    into v_status,v_period_no,v_starts_at,v_ends_at,v_locked,v_slots
  from public.league_periods
  where id=p_period_id
  for update;

  if v_status is null then raise exception 'Lig dönemi bulunamadı'; end if;
  if v_status<>'open' then raise exception 'Kapalı lig dönemi yenilenemez'; end if;

  with participant_keys as (
    select distinct lower(p.player_name) player_key from public.predictions p
    union
    select distinct lower(p.player_name) from public.champions_league_predictions p
    union
    select distinct lower(p.player_name) from public.nations_league_predictions p
  ), players_for_period as (
    select m.player_id
    from public.league_memberships m
    where m.period_id=p_period_id
    union
    select pl.id
    from public.players pl
    left join participant_keys k on k.player_key=lower(pl.name)
    where coalesce(pl.is_active,true)
      and pl.created_at<v_ends_at
      and ((v_period_no<>3 and k.player_key is not null)
        or (v_period_no=3 and pl.created_at>(select closed_at from public.league_periods where period_no=2)))
      and (v_period_no<4 or (pl.created_at >= (select closed_at from public.league_periods where period_no=v_period_no-1) and exists(select 1 from public.predictions np join public.fixtures nf on nf.id=np.fixture_id where lower(np.player_name)=lower(pl.name) and nf.kickoff>=v_starts_at and nf.kickoff<v_ends_at and np.home_score is not null and np.away_score is not null)))
  ), aggregates as (
    select
      pp.player_id,
      count(*) filter(where ar.competition='super_lig' and ar.has_performance)::integer valid_round_count,
      case when count(ar.round_key)>0
        then round(avg(coalesce(ar.performance_score,0)),2)::numeric(6,2)
        else null::numeric(6,2)
      end performance_score,
      coalesce(sum(ar.exact_score_count),0)::integer exact_score_count,
      coalesce(sum(ar.raw_points),0)::bigint raw_points
    from players_for_period pp
    left join lateral public.arena_accessible_rounds(p_period_id,pp.player_id) ar on true
    group by pp.player_id
  ), prior as (
    select distinct on(h.player_id) h.player_id,h.to_league
    from public.league_history h
    join public.league_periods hp on hp.id=h.period_id
    where hp.status='closed'
    order by h.player_id,hp.ends_at desc,h.id desc
  )
  , entrants as (
    select a.*, case when mod(row_number() over(order by a.player_id) + (select count(*) from public.league_memberships where period_id=p_period_id and league_code='bronze_a') - (select count(*) from public.league_memberships where period_id=p_period_id and league_code='bronze_b'),2)=1 then 'bronze_a' else 'bronze_b' end as new_group
    from aggregates a where not exists(select 1 from public.league_memberships m where m.period_id=p_period_id and m.player_id=a.player_id)
  )
  insert into public.league_memberships(
    period_id,player_id,league_code,starting_league_code,is_eligible,
    valid_round_count,performance_score,exact_score_count,raw_points,updated_at
  )
  select
    p_period_id,a.player_id,
    case when v_period_no>=4 then a.new_group when v_period_no=3 then 'bronze' else coalesce(pr.to_league,'bronze') end,
    case when v_period_no>=4 then a.new_group when v_period_no=3 then 'bronze' else coalesce(pr.to_league,'bronze') end,
    a.valid_round_count>=2,a.valid_round_count,a.performance_score,
    a.exact_score_count,a.raw_points,now()
  from entrants a
  left join prior pr on pr.player_id=a.player_id
  on conflict(period_id,player_id) do nothing;

  with players_for_period as (
    select m.player_id
    from public.league_memberships m
    where m.period_id=p_period_id
  ), aggregates as (
    select
      pp.player_id,
      count(*) filter(where ar.competition='super_lig' and ar.has_performance)::integer valid_round_count,
      case when count(ar.round_key)>0
        then round(avg(coalesce(ar.performance_score,0)),2)::numeric(6,2)
        else null::numeric(6,2)
      end performance_score,
      coalesce(sum(ar.exact_score_count),0)::integer exact_score_count,
      coalesce(sum(ar.raw_points),0)::bigint raw_points
    from players_for_period pp
    left join lateral public.arena_accessible_rounds(p_period_id,pp.player_id) ar on true
    group by pp.player_id
  )
  update public.league_memberships m
  set
    is_eligible=(a.valid_round_count>=2),
    valid_round_count=a.valid_round_count,
    performance_score=a.performance_score,
    exact_score_count=a.exact_score_count,
    raw_points=a.raw_points,
    updated_at=now()
  from aggregates a
  where m.period_id=p_period_id and m.player_id=a.player_id;
  get diagnostics v_changed=row_count;

  if coalesce(v_locked,'{}'::jsonb)='{}'::jsonb then
    with participants as (
      select distinct lower(p.player_name) player_key from public.predictions p
      union
      select distinct lower(p.player_name) from public.champions_league_predictions p
      union
      select distinct lower(p.player_name) from public.nations_league_predictions p
    )
    select count(*)::integer into v_baseline_count
    from public.players p
    join participants x on x.player_key=lower(p.name)
    where coalesce(p.is_active,true) and p.created_at<=v_starts_at;

    v_locked:=public.league_allocate_capacities(v_baseline_count);
    v_slots:=public.league_promotion_slots(v_locked);
    update public.league_periods
      set active_player_count=v_baseline_count,
          locked_capacities=v_locked,
          locked_promotion_slots=v_slots
    where id=p_period_id;
  end if;

  with invites as (
    select lower(i.inviter_name) player_key,count(distinct lower(i.invited_name))::integer invite_count
    from invite_ranking_private.eligible(least(v_ends_at,invite_ranking_private.cutoff('all',NULL,NULL,NULL))) i
    group by lower(i.inviter_name)
  ), ordered as (
    select m.id,m.player_id,m.league_code,
      public.arena_forced_relegation(p_period_id,m.player_id) forced,
      row_number() over(partition by m.league_code order by
        public.arena_forced_relegation(p_period_id,m.player_id) asc,
        m.performance_score desc nulls last,
        coalesce(i.invite_count,0) desc,
        m.valid_round_count desc,
        m.exact_score_count desc,
        m.raw_points desc,
        m.player_id asc
      )::integer league_rank,
      count(*) over(partition by m.league_code)::integer league_size
    from public.league_memberships m
    join public.players p on p.id=m.player_id
    left join invites i on i.player_key=lower(p.name)
    where m.period_id=p_period_id
  ), eligible_ordered as (
    select o.id,
      row_number() over(partition by o.league_code order by o.league_rank)::integer eligible_rank,
      count(*) over(partition by o.league_code)::integer eligible_size
    from ordered o
    join public.league_memberships m on m.id=o.id
    where m.is_eligible and not o.forced
  ), movement_plan as (
    select * from public.league_movement_plan(p_period_id)
  ), group_candidates as (
    select o.id,m.league_code,eo.eligible_rank,m.performance_score,m.valid_round_count,m.exact_score_count,m.raw_points,m.player_id
    from ordered o join public.league_memberships m on m.id=o.id join eligible_ordered eo on eo.id=o.id
    where m.league_code in ('bronze_a','bronze_b') and eo.eligible_rank<=2
  ), group_winners as (
    select id from group_candidates order by eligible_rank,performance_score desc nulls last,valid_round_count desc,exact_score_count desc,raw_points desc,player_id
    limit (select promote_bronze from movement_plan)
  ), statuses as (
    select o.id,o.league_rank,o.league_size,m.league_code,
      case
        when o.forced then 'forced_relegation'
        when not m.is_eligible then 'none'
        when m.league_code='champions' and eo.eligible_rank=1 then 'championship'
        when m.league_code='champions' and mp.regular_down_champions>0 and eo.eligible_rank>eo.eligible_size-mp.regular_down_champions then 'relegation'
        when m.league_code='elite' and eo.eligible_rank<=mp.promote_elite then 'promotion'
        when m.league_code='elite' and mp.regular_down_elite>0 and eo.eligible_rank>eo.eligible_size-mp.regular_down_elite then 'relegation'
        when m.league_code='gold' and eo.eligible_rank<=mp.promote_gold then 'promotion'
        when m.league_code='gold' and mp.regular_down_gold>0 and eo.eligible_rank>eo.eligible_size-mp.regular_down_gold then 'relegation'
        when m.league_code='silver' and eo.eligible_rank<=mp.promote_silver then 'promotion'
        when m.league_code='silver' and mp.regular_down_silver>0 and eo.eligible_rank>eo.eligible_size-mp.regular_down_silver then 'relegation'
        when m.league_code='bronze' and eo.eligible_rank<=mp.promote_bronze then 'promotion'
        when m.league_code in ('bronze_a','bronze_b') and o.id in(select id from group_winners) then 'promotion'
        else 'none'
      end promotion_status
    from ordered o
    join public.league_memberships m on m.id=o.id
    left join eligible_ordered eo on eo.id=o.id
    cross join movement_plan mp
  )
  update public.league_memberships m
  set rank_in_league=s.league_rank,
      promotion_status=s.promotion_status,
      updated_at=now()
  from statuses s
  where m.id=s.id;

  return v_changed;
end;
$function$;


CREATE OR REPLACE FUNCTION public.close_league_period(p_period_id bigint)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_status text; v_now timestamptz:=now(); v_promote_elite integer:=0; v_promote_gold integer:=0; v_promote_silver integer:=0; v_promote_bronze integer:=0;
  v_regular_down_champions integer:=0; v_regular_down_elite integer:=0; v_regular_down_gold integer:=0; v_regular_down_silver integer:=0;
begin
  select status into v_status from public.league_periods where id=p_period_id for update;
  if v_status is null then raise exception 'Lig dönemi bulunamadı'; end if;
  if v_status='closed' then return false; end if;
  perform public.refresh_league_memberships(p_period_id);
  select mp.promote_elite,mp.promote_gold,mp.promote_silver,mp.promote_bronze,mp.regular_down_champions,mp.regular_down_elite,mp.regular_down_gold,mp.regular_down_silver
  into v_promote_elite,v_promote_gold,v_promote_silver,v_promote_bronze,v_regular_down_champions,v_regular_down_elite,v_regular_down_gold,v_regular_down_silver
  from public.league_movement_plan(p_period_id) mp;

  with eligible_ranks as (
    select m.id,row_number() over(partition by m.league_code order by m.rank_in_league,m.player_id)::integer eligible_rank,
      count(*) over(partition by m.league_code)::integer eligible_size
    from public.league_memberships m
    where m.period_id=p_period_id and m.is_eligible and not public.arena_forced_relegation(p_period_id,m.player_id)
  ), decisions as (
    select m.period_id,m.player_id,m.league_code from_league,m.rank_in_league,m.performance_score,m.is_eligible,
      er.eligible_rank,er.eligible_size,public.arena_forced_relegation(p_period_id,m.player_id) forced,
      case
        when public.arena_forced_relegation(p_period_id,m.player_id) and m.league_code='champions' then 'elite'
        when public.arena_forced_relegation(p_period_id,m.player_id) and m.league_code='elite' then 'gold'
        when public.arena_forced_relegation(p_period_id,m.player_id) and m.league_code='gold' then 'silver'
        when public.arena_forced_relegation(p_period_id,m.player_id) and m.league_code='silver' then 'bronze'
        when public.arena_forced_relegation(p_period_id,m.player_id) and m.league_code='bronze' then 'bronze'
        when not m.is_eligible and m.league_code='champions' then 'elite'
        when not m.is_eligible and m.league_code='elite' then 'gold'
        when not m.is_eligible and m.league_code='gold' then 'silver'
        when not m.is_eligible and m.league_code='silver' then 'bronze'
        when not m.is_eligible and m.league_code='bronze' then 'bronze'
        when m.is_eligible and m.league_code='elite' and er.eligible_rank<=v_promote_elite then 'champions'
        when m.is_eligible and m.league_code='gold' and er.eligible_rank<=v_promote_gold then 'elite'
        when m.is_eligible and m.league_code='silver' and er.eligible_rank<=v_promote_silver then 'gold'
        when m.is_eligible and m.league_code='bronze' and er.eligible_rank<=v_promote_bronze then 'silver'
        when m.is_eligible and m.league_code in ('bronze_a','bronze_b') and m.promotion_status='promotion' then 'silver'
        when m.is_eligible and m.league_code='champions' and v_regular_down_champions>0 and er.eligible_rank>er.eligible_size-v_regular_down_champions then 'elite'
        when m.is_eligible and m.league_code='elite' and v_regular_down_elite>0 and er.eligible_rank>er.eligible_size-v_regular_down_elite then 'gold'
        when m.is_eligible and m.league_code='gold' and v_regular_down_gold>0 and er.eligible_rank>er.eligible_size-v_regular_down_gold then 'silver'
        when m.is_eligible and m.league_code='silver' and v_regular_down_silver>0 and er.eligible_rank>er.eligible_size-v_regular_down_silver then 'bronze'
        else m.league_code end to_league
    from public.league_memberships m left join eligible_ranks er on er.id=m.id where m.period_id=p_period_id
  )
  insert into public.league_history(period_id,player_id,from_league,to_league,reason,final_rank,final_performance_score)
  select d.period_id,d.player_id,d.from_league,d.to_league,
    case when d.to_league=d.from_league then 'stay'
      when d.from_league='champions' and d.to_league='elite' then 'relegation'
      when d.from_league='elite' and d.to_league='gold' then 'relegation'
      when d.from_league='gold' and d.to_league='silver' then 'relegation'
      when d.from_league='silver' and d.to_league='bronze' then 'relegation' else 'promotion' end,
    d.rank_in_league,d.performance_score
  from decisions d on conflict(period_id,player_id,from_league,to_league) do nothing;
  update public.league_periods set status='closed',closed_at=v_now where id=p_period_id;
  return true;
end;
$function$;


CREATE OR REPLACE FUNCTION public.get_league_counts(p_token text)
 RETURNS TABLE(league_code text, player_count bigint)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_player text;
begin
  v_player:=public.friend_session_player(p_token);
  if v_player is null then
    raise exception 'Oturum geçersiz veya süresi dolmuş';
  end if;

  return query
  select
    m.league_code::text,
    count(*)::bigint as player_count
  from public.league_memberships m
  join public.league_periods lp on lp.id=m.period_id
  where lp.status='open'
  group by m.league_code
  order by case m.league_code
    when 'champions' then 1
    when 'elite' then 2
    when 'gold' then 3
    when 'silver' then 4
    when 'bronze' then 5
    when 'bronze_a' then 5
    when 'bronze_b' then 6
    else 6
  end;
end;
$function$;


CREATE OR REPLACE FUNCTION public.get_league_table(p_token text, p_league_code text DEFAULT NULL::text)
 RETURNS TABLE(league_code text, league_rank integer, player_name text, performance_score numeric, valid_round_count integer, exact_score_count integer, promotion_status text, is_me boolean)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_player text;v_player_id bigint;v_period_id bigint;v_target_league text;
begin
  v_player:=public.friend_session_player(p_token);
  if v_player is null then raise exception 'Oturum geçersiz veya süresi dolmuş'; end if;
  -- Rankings are refreshed in the background; reads never recalculate.

  select p.id into v_player_id from public.players p where lower(p.name)=lower(v_player) limit 1;
  select lp.id into v_period_id from public.league_periods lp where lp.status='open' order by lp.starts_at desc limit 1;
  if v_period_id is null then return; end if;
  if p_league_code is not null then
    if p_league_code not in('champions','elite','gold','silver','bronze','bronze_a','bronze_b') then raise exception 'Lig kodu geçersiz'; end if;
    v_target_league:=p_league_code;
  else
    select m.league_code into v_target_league from public.league_memberships m where m.period_id=v_period_id and m.player_id=v_player_id;
    v_target_league:=coalesce(v_target_league,case when exists(select 1 from public.league_periods where id=v_period_id and period_no>=4) then 'bronze_a' else 'bronze' end);
  end if;
  return query select m.league_code,m.rank_in_league,p.name,m.performance_score,m.valid_round_count,m.exact_score_count,m.promotion_status,(m.player_id=v_player_id)
  from public.league_memberships m join public.players p on p.id=m.player_id
  where m.period_id=v_period_id and m.league_code=v_target_league
  order by m.rank_in_league,p.name collate "tr-TR-x-icu";
end;
$function$;


CREATE OR REPLACE FUNCTION public.get_my_league_summary(p_token text)
 RETURNS TABLE(period_id bigint, period_no integer, starts_at timestamp with time zone, ends_at timestamp with time zone, player_name text, league_code text, is_eligible boolean, valid_round_count integer, rounds_needed integer, performance_score numeric, rank_in_league integer, league_size bigint, promotion_status text, locked_promotion_slots jsonb)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_player text;v_player_id bigint;
begin
  v_player:=public.friend_session_player(p_token);
  if v_player is null then raise exception 'Oturum geçersiz veya süresi dolmuş'; end if;
  -- Rankings are refreshed in the background; reads never recalculate.

  select p.id into v_player_id from public.players p where lower(p.name)=lower(v_player) limit 1;
  return query
  with cp as(select lp.* from public.league_periods lp where lp.status='open' order by lp.starts_at desc limit 1),
  mm as(select m.* from public.league_memberships m join cp on cp.id=m.period_id where m.player_id=v_player_id)
  select cp.id,cp.period_no,cp.starts_at,cp.ends_at,v_player,coalesce(mm.league_code,case when cp.period_no>=4 then 'bronze_a' else 'bronze' end)::text,
    coalesce(mm.is_eligible,false),coalesce(mm.valid_round_count,0),greatest(0,2-coalesce(mm.valid_round_count,0)),
    mm.performance_score,mm.rank_in_league,
    case when mm.league_code is null then 0::bigint else(select count(*) from public.league_memberships x where x.period_id=cp.id and x.league_code=mm.league_code) end,
    coalesce(mm.promotion_status,'none')::text,cp.locked_promotion_slots
  from cp left join mm on true;
end;
$function$;


CREATE OR REPLACE FUNCTION public.open_next_league_period(p_previous_period_id bigint,p_starts_at timestamptz,p_ends_at timestamptz)
RETURNS bigint LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $fn$
declare v_period_no integer; v_status text; v_period_id bigint; v_count int; v_season text; v_week int;
begin
 if p_starts_at is null or p_ends_at<=p_starts_at then raise exception 'Lig dönemi tarihleri geçersiz'; end if;
 select period_no,status into v_period_no,v_status from public.league_periods where id=p_previous_period_id for update;
 if v_status is distinct from 'closed' or exists(select 1 from public.league_periods where status='open') then raise exception 'Eski sezon kapatılmadan yeni dönem açılamaz'; end if;
 select f.season,f.week into v_season,v_week from public.fixtures f where f.kickoff>=p_starts_at order by f.kickoff,f.id limit 1;
 if v_week is null then raise exception 'Yeni hafta fikstürü bulunamadı'; end if;
 with eligible as (
 select distinct p.id from public.players p join public.predictions pr on lower(pr.player_name)=lower(p.name) join public.fixtures f on f.id=pr.fixture_id
 where coalesce(p.is_active,true) and f.season=v_season and f.week between v_week-3 and v_week-1 and pr.home_score is not null and pr.away_score is not null
 ) select count(*) into v_count from eligible;
 if v_count<52 then raise exception 'İlk dört lig için yeterli aktif oyuncu yok: %',v_count; end if;
 insert into public.league_periods(period_no,starts_at,ends_at,status,active_player_count,locked_capacities,locked_promotion_slots)
 values(v_period_no+1,p_starts_at,p_ends_at,'open',v_count,jsonb_build_object('champions',13,'elite',13,'gold',13,'silver',13,'bronze_a',(v_count-52+1)/2,'bronze_b',(v_count-52)/2),jsonb_build_object('champions_elite',3,'elite_gold',3,'gold_silver',3,'silver_bronze',3))
 returning id into v_period_id;
 with eligible as (
 select distinct p.id from public.players p join public.predictions pr on lower(pr.player_name)=lower(p.name) join public.fixtures f on f.id=pr.fixture_id
 where coalesce(p.is_active,true) and f.season=v_season and f.week between v_week-3 and v_week-1 and pr.home_score is not null and pr.away_score is not null
 ), previous as (
 select distinct on(h.player_id) h.player_id,h.to_league,h.final_performance_score,h.final_rank from public.league_history h where h.period_id=p_previous_period_id order by h.player_id,h.id desc
 ), seeded as (
 select e.id, row_number() over(order by case p.to_league when 'champions' then 1 when 'elite' then 2 when 'gold' then 3 when 'silver' then 4 else 5 end,
 p.final_performance_score desc nulls last,p.final_rank nulls last,e.id) pos
 from eligible e left join previous p on p.player_id=e.id
 ), assigned as (
 select id,case when pos<=13 then 'champions' when pos<=26 then 'elite' when pos<=39 then 'gold' when pos<=52 then 'silver' when mod(pos-53,4) in (0,3) then 'bronze_a' else 'bronze_b' end code from seeded
 ), balanced as (
 select id,code,row_number() over(partition by code order by id)::int league_rank from assigned
 )
 insert into public.league_memberships(period_id,player_id,league_code,starting_league_code,is_eligible,valid_round_count,performance_score,exact_score_count,raw_points,rank_in_league,promotion_status)
 select v_period_id,id,code,code,false,0,null,0,0,league_rank,'none' from balanced;
 return v_period_id;
end $fn$;

CREATE OR REPLACE FUNCTION public.maintain_league_periods()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_period_id bigint;
  v_starts_at timestamptz;
  v_start_season text;
  v_start_week integer;
  v_completed_super_weeks integer:=0;
  v_next_week integer;
  v_next_start timestamptz;
  v_next_end timestamptz;
begin
  select id,starts_at into v_period_id,v_starts_at
  from public.league_periods where status='open' order by starts_at desc limit 1 for update;

  if v_period_id is null then
    if not public.bootstrap_first_league_period() then return false; end if;
    select id,starts_at into v_period_id,v_starts_at
    from public.league_periods where status='open' order by starts_at desc limit 1 for update;
    if v_period_id is null then return false; end if;
  end if;

  with week_starts as (
    select f.season,f.week,min(f.kickoff) first_kickoff from public.fixtures f group by f.season,f.week
  )
  select ws.season,ws.week into v_start_season,v_start_week
  from week_starts ws where ws.first_kickoff>=v_starts_at order by ws.first_kickoff,ws.season,ws.week limit 1;

  if v_start_season is null or v_start_week is null then return false; end if;
  if exists(select 1 from public.league_periods where id=v_period_id and period_no>=4) then
    update public.league_periods set ends_at=coalesce((select min(kickoff) from public.fixtures where season=v_start_season and week=v_start_week+4),greatest(ends_at,(select max(kickoff)+interval '1 day' from public.fixtures where season=v_start_season and week between v_start_week and v_start_week+3))) where id=v_period_id;
  end if;
  perform public.refresh_league_period_rounds(v_period_id);

  with target_weeks as (
    select f.week,count(distinct f.id) fixture_count,
      count(distinct r.fixture_id) filter(where r.home_score is not null and r.away_score is not null) result_count
    from public.fixtures f left join public.results r on r.fixture_id=f.id
    where f.season=v_start_season and f.week between v_start_week and v_start_week+3 group by f.week
  )
  select count(*)::integer into v_completed_super_weeks from target_weeks where fixture_count>0 and result_count=fixture_count;

  if not exists(
    select 1 from public.fixtures f where f.season=v_start_season and f.week between v_start_week and v_start_week+3
    group by f.season having count(distinct f.week)=4
  ) then return false; end if;

  if v_completed_super_weeks<4 then return false; end if;

  v_next_week:=v_start_week+4;
  select min(f.kickoff) into v_next_start from public.fixtures f where f.season=v_start_season and f.week=v_next_week;
  if v_next_start is null then return false; end if;
  select min(f.kickoff) into v_next_end from public.fixtures f where f.season=v_start_season and f.week=v_next_week+4;
  if v_next_end is null then v_next_end:=v_next_start+interval '28 days'; end if;
  if v_next_end<=v_next_start then return false; end if;

  perform public.close_league_period(v_period_id);
  perform public.open_next_league_period(v_period_id,v_next_start,v_next_end);
  return true;
end;
$function$;


CREATE OR REPLACE FUNCTION public.refresh_current_arena_live()
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_period_id bigint;
  v_start_at timestamptz;
  v_end_at timestamptz;
  v_start_season text;
  v_start_week integer;
  v_expected_end timestamptz;
  rec record;
begin
  select lp.id,lp.starts_at,lp.ends_at
    into v_period_id,v_start_at,v_end_at
  from public.league_periods lp
  where lp.status='open'
  order by lp.starts_at desc
  limit 1;

  if v_period_id is null then
    perform public.bootstrap_first_league_period();
    select lp.id,lp.starts_at,lp.ends_at
      into v_period_id,v_start_at,v_end_at
    from public.league_periods lp
    where lp.status='open'
    order by lp.starts_at desc
    limit 1;
  end if;
  if v_period_id is null then return false; end if;

  select f.season,f.week into v_start_season,v_start_week
  from public.fixtures f
  where f.kickoff>=v_start_at
  order by f.kickoff,f.id
  limit 1;
  if v_start_season is null then return false; end if;

  -- The next Super Lig week is the exclusive boundary of this four-week period.
  -- A fallback calendar date can become stale when fixtures are published later.
  select min(f.kickoff) into v_expected_end
  from public.fixtures f
  where f.season=v_start_season and f.week=v_start_week+4;
  if exists(select 1 from public.league_periods where id=v_period_id and period_no>=4) then
    update public.league_periods set ends_at=coalesce(v_expected_end,greatest(ends_at,(select max(kickoff)+interval '1 day' from public.fixtures where season=v_start_season and week between v_start_week and v_start_week+3))) where id=v_period_id returning ends_at into v_end_at;
  end if;
  -- Keep the explicit period boundary. International rounds after ends_at
  -- belong to the following Arena season, even before its next Super Lig week.

  for rec in
    select f.season,f.week
    from public.fixtures f
    left join public.results r on r.fixture_id=f.id
    where f.season=v_start_season
      and f.week between v_start_week and v_start_week+3
      and f.kickoff<=now()
    group by f.season,f.week
    having count(distinct r.fixture_id) filter(
      where r.home_score is not null and r.away_score is not null
    )>0
    order by f.week
  loop
    perform public.refresh_arena_live_super_week(v_period_id,rec.season,rec.week);
  end loop;

  for rec in
    select f.season,f.week
    from public.champions_league_fixtures f
    left join public.champions_league_results r on r.fixture_id=f.id
    group by f.season,f.week
    having min(f.kickoff)>=v_start_at
      and max(f.kickoff)<=v_end_at
      and min(f.kickoff)<=now()
      and count(distinct f.id)>0
      and count(distinct r.fixture_id) filter(
        where r.home_score is not null and r.away_score is not null
      )>0
  loop
    perform public.refresh_arena_live_cup_week(
      v_period_id,'champions_league',rec.season,rec.week
    );
  end loop;

  for rec in
    select f.season,f.week
    from public.nations_league_fixtures f
    left join public.nations_league_results r on r.fixture_id=f.id
    group by f.season,f.week
    having min(f.kickoff)>=v_start_at
      and max(f.kickoff)<=v_end_at
      and min(f.kickoff)<=now()
      and count(distinct f.id)>0
      and count(distinct r.fixture_id) filter(
        where r.home_score is not null and r.away_score is not null
      )>0
  loop
    perform public.refresh_arena_live_cup_week(
      v_period_id,'nations_league',rec.season,rec.week
    );
  end loop;

  perform public.refresh_league_memberships(v_period_id);
  return true;
end;
$function$;

DO $rollout$
declare v_old bigint; v_new bigint; v_start timestamptz; v_end timestamptz; v_n int;
begin
 select id into v_old from public.league_periods where period_no=3 and status='open' for update;
 if v_old is null then raise exception 'Sezon 3 açık değil'; end if;
 select min(kickoff) into v_start from public.fixtures where season='2026/27' and week=17;
 select coalesce(min(kickoff),v_start+interval '28 days') into v_end from public.fixtures where season='2026/27' and week=21;
 if (select count(*) from (select f.week from public.fixtures f left join public.results r on r.fixture_id=f.id where f.season='2026/27' and f.week between 13 and 16 group by f.week having count(distinct f.id)=count(distinct r.fixture_id) filter(where r.home_score is not null and r.away_score is not null and r.status<>'scheduled')) q)<>4 then raise exception '13–16. hafta tamamlanmamış'; end if;
 perform public.close_league_period(v_old);
 v_new:=public.open_next_league_period(v_old,v_start,v_end);
 select count(*) into v_n from public.league_memberships where period_id=v_new;
 if v_n<>76 then raise exception 'Katılımcı sayısı değişti: %',v_n; end if;
 if exists(select 1 from (values('champions',13),('elite',13),('gold',13),('silver',13),('bronze_a',12),('bronze_b',12)) v(code,n) where (select count(*) from public.league_memberships m where m.period_id=v_new and m.league_code=v.code)<>v.n) then raise exception 'Lig kapasitesi doğrulanamadı'; end if;
 if exists (select 1 from public.league_memberships m join public.league_history h on h.player_id=m.player_id and h.period_id=v_old where m.period_id=v_new and h.to_league in ('champions','elite','gold','silver') and m.league_code<>h.to_league) then raise exception 'Üst lig geçişleri korunamadı'; end if;
 perform public.refresh_league_memberships(v_new);
 if (select count(*) from public.league_memberships where period_id=v_new)<>76 then raise exception 'Yenileme kadroları bozdu'; end if;
end $rollout$;
