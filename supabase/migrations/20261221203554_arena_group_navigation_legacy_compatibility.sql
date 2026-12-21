CREATE OR REPLACE FUNCTION public.get_league_counts(p_token text, p_split_groups boolean)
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
    (case when not p_split_groups and m.league_code in ('bronze_a','bronze_b') then 'bronze' else m.league_code end)::text,
    count(*)::bigint as player_count
  from public.league_memberships m
  join public.league_periods lp on lp.id=m.period_id
  where lp.status='open'
  group by 1
  order by 1;
end;
$function$;
revoke execute on function public.get_league_counts(text,boolean) from public,authenticated;
grant execute on function public.get_league_counts(text,boolean) to anon,service_role;
CREATE OR REPLACE FUNCTION public.get_league_counts(p_token text)
RETURNS TABLE(league_code text, player_count bigint) LANGUAGE sql SECURITY DEFINER SET search_path='' AS $fn$
select * from public.get_league_counts(p_token,false)
$fn$;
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
  if v_target_league='bronze' and exists(select 1 from public.league_memberships m where m.period_id=v_period_id and m.league_code in ('bronze_a','bronze_b')) then
    -- Legacy clients can still browse the complete bottom tier; split clients use explicit group codes.
    return query select 'bronze'::text,row_number() over(order by m.performance_score desc nulls last,m.valid_round_count desc,m.exact_score_count desc,m.raw_points desc,m.player_id)::integer,p.name,m.performance_score,m.valid_round_count,m.exact_score_count,m.promotion_status,(m.player_id=v_player_id)
    from public.league_memberships m join public.players p on p.id=m.player_id
    where m.period_id=v_period_id and m.league_code in ('bronze_a','bronze_b')
    order by 2;
    return;
  end if;
  return query select m.league_code,m.rank_in_league,p.name,m.performance_score,m.valid_round_count,m.exact_score_count,m.promotion_status,(m.player_id=v_player_id)
  from public.league_memberships m join public.players p on p.id=m.player_id
  where m.period_id=v_period_id and m.league_code=v_target_league
  order by m.rank_in_league,p.name collate "tr-TR-x-icu";
end;
$function$;
