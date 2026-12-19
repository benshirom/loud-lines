-- Phase 5 widget update path (decision 0015): push devices, which device shows which board, newest board image.
-- Owns devices, widget_boards, board_images and the functions that write them (register_device,
-- set_widget_boards, set_board_image, claim helpers for the board-image Edge Function).
-- Used by the app (through the Data API) and by supabase/functions/board-image (service role for tokens).

-------------------------------------------------------------------------------
-- devices: one row per push token. A user sees and changes only their own rows.
-------------------------------------------------------------------------------
create table public.devices (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null unique check (char_length(token) between 20 and 4096),
  platform text not null check (platform in ('android', 'ios')),
  updated_at timestamptz not null default now()
);
create index devices_user_idx on public.devices (user_id);

revoke all on public.devices from anon, authenticated;
grant select on public.devices to authenticated;
alter table public.devices enable row level security;
create policy "devices: own rows" on public.devices
  for select to authenticated
  using (user_id = (select auth.uid()));

-------------------------------------------------------------------------------
-- widget_boards: this device has at least one home screen widget set to this board.
-------------------------------------------------------------------------------
create table public.widget_boards (
  device_id uuid not null references public.devices (id) on delete cascade,
  board_id uuid not null references public.boards (id) on delete cascade,
  primary key (device_id, board_id)
);
create index widget_boards_board_idx on public.widget_boards (board_id);

revoke all on public.widget_boards from anon, authenticated;
grant select on public.widget_boards to authenticated;
alter table public.widget_boards enable row level security;
create policy "widget_boards: own devices" on public.widget_boards
  for select to authenticated
  using (exists (
    select 1 from public.devices d where d.id = device_id and d.user_id = (select auth.uid())
  ));

-------------------------------------------------------------------------------
-- board_images: the newest widget image of each board. "Newer" is a larger (page_number, page_seq).
-- pushed_number / pushed_seq / pushed_at are the throttle state (one push per board every 15 s).
-------------------------------------------------------------------------------
create table public.board_images (
  board_id uuid primary key references public.boards (id) on delete cascade,
  page_id uuid not null references public.pages (id) on delete cascade,
  page_number int not null check (page_number >= 1),
  page_seq bigint not null check (page_seq >= 0),
  path text not null,
  made_by uuid references auth.users (id) on delete set null,
  made_at timestamptz not null default now(),
  pushed_number int,
  pushed_seq bigint,
  pushed_at timestamptz
);

revoke all on public.board_images from anon, authenticated;
grant select on public.board_images to authenticated;
alter table public.board_images enable row level security;
create policy "board_images: members read" on public.board_images
  for select to authenticated
  using (private.is_board_member(board_id));

-------------------------------------------------------------------------------
-- Functions
-------------------------------------------------------------------------------

/**
 * Makes or takes over the device row for a push token and returns its id.
 * A token already owned by another user moves to the caller (the phone changed account) and loses its widgets.
 */
create function public.register_device(p_token text, p_platform text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_owner uuid;
begin
  if auth.uid() is null then
    raise exception 'not_signed_in' using errcode = '42501';
  end if;
  if p_platform not in ('android', 'ios') then
    raise exception 'bad_platform' using errcode = '22023';
  end if;
  select d.id, d.user_id into v_id, v_owner from public.devices d where d.token = p_token for update;
  if v_id is null then
    insert into public.devices (user_id, token, platform) values (auth.uid(), p_token, p_platform)
    returning id into v_id;
  elsif v_owner <> auth.uid() then
    -- Another account's widgets must not keep receiving that account's boards on this phone.
    delete from public.widget_boards w where w.device_id = v_id;
    update public.devices d set user_id = auth.uid(), platform = p_platform, updated_at = now() where d.id = v_id;
  else
    update public.devices d set platform = p_platform, updated_at = now() where d.id = v_id;
  end if;
  return v_id;
end;
$$;
revoke all on function public.register_device(text, text) from public, anon;
grant execute on function public.register_device(text, text) to authenticated;

/**
 * Replaces the list of boards this device shows in widgets. Boards the caller is not a member of are dropped.
 * Returns how many boards were kept. Raises 'not_my_device'.
 */
create function public.set_widget_boards(p_device_id uuid, p_board_ids uuid[])
returns int
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_kept int;
begin
  if not exists (select 1 from public.devices d where d.id = p_device_id and d.user_id = auth.uid()) then
    raise exception 'not_my_device' using errcode = '42501';
  end if;
  if coalesce(cardinality(p_board_ids), 0) > 50 then
    raise exception 'too_many_boards' using errcode = '22023';
  end if;
  delete from public.widget_boards w where w.device_id = p_device_id;
  insert into public.widget_boards (device_id, board_id)
  select distinct p_device_id, b
  from unnest(coalesce(p_board_ids, '{}'::uuid[])) as b
  where private.is_board_member(b);
  get diagnostics v_kept = row_count;
  return v_kept;
end;
$$;
revoke all on function public.set_widget_boards(uuid, uuid[]) from public, anon;
grant execute on function public.set_widget_boards(uuid, uuid[]) to authenticated;

/**
 * Stores a new widget image of the board's live page, if it is newer, and decides whether to push now.
 * Returns {"status": "kept" | "older" | "same", "push": bool, "retry_after": seconds or null}.
 * Raises not_member, board_view_only, page_closed, seq_ahead or bad_path (decision 0015).
 */
create function public.set_board_image(p_board_id uuid, p_page_id uuid, p_page_seq bigint, p_path text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_number int;
  v_op_count bigint;
  v_row public.board_images%rowtype;
  v_status text;
  v_wait numeric;
begin
  if not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  if not private.board_is_writable(p_board_id) then
    raise exception 'board_view_only' using errcode = 'P0001';
  end if;
  select p.number, p.op_count into v_number, v_op_count
  from public.pages p
  where p.id = p_page_id and p.board_id = p_board_id and p.cleared_at is null;
  if v_number is null then
    raise exception 'page_closed' using errcode = 'P0001';
  end if;
  if p_page_seq < 0 or p_page_seq > v_op_count then
    raise exception 'seq_ahead' using errcode = '22023';
  end if;
  -- Only "<board>/widget/<page number>-<page_seq>.png" for exactly this image, and only once uploaded.
  -- The exact name means two different images never share a file, so the function may remove old ones.
  if p_path is distinct from (p_board_id::text || '/widget/' || v_number::text || '-' || p_page_seq::text || '.png')
     or not exists (select 1 from storage.objects o where o.bucket_id = 'board-files' and o.name = p_path) then
    raise exception 'bad_path' using errcode = '22023';
  end if;

  -- One writer at a time per board: the throttle below must see the other writer's push.
  perform pg_advisory_xact_lock(hashtextextended('board_image:' || p_board_id::text, 0));
  select * into v_row from public.board_images i where i.board_id = p_board_id;

  if not found then
    insert into public.board_images (board_id, page_id, page_number, page_seq, path, made_by)
    values (p_board_id, p_page_id, v_number, p_page_seq, p_path, auth.uid())
    returning * into v_row;
    v_status := 'kept';
  elsif (v_number, p_page_seq) > (v_row.page_number, v_row.page_seq) then
    update public.board_images i
    set page_id = p_page_id, page_number = v_number, page_seq = p_page_seq, path = p_path,
        made_by = auth.uid(), made_at = now()
    where i.board_id = p_board_id
    returning * into v_row;
    v_status := 'kept';
  elsif (v_number, p_page_seq) = (v_row.page_number, v_row.page_seq) then
    v_status := 'same';
  else
    return jsonb_build_object('status', 'older', 'push', false, 'retry_after', null);
  end if;

  -- The stored (newest) image was already pushed: nothing to send.
  if (v_row.pushed_number, v_row.pushed_seq) is not distinct from (v_row.page_number, v_row.page_seq) then
    return jsonb_build_object('status', v_status, 'push', false, 'retry_after', null);
  end if;
  v_wait := 15 - extract(epoch from (now() - coalesce(v_row.pushed_at, '-infinity'::timestamptz)));
  if v_wait > 0 then
    return jsonb_build_object('status', v_status, 'push', false, 'retry_after', ceil(v_wait)::int);
  end if;
  update public.board_images i
  set pushed_number = v_row.page_number, pushed_seq = v_row.page_seq, pushed_at = now()
  where i.board_id = p_board_id;
  return jsonb_build_object('status', v_status, 'push', true, 'retry_after', null);
end;
$$;
revoke all on function public.set_board_image(uuid, uuid, bigint, text) from public, anon;
grant execute on function public.set_board_image(uuid, uuid, bigint, text) to authenticated;

/**
 * For the board-image Edge Function only (service role): push targets of a board's widget image.
 * Devices with a widget for the board whose user is still a member, without the caller's own device.
 */
create function private.widget_push_targets(p_board_id uuid, p_skip_device uuid)
returns table (device_id uuid, token text, platform text)
language sql
stable
security definer
set search_path = ''
as $$
  select d.id, d.token, d.platform
  from public.widget_boards w
  join public.devices d on d.id = w.device_id
  join public.board_members m on m.board_id = w.board_id and m.user_id = d.user_id
  where w.board_id = p_board_id and d.id is distinct from p_skip_device;
$$;
revoke all on function private.widget_push_targets(uuid, uuid) from public;
grant execute on function private.widget_push_targets(uuid, uuid) to service_role;

/** Public door for the service role to private.widget_push_targets (the Data API does not expose private). */
create function public.widget_push_targets(p_board_id uuid, p_skip_device uuid)
returns table (device_id uuid, token text, platform text)
language sql
stable
security invoker
set search_path = ''
as $$
  select * from private.widget_push_targets(p_board_id, p_skip_device);
$$;
revoke all on function public.widget_push_targets(uuid, uuid) from public, anon, authenticated;
grant execute on function public.widget_push_targets(uuid, uuid) to service_role;
