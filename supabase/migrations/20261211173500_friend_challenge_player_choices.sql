create function public.friend_challenge_player_choices(p_token text)
returns table (id bigint, name text)
language plpgsql stable security definer set search_path = ''
as $$
declare
  current_player text := public.friend_session_player(p_token);
begin
  if current_player is null then raise exception 'Devam etmek için giriş yap.' using errcode = '42501'; end if;
  return query select p.id, p.name from public.players p
    where p.is_active is true and p.name <> current_player order by p.name;
end;
$$;

revoke all on function public.friend_challenge_player_choices(text) from public;
grant execute on function public.friend_challenge_player_choices(text) to anon, authenticated;
