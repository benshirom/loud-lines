-- Phase 5 review Minor 1: on sign-out the app removes this phone's device row (and with it its widget boards),
-- so the server stops sending that account's board images to a phone that is no longer signed in.
-- Callers may remove only their own device.

/** Deletes the caller's own device row; its widget_boards go with it (on delete cascade). True when removed. */
create function public.unregister_device(p_device_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  with removed as (
    delete from public.devices d where d.id = p_device_id and d.user_id = (select auth.uid()) returning 1
  )
  select exists (select 1 from removed);
$$;
revoke all on function public.unregister_device(uuid) from public, anon;
grant execute on function public.unregister_device(uuid) to authenticated;
