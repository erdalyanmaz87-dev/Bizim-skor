alter table security_private.friend_match_challenges
  drop constraint friend_match_challenges_fixture_id_creator_id_key;

create unique index friend_match_challenges_pending_invite_idx
  on security_private.friend_match_challenges (fixture_id, creator_id)
  where opponent_id is null;

create or replace function public.friend_match_challenge(
  p_token text, p_action text, p_fixture_id bigint default null, p_id uuid default null
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  me_id bigint;
  invitation security_private.friend_match_challenges%rowtype;
  match_row public.fixtures%rowtype;
  deadline timestamptz;
  payload jsonb;
begin
  select id into me_id from public.players where name = public.friend_session_player(p_token);
  if me_id is null then raise exception 'Devam etmek için giriş yap.'; end if;

  if p_action in ('create', 'list') then
    select * into match_row from public.fixtures where id = p_fixture_id;
  elsif p_action in ('view', 'join') then
    select * into invitation from security_private.friend_match_challenges where id = p_id for update;
    select * into match_row from public.fixtures where id = invitation.fixture_id;
  else
    raise exception 'Geçersiz işlem.';
  end if;

  if match_row.id is null then raise exception 'Maç veya davet bulunamadı.'; end if;
  select min(kickoff) into deadline from public.fixtures
  where season is not distinct from match_row.season and week = match_row.week;

  if p_action = 'create' then
    if deadline is null or clock_timestamp() >= deadline then raise exception 'Bu haftanın tahminleri kapandı.'; end if;
    insert into security_private.friend_match_challenges (fixture_id, creator_id)
    values (match_row.id, me_id)
    on conflict (fixture_id, creator_id) where opponent_id is null
    do update set creator_id = excluded.creator_id
    returning * into invitation;
  elsif p_action in ('view', 'join') then
    if invitation.opponent_id is not null and me_id not in (invitation.creator_id, invitation.opponent_id) then
      raise exception 'Bu davet başka bir oyuncu tarafından alındı.';
    end if;
    if p_action = 'join' and invitation.opponent_id is null and invitation.creator_id <> me_id then
      if deadline is null or clock_timestamp() >= deadline then raise exception 'Bu haftanın tahminleri kapandı.'; end if;
      perform pg_advisory_xact_lock(hashtextextended(concat_ws(':', 'friend_match_challenge',
        match_row.id, least(me_id, invitation.creator_id), greatest(me_id, invitation.creator_id)), 0));
      if exists (
        select 1 from security_private.friend_match_challenges
        where fixture_id = match_row.id
          and ((creator_id = invitation.creator_id and opponent_id = me_id)
            or (creator_id = me_id and opponent_id = invitation.creator_id))
      ) then
        raise exception 'Bu arkadaşınla bu maç için zaten bir meydan okuman var.';
      end if;
      update security_private.friend_match_challenges set opponent_id = me_id where id = invitation.id;
    end if;
  end if;

  select coalesce(jsonb_agg(
    jsonb_build_object('id', d.id, 'creator', a.name, 'opponent', b.name,
      'mine', d.creator_id = me_id, 'can_join', d.creator_id <> me_id and d.opponent_id is null and clock_timestamp() < deadline,
      'final', r.fixture_id is not null, 'home', r.home_score, 'away', r.away_score,
      'a_home', pa.home_score, 'a_away', pa.away_score, 'b_home', pb.home_score, 'b_away', pb.away_score,
      'a_points', case when pa.home_score is not null and pa.away_score is not null
        then public.league_super_match_points(match_row.id, match_row.week, pa.home_score, pa.away_score, r.home_score, r.away_score) end,
      'b_points', case when pb.home_score is not null and pb.away_score is not null
        then public.league_super_match_points(match_row.id, match_row.week, pb.home_score, pb.away_score, r.home_score, r.away_score) end)
    order by d.id), '[]'::jsonb) into payload
  from security_private.friend_match_challenges d
  join public.players a on a.id = d.creator_id
  left join public.players b on b.id = d.opponent_id
  left join public.results r on r.fixture_id = match_row.id
    and lower(r.status) in ('finished','ft','aet','pen') and r.home_score is not null and r.away_score is not null
    and d.opponent_id is not null
  left join public.predictions pa on pa.fixture_id = r.fixture_id and pa.player_name = a.name and pa.week = match_row.week
  left join public.predictions pb on pb.fixture_id = r.fixture_id and pb.player_name = b.name and pb.week = match_row.week
  where d.fixture_id = match_row.id
    and ((p_action = 'list' and me_id in (d.creator_id, d.opponent_id)) or d.id = invitation.id);

  return jsonb_build_object('fixture_id', match_row.id, 'week', match_row.week,
    'match', concat_ws(' – ', match_row.home_team, match_row.away_team),
    'open', clock_timestamp() < deadline, 'challenges', payload);
end;
$$;
