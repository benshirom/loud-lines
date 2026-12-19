-- Phase 4 step 10: the invite page shows the same code every time it opens, instead of making a new
-- invite each time (20 open invites per board would run out in a day; reviewer M4, decision 0013).
-- Owns current_invite(). Used by the app's invite screen (BoardDirectory.createInvite).

/**
 * The signed-in user's newest open invite for the board that still works for more than a day, or a
 * new one from create_invite when there is none (same checks: member, writable, 20 open at most).
 * Only the caller's own invites are returned, so nobody learns a code someone else made.
 */
create function public.current_invite(p_board_id uuid)
returns table (code text, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  if not private.board_is_writable(p_board_id) then
    raise exception 'board_view_only' using errcode = 'P0001';
  end if;
  return query
  select i.code, i.expires_at
  from public.invites i
  where i.board_id = p_board_id
    and i.made_by = auth.uid()
    and i.revoked_at is null
    and i.expires_at > now() + interval '1 day'
  order by i.created_at desc
  limit 1;
  if found then
    return;
  end if;
  return query select c.code, c.expires_at from public.create_invite(p_board_id) c;
end;
$$;
revoke all on function public.current_invite(uuid) from public, anon;
grant execute on function public.current_invite(uuid) to authenticated;
