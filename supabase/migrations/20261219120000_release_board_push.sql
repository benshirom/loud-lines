-- Phase 5 review M1: a push that failed after set_board_image marked it "pushed" was lost until the next drawing.
-- Adds release_board_push, which the board-image Edge Function calls when sending fails, so the app's retry
-- pushes the same image again (after the usual 15 s throttle). Service role only.

/**
 * Forgets that the board's image (page number, seq) was pushed, if it still is the pushed one.
 * pushed_at stays, so the retry waits out the throttle. Returns true when something was released.
 */
create function public.release_board_push(p_board_id uuid, p_page_number int, p_page_seq bigint)
returns boolean
language sql
security definer
set search_path = ''
as $$
  with released as (
    update public.board_images i
    set pushed_number = null, pushed_seq = null
    where i.board_id = p_board_id and i.pushed_number = p_page_number and i.pushed_seq = p_page_seq
    returning 1
  )
  select exists (select 1 from released);
$$;
revoke all on function public.release_board_push(uuid, int, bigint) from public, anon, authenticated;
grant execute on function public.release_board_push(uuid, int, bigint) to service_role;
