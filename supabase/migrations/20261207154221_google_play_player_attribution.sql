create table mobile_private.google_play_player_activity (
  player_id bigint primary key references public.players(id) on delete cascade,
  registered_from_play boolean not null default false,
  first_seen_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now()
);

alter table mobile_private.google_play_player_activity enable row level security;
revoke all on mobile_private.google_play_player_activity from public, anon, authenticated;

-- Keep attribution in the same transaction that creates the player. A later
-- sign-in to a web-created player can only update the activity timestamps.
create function public.mobile_create_google_play_player(p_name text, p_device_id text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  result jsonb;
begin
  result := public.mobile_create_player(p_name, p_device_id);
  if result ? 'player_id' then
    insert into mobile_private.google_play_player_activity (player_id, registered_from_play)
    values ((result->>'player_id')::bigint, true)
    on conflict (player_id) do update set registered_from_play = true;
  end if;
  return result;
end;
$$;

create function public.record_google_play_player_login(p_token text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  player bigint;
begin
  select p.id into player
  from public.players p
  where p.name = public.friend_session_player(p_token) and p.is_active is true;

  if player is null then
    return false;
  end if;

  insert into mobile_private.google_play_player_activity as activity (player_id)
  values (player)
  on conflict (player_id) do update
    set last_seen_at = greatest(activity.last_seen_at, excluded.last_seen_at);
  return true;
end;
$$;

create function public.get_admin_google_play_player_stats(p_token text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  result jsonb;
  today_start timestamptz := date_trunc('day', now(), 'Europe/Istanbul');
begin
  if not public.is_support_admin(p_token) then
    raise exception 'Yetkisiz işlem' using errcode = '42501';
  end if;

  with activity as (
    select p.name as player_name, p.created_at as registered_at,
           a.first_seen_at, a.last_seen_at, a.registered_from_play
    from mobile_private.google_play_player_activity a
    join public.players p on p.id = a.player_id
  )
  select jsonb_build_object(
    'today_registrations', count(*) filter (where registered_from_play and registered_at >= today_start),
    'today_players', count(*) filter (where last_seen_at >= today_start),
    'registrations', coalesce(jsonb_agg(
      jsonb_build_object('player_name', player_name, 'registered_at', registered_at)
      order by registered_at desc, player_name
    ) filter (where registered_from_play), '[]'::jsonb),
    'players', coalesce(jsonb_agg(
      jsonb_build_object('player_name', player_name, 'first_seen_at', first_seen_at,
                         'last_seen_at', last_seen_at, 'registered_from_play', registered_from_play)
      order by last_seen_at desc, player_name
    ), '[]'::jsonb)
  ) into result from activity;
  return result;
end;
$$;

revoke all on function public.mobile_create_google_play_player(text, text) from public, anon, authenticated;
revoke all on function public.record_google_play_player_login(text) from public, anon, authenticated;
revoke all on function public.get_admin_google_play_player_stats(text) from public, anon, authenticated;

grant execute on function public.mobile_create_google_play_player(text, text) to authenticated;
grant execute on function public.record_google_play_player_login(text) to anon, authenticated;
grant execute on function public.get_admin_google_play_player_stats(text) to anon, authenticated;
