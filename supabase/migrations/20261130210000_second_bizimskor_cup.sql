alter table public.bizimskor_cups add column if not exists registration_closes_at timestamptz;
CREATE OR REPLACE FUNCTION public.admin_schedule_bizimskor_cup(p_token text, p_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.bizimskor_cups%rowtype; deadline timestamptz;
begin
 if not cup_private.owner(p_token) then raise exception 'Yetkisiz işlem';end if;
 select * into c from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups) for update;
 if c.status<>'registration' then raise exception 'Çekilmiş kura değiştirilemez.';end if;
 select min(kickoff) into deadline from public.fixtures where season=c.season and week=c.start_week;
 if p_at is null or p_at<c.registration_closes_at or p_at<=clock_timestamp() or deadline is null or p_at+interval '64 seconds'>=deadline then raise exception 'Kura saatini ilk maçtan önceki bir zamana ayarla.';end if;
 update public.bizimskor_cups set scheduled_at=p_at where id=c.id;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_start_bizimskor_cup(p_token text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not cup_private.owner(p_token) then raise exception 'Yetkisiz işlem';end if;
 if exists(select 1 from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups) and registration_closes_at is not null and clock_timestamp()<scheduled_at) then raise exception 'Kura saati henüz gelmedi.'; end if;
 perform cup_private.start_manual_draw((select max(id) from public.bizimskor_cups));
 return (select revealed_pairs from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups));
end $function$;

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
 'matches',coalesce((select jsonb_agg(jsonb_build_object('round',m.round,'position',m.position,'bronze',m.bronze,'name_a',case when m.round=1 then coalesce(pa.name,'BAY') else pa.name end,'name_b',case when m.round=1 then coalesce(pb.name,'BAY') else pb.name end,'points_a',m.points_a,'points_b',m.points_b,'winner',pw.name,'tie_reason',m.tie_reason) order by m.round,m.bronze,m.position)
 from public.bizimskor_cup_matches m left join public.players pa on pa.id=m.player_a left join public.players pb on pb.id=m.player_b left join public.players pw on pw.id=m.winner_id
 where m.cup_id=c.id and (m.round=1 and m.position<=revealed or m.round>1 and revealed=32)),'[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.join_bizimskor_cup(p_token text)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.bizimskor_cups%rowtype; me bigint; n integer;
begin
 me:=cup_private.player(p_token);if me is null then raise exception 'Kupaya katılmak için giriş yapmalısın.';end if;
 select * into c from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups) for update;
 select entry_no into n from public.bizimskor_cup_entries where cup_id=c.id and player_id=me;if found then return n;end if;
 if c.status<>'registration' or clock_timestamp()>=coalesce(c.registration_closes_at,c.scheduled_at) then raise exception 'Kupa başvuruları kapandı.';end if;
 if not exists(select 1 from public.fixtures where season=c.season and week=c.start_week) or exists(select 1 from public.fixtures where season=c.season and week=c.start_week and kickoff<=clock_timestamp()) then raise exception 'İlk tur başladı; başvurular kapalı.';end if;
 select count(*) into n from public.bizimskor_cup_entries where cup_id=c.id;
 if n>=64 then raise exception 'Kontenjan doldu. Kupaya 64 oyuncu katılabilir.';end if;
 insert into public.bizimskor_cup_entries(cup_id,player_id,entry_no) values(c.id,me,n+1);return n+1;
end $function$;

CREATE OR REPLACE FUNCTION cup_private.owner(p_token text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select exists(select 1 from public.bizimskor_cups c where c.id=(select max(id) from public.bizimskor_cups) and c.owner_player_id=cup_private.player(p_token))
$function$;

CREATE OR REPLACE FUNCTION cup_private.tick()
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.bizimskor_cups%rowtype; e record; m record; a record; b record; n integer; rr integer; complete boolean; win bigint; lose bigint; reason text;
begin
 select * into c from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups) for update;
 if not found then return; end if;
 if c.status not in('running','finished') or not c.dirty then return; end if;
 -- Rebuild deterministically after score corrections; no irreversible manual advancement.
 update public.bizimskor_cup_matches set points_a=null,points_b=null,winner_id=null,loser_id=null,tie_reason=null,
   player_a=case when round=1 then player_a else null end,player_b=case when round=1 then player_b else null end where cup_id=c.id;
 for rr in 1..6 loop
  if rr>1 then
   update public.bizimskor_cup_matches x set
    player_a=(select winner_id from public.bizimskor_cup_matches where cup_id=c.id and round=rr-1 and position=x.position*2-1 and not bronze),
    player_b=(select winner_id from public.bizimskor_cup_matches where cup_id=c.id and round=rr-1 and position=x.position*2 and not bronze)
   where x.cup_id=c.id and x.round=rr and not x.bronze;
  end if;
  if rr=6 then
   update public.bizimskor_cup_matches set
    player_a=(select loser_id from public.bizimskor_cup_matches where cup_id=c.id and round=5 and position=1 and not bronze),
    player_b=(select loser_id from public.bizimskor_cup_matches where cup_id=c.id and round=5 and position=2 and not bronze)
   where cup_id=c.id and bronze;
  end if;
  select count(*)>0 and bool_and(r.home_score is not null and r.away_score is not null and lower(coalesce(r.status,'')) in('ft','finished','aet','pen'))
  into complete from public.fixtures f left join public.results r on r.fixture_id=f.id where f.season=c.season and f.week=c.start_week+rr-1;
  if coalesce(complete,false) then
   insert into public.bizimskor_cup_rounds(cup_id,round) values(c.id,rr) on conflict do nothing;
  end if;
  with perf as materialized (
   select * from cup_private.week_performance(c.season,c.start_week+rr-1,
    coalesce((select completed_at from public.bizimskor_cup_rounds where cup_id=c.id and round=rr),clock_timestamp()))
  )
  update public.bizimskor_cup_matches x set
   points_a=case when x.player_a is null then null else coalesce((select p.points from perf p where p.player_id=x.player_a),0) end,
   points_b=case when x.player_b is null then null else coalesce((select p.points from perf p where p.player_id=x.player_b),0) end
  where x.cup_id=c.id and x.round=rr;
  if rr=1 then
   update public.bizimskor_cup_matches set winner_id=coalesce(player_a,player_b),tie_reason='BAY'
   where cup_id=c.id and round=1 and ((player_a is null)<>(player_b is null));
   update public.bizimskor_cup_matches x set
    player_a=(select winner_id from public.bizimskor_cup_matches where cup_id=c.id and round=1 and position=x.position*2-1 and not bronze),
    player_b=(select winner_id from public.bizimskor_cup_matches where cup_id=c.id and round=1 and position=x.position*2 and not bronze)
   where x.cup_id=c.id and x.round=2;
  end if;
  if not coalesce(complete,false) then
   update public.bizimskor_cups set status='running',dirty=false where id=c.id;return;
  end if;
  for m in select * from public.bizimskor_cup_matches where cup_id=c.id and round=rr loop
   if rr=1 and ((m.player_a is null)<>(m.player_b is null)) then continue;end if;
   if m.player_a is null or m.player_b is null then raise exception 'Kupa eşleşmesi eksik'; end if;
   select * into a from cup_private.week_score(m.player_a,c.season,c.start_week+rr-1,(select completed_at from public.bizimskor_cup_rounds where cup_id=c.id and round=rr));
   select * into b from cup_private.week_score(m.player_b,c.season,c.start_week+rr-1,(select completed_at from public.bizimskor_cup_rounds where cup_id=c.id and round=rr));
   if m.points_a<>m.points_b then reason:='Haftalık puan';
   elsif a.invites<>b.invites then reason:='Arkadaş davet sayısı';
   elsif a.exact<>b.exact then reason:='Tam skor sayısı';
   elsif a.correct<>b.correct then reason:='Doğru sonuç sayısı';
   elsif a.joined<>b.joined then reason:='Oyuna kayıt zamanı';else reason:='Oyuncu kayıt sırası';end if;
   if (m.points_a,a.invites,a.exact,a.correct,-extract(epoch from a.joined),-a.player_id)>(m.points_b,b.invites,b.exact,b.correct,-extract(epoch from b.joined),-b.player_id) then win:=m.player_a;lose:=m.player_b;else win:=m.player_b;lose:=m.player_a;end if;
   update public.bizimskor_cup_matches set winner_id=win,loser_id=lose,tie_reason=reason
    where cup_id=c.id and round=rr and position=m.position and bronze=m.bronze;
  end loop;
 end loop;
 update public.bizimskor_cups set status='finished',dirty=false where id=c.id;
end $function$;

CREATE OR REPLACE FUNCTION public.get_admin_bizimskor_cup(p_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 if not cup_private.owner(p_token) then raise exception 'Yetkisiz işlem';end if;
 return jsonb_build_object('viewer_count',(select count(*) from public.bizimskor_cup_viewers where cup_id=(select max(id) from public.bizimskor_cups)),
 'viewers',coalesce((select jsonb_agg(jsonb_build_object('name',p.name,'first_watched_at',v.first_watched_at,'last_watched_at',v.last_watched_at) order by v.first_watched_at) from public.bizimskor_cup_viewers v join public.players p on p.id=v.player_id where v.cup_id=(select max(id) from public.bizimskor_cups)),'[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.admin_reveal_bizimskor_cup(p_token text, p_expected integer)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare c public.bizimskor_cups%rowtype;
begin
 if not cup_private.owner(p_token) then raise exception 'Yetkisiz işlem';end if;
 select * into c from public.bizimskor_cups where id=(select max(id) from public.bizimskor_cups) for update;
 if c.status='registration' then raise exception 'Önce kurayı başlat.';end if;
 -- A stale or duplicate click cannot skip an unseen pair.
 if c.status<>'drawing' or p_expected is null or p_expected<>c.revealed_pairs then return c.revealed_pairs;end if;
 update public.bizimskor_cups set revealed_pairs=least(32,c.revealed_pairs+1),status=case when c.revealed_pairs+1=32 then 'running' else 'drawing' end,dirty=true where id=c.id;
 if c.revealed_pairs+1=32 then perform cup_private.tick();end if;
 return c.revealed_pairs+1;
end $function$;
insert into public.bizimskor_cups (id,title,season,start_week,owner_player_id,status,registration_closes_at,scheduled_at,manual_draw,dirty,revealed_pairs)
select 2,'2. BizimSkor Kupası',season,14,owner_player_id,'registration','2026-12-03 21:30+03','2026-12-03 21:45+03',true,false,0
from public.bizimskor_cups where id=1 and status='finished'
on conflict (id) do nothing;
