-- The list of people I blocked, so the app can show it and offer "unblock" (Phase 6, after Ben's phone check).
-- Owns public.my_blocked_people. Names come from profiles even when we no longer share a board, but only for
-- people I blocked myself (I saw their name when I blocked them). Used by the app's account page.

/** The people the caller blocked: id, current display name and when; newest first. */
create function public.my_blocked_people()
returns table (user_id uuid, display_name text, blocked_at timestamptz)
language sql
stable
security definer
set search_path = ''
as $$
  select p.blocked_id, coalesce(pr.display_name, ''), p.created_at
  from public.person_blocks p
  left join public.profiles pr on pr.id = p.blocked_id
  where p.blocker_id = (select auth.uid())
  order by p.created_at desc;
$$;
revoke all on function public.my_blocked_people() from public, anon;
grant execute on function public.my_blocked_people() to authenticated;
