CREATE OR REPLACE FUNCTION public.get_bizimskor_cup(p_token text DEFAULT NULL::text, p_watch boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.bizimskor_cups%rowtype; me bigint; revealed integer;
begin
 perform cup_private.tick();select * into c from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups);
 if not found then return null; end if;
 me:=cup_private.player(p_token);
 revealed:=c.revealed_pairs;
 if p_watch and me is not null and c.status='drawing'
  and exists(select 1 from public.bizimskor_cup_entries where cup_id=c.id and player_id=me) then
  insert into public.bizimskor_cup_viewers(cup_id,player_id) values(c.id,me) on conflict(cup_id,player_id) do update set last_watched_at=clock_timestamp();
 end if;
 return jsonb_build_object('scoring_mode','weekly_performance','manual_draw',c.manual_draw,'title',c.title,'status',c.status,'start_week',c.start_week,'scheduled_at',c.scheduled_at,'registration_closes_at',c.registration_closes_at,'previous_podium',case when c.id=2 then jsonb_build_array('Kemalinho','Gençağa','mk.koc') else null end,'drawn_at',c.drawn_at,'server_now',clock_timestamp(),'revealed_pairs',revealed,
 'is_owner',cup_private.owner(p_token),'authenticated',me is not null,
 'my_number',(select entry_no from public.bizimskor_cup_entries where cup_id=c.id and player_id=me),
 'count',(select count(*) from public.bizimskor_cup_entries where cup_id=c.id),
 'round_states',coalesce((select jsonb_agg(jsonb_build_object('round',rs.round,'completed',rs.completed,'total',rs.total,'complete',rs.total>0 and rs.completed=rs.total) order by rs.round) from (
  select rr round,count(f.id) total,count(r.fixture_id) filter(where r.home_score is not null and r.away_score is not null and lower(coalesce(r.status,'')) in('ft','finished','aet','pen')) completed
  from generate_series(1,6) rr left join public.fixtures f on f.season=c.season and f.week=c.start_week+rr-1 left join public.results r on r.fixture_id=f.id group by rr
 ) rs),'[]'::jsonb),
 'entries',coalesce((select jsonb_agg(jsonb_build_object('number',e.entry_no,'name',p.name) order by e.entry_no) from public.bizimskor_cup_entries e join public.players p on p.id=e.player_id where e.cup_id=c.id),'[]'::jsonb),
 'matches',coalesce((with ranks as materialized (
 select rr.round, (select jsonb_object_agg(x->>'player_name',x->'league_rank')
 from jsonb_array_elements(cup_private.live_weekly_ranking('super_lig',c.season,c.start_week+rr.round-1,null,false)->'players') x) by_name
 from generate_series(1,6) rr(round)
 where c.status in ('running','finished') and exists (
 select 1 from public.fixtures f where f.season=c.season and f.week=c.start_week+rr.round-1 and f.kickoff<=now())
 ) select jsonb_agg(jsonb_build_object('round',m.round,'position',m.position,'bronze',m.bronze,'name_a',case when m.round=1 then coalesce(pa.name,'BAY') else pa.name end,'name_b',case when m.round=1 then coalesce(pb.name,'BAY') else pb.name end,'rank_a',rk.by_name->pa.name,'rank_b',rk.by_name->pb.name,'points_a',m.points_a,'points_b',m.points_b,'winner',pw.name,'tie_reason',m.tie_reason) order by m.round,m.bronze,m.position)
 from public.bizimskor_cup_matches m left join public.players pa on pa.id=m.player_a left join public.players pb on pb.id=m.player_b left join public.players pw on pw.id=m.winner_id left join ranks rk on rk.round=m.round
 where m.cup_id=c.id and (m.round=1 and m.position<=revealed or m.round>1 and revealed=32)),'[]'::jsonb));
end $function$
