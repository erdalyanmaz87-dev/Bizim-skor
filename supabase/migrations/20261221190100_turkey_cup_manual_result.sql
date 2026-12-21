-- Permit only existing support admins to enter a verified regulation-time score.
create function public.turkey_cup_can_manage(p_token text)
returns boolean language sql security definer stable set search_path='' as $$
 select exists(select 1 from public.support_admins a join public.players p on p.id=a.player_id
 where p.name=public.friend_session_player(p_token) and coalesce(p.is_active,true))
$$;
create function public.turkey_cup_set_result(p_token text,p_fixture_id bigint,p_home integer,p_away integer)
returns boolean language plpgsql security definer set search_path='' as $$
declare old_h smallint; old_a smallint;
begin
 if not public.turkey_cup_can_manage(p_token) then raise exception 'Yönetici yetkisi gerekli'; end if;
 if p_home is null or p_away is null or p_home not between 0 and 20 or p_away not between 0 and 20 then raise exception 'Geçersiz skor'; end if;
 if not exists(select 1 from public.turkey_cup_fixtures f where f.id=p_fixture_id and now()>=f.kickoff+interval '90 minutes') then raise exception 'Maç henüz 90 dakikayı tamamlamadı'; end if;
 perform pg_advisory_xact_lock(hashtextextended('turkey_cup:'||p_fixture_id,0));
 select home_score,away_score into old_h,old_a from public.turkey_cup_results where fixture_id=p_fixture_id;
 insert into public.turkey_cup_results(fixture_id,home_score,away_score) values(p_fixture_id,p_home,p_away)
 on conflict(fixture_id) do update set home_score=excluded.home_score,away_score=excluded.away_score,updated_at=now();
 insert into public.live_score_result_audit(competition,fixture_id,source,old_home_score,old_away_score,new_home_score,new_away_score)
 values('turkey_cup',p_fixture_id,'manual_override',old_h,old_a,p_home,p_away);
 update public.live_fixture_links set enabled=false where competition='turkey_cup' and fixture_id=p_fixture_id;
 return true;
end $$;
revoke execute on function public.turkey_cup_can_manage(text),public.turkey_cup_set_result(text,bigint,integer,integer) from public;
grant execute on function public.turkey_cup_can_manage(text),public.turkey_cup_set_result(text,bigint,integer,integer) to anon,authenticated,service_role;
