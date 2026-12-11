alter table security_private.friend_match_challenges
  add column recipient_name text check (char_length(recipient_name) between 1 and 60);

create function public.friend_challenge_recipient_names(
  p_token text, p_id uuid default null, p_name text default null
) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  player_id bigint;
begin
  select id into player_id from public.players
  where name = public.friend_session_player(p_token) and is_active is true;
  if player_id is null then
    raise exception 'Devam etmek için giriş yap.' using errcode = '42501';
  end if;

  if p_id is not null then
    update security_private.friend_match_challenges
    set recipient_name = nullif(btrim(p_name), '')
    where id = p_id and creator_id = player_id and opponent_id is null;
    if not found then raise exception 'Bekleyen davet bulunamadı.'; end if;
  end if;

  return coalesce((
    select jsonb_object_agg(id::text, recipient_name)
    from security_private.friend_match_challenges
    where creator_id = player_id and opponent_id is null and recipient_name is not null
  ), '{}'::jsonb);
end;
$$;

revoke all on function public.friend_challenge_recipient_names(text, uuid, text) from public;
grant execute on function public.friend_challenge_recipient_names(text, uuid, text) to anon, authenticated;
