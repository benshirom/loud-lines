-- Phase 6 step 4 (decision 0016): delete an account on request, from the admin site.
-- Owns private.remove_account (shared by delete_my_account and admin_delete_user) and admin_delete_user.
-- Used by the app (delete_my_account) and the admin site. Running it on a real person's account is Gate D.

/**
 * Removes an account: each owned board goes to the longest-standing other member (or is deleted when no one
 * is left), the person's support tickets are deleted, then the auth user (memberships, devices and consents
 * go with it; their lines stay on shared boards with no author).
 */
create function private.remove_account(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_board record;
  v_heir uuid;
  v_handed int := 0;
  v_deleted int := 0;
begin
  for v_board in select b.id from public.boards b where b.owner_id = p_user_id for update loop
    select m.user_id into v_heir
    from public.board_members m
    where m.board_id = v_board.id and m.user_id <> p_user_id
    order by m.joined_at, m.user_id
    limit 1;

    if v_heir is null then
      delete from public.boards b where b.id = v_board.id;
      v_deleted := v_deleted + 1;
    else
      update public.boards b set owner_id = v_heir where b.id = v_board.id;
      update public.board_members m set role = 'owner' where m.board_id = v_board.id and m.user_id = v_heir;
      v_handed := v_handed + 1;
    end if;
  end loop;

  delete from public.support_tickets t where t.user_id = p_user_id;
  delete from auth.users u where u.id = p_user_id;
  return jsonb_build_object('boards_handed_over', v_handed, 'boards_deleted', v_deleted);
end;
$$;
revoke all on function private.remove_account(uuid) from public;

/** Deletes the signed-in user's own account (same rules as before, now through remove_account). */
create or replace function public.delete_my_account()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;
  perform private.remove_account(auth.uid());
end;
$$;

/**
 * An admin deletes an account on the person's request. p_confirm_email must match the account's email,
 * so a wrong id from a list cannot delete someone else. Any account in admin_users is refused, disabled or
 * not (remove its row with the script first).
 * The audit row keeps the id and the board counts, not the email.
 */
create function public.admin_delete_user(p_user_id uuid, p_confirm_email text, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_email text;
  v_result jsonb;
begin
  perform private.require_admin();
  if char_length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'reason_needed' using errcode = 'P0001';
  end if;
  select u.email into v_email from auth.users u where u.id = p_user_id for update;
  if not found then
    raise exception 'unknown_user' using errcode = 'P0002';
  end if;
  if exists (select 1 from public.admin_users a where a.user_id = p_user_id) then
    raise exception 'cannot_delete_admin' using errcode = 'P0001';
  end if;
  if v_email is null or lower(v_email) <> lower(btrim(coalesce(p_confirm_email, ''))) then
    raise exception 'email_does_not_match' using errcode = 'P0001';
  end if;
  v_result := private.remove_account(p_user_id);
  perform private.audit('delete_user', 'user', p_user_id::text, p_reason, v_result);
  return v_result;
end;
$$;
revoke all on function public.admin_delete_user(uuid, text, text) from public, anon;
grant execute on function public.admin_delete_user(uuid, text, text) to authenticated;
