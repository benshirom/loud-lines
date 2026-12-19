-- Phase 6 step 3 (decision 0016): what an admin can do, and the user actions that feed it.
-- Owns account_blocks, board_blocks, reports, support_tickets, content_consents, app_config, plan end dates,
-- the admin_* action functions and the user functions report_content, open_support_ticket, give/revoke consent.
-- Used by the admin site, the admin Edge Function (step 4) and the app (step 10). Blocks are enforced in step 5.

-------------------------------------------------------------------------------
-- Plans with an end date (gift, trial). After the end the user is on plan 1 again; extra boards become
-- view-only by the PLAN-2 rule, nothing is deleted. No job is needed: plan_of ignores ended rows.
-------------------------------------------------------------------------------
alter table public.plan_assignments
  add column kind text not null default 'set' check (kind in ('set', 'gift', 'trial')),
  add column ends_at timestamptz,
  add constraint plan_assignments_end_matches_kind check ((kind = 'set') = (ends_at is null));

/** The plan id of a user: their assignment while it has not ended, or plan 1. */
create or replace function private.plan_of(p_user_id uuid)
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select a.plan_id from public.plan_assignments a
     where a.user_id = p_user_id and (a.ends_at is null or a.ends_at > now())),
    1::smallint
  );
$$;

-------------------------------------------------------------------------------
-- Blocks set by an admin. Nothing is deleted; unblock removes the row.
-------------------------------------------------------------------------------
create table public.account_blocks (
  user_id uuid primary key references auth.users (id) on delete cascade,
  blocked_at timestamptz not null default now(),
  blocked_by uuid not null,
  reason text not null check (char_length(reason) between 1 and 500)
);

create table public.board_blocks (
  board_id uuid primary key references public.boards (id) on delete cascade,
  blocked_at timestamptz not null default now(),
  blocked_by uuid not null,
  reason text not null check (char_length(reason) between 1 and 500)
);

-------------------------------------------------------------------------------
-- reports: a member reports a board, a page of it, or a person on it.
-------------------------------------------------------------------------------
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid references auth.users (id) on delete set null,
  board_id uuid not null references public.boards (id) on delete cascade,
  page_id uuid references public.pages (id) on delete set null,
  reported_user_id uuid references auth.users (id) on delete set null,
  note text check (char_length(note) <= 1000),
  status text not null default 'open' check (status in ('open', 'dismissed', 'actioned')),
  created_at timestamptz not null default now(),
  closed_at timestamptz,
  closed_by uuid,
  admin_note text check (char_length(admin_note) <= 1000)
);
create index reports_status_idx on public.reports (status, created_at desc);
create index reports_board_idx on public.reports (board_id) where status = 'open';
create index reports_reporter_idx on public.reports (reporter_id, created_at);

-------------------------------------------------------------------------------
-- support_tickets: "contact support" from the app, with the device and app status attached.
-------------------------------------------------------------------------------
create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references auth.users (id) on delete set null,
  body text not null check (char_length(body) between 1 and 2000),
  device_info jsonb not null default '{}'::jsonb check (pg_column_size(device_info) <= 4000),
  status text not null default 'open' check (status in ('open', 'closed')),
  created_at timestamptz not null default now(),
  closed_at timestamptz,
  closed_by uuid,
  admin_note text check (char_length(admin_note) <= 1000)
);
create index support_tickets_status_idx on public.support_tickets (status, created_at desc);
create index support_tickets_user_idx on public.support_tickets (user_id, created_at);

-------------------------------------------------------------------------------
-- content_consents: a member lets support open a board's content for a few days.
-------------------------------------------------------------------------------
create table public.content_consents (
  board_id uuid not null references public.boards (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  given_at timestamptz not null default now(),
  expires_at timestamptz not null,
  primary key (board_id, user_id)
);

-------------------------------------------------------------------------------
-- app_config: the lowest app version allowed per platform. The app reads it before sign-in.
-------------------------------------------------------------------------------
create table public.app_config (
  platform text primary key check (platform in ('android', 'ios', 'windows')),
  min_version text not null default '0.0.0' check (min_version ~ '^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$'),
  updated_at timestamptz not null default now()
);
insert into public.app_config (platform) values ('android'), ('ios'), ('windows');

-------------------------------------------------------------------------------
-- Grants and RLS. Admin data is read only through admin functions; users see only their own rows.
-------------------------------------------------------------------------------
revoke all on public.account_blocks, public.board_blocks, public.reports, public.support_tickets,
  public.content_consents, public.app_config from anon, authenticated;
alter table public.account_blocks enable row level security;
alter table public.board_blocks enable row level security;
alter table public.reports enable row level security;
alter table public.support_tickets enable row level security;
alter table public.content_consents enable row level security;
alter table public.app_config enable row level security;

grant select on public.reports, public.support_tickets, public.content_consents to authenticated;
create policy "reports: own" on public.reports
  for select to authenticated using (reporter_id = (select auth.uid()));
create policy "support_tickets: own" on public.support_tickets
  for select to authenticated using (user_id = (select auth.uid()));
create policy "content_consents: own" on public.content_consents
  for select to authenticated using (user_id = (select auth.uid()));

grant select on public.app_config to anon, authenticated;
create policy "app_config: everyone reads" on public.app_config
  for select to anon, authenticated using (true);

-------------------------------------------------------------------------------
-- User functions (the app calls these in step 10).
-------------------------------------------------------------------------------

/** A member reports a board, optionally one page and one person on it. At most 10 reports a day. */
create function public.report_content(p_board_id uuid, p_page_id uuid, p_user_id uuid, p_note text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null or not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  if p_page_id is not null
     and not exists (select 1 from public.pages p where p.id = p_page_id and p.board_id = p_board_id) then
    raise exception 'page_not_on_board' using errcode = 'P0001';
  end if;
  if p_user_id is not null
     and not exists (select 1 from public.board_members m where m.board_id = p_board_id and m.user_id = p_user_id) then
    raise exception 'user_not_on_board' using errcode = 'P0001';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('report_content:' || v_user::text, 0));
  if (select count(*) from public.reports r
      where r.reporter_id = v_user and r.created_at > now() - interval '1 day') >= 10 then
    raise exception 'too_many_reports' using errcode = 'P0001';
  end if;
  insert into public.reports (reporter_id, board_id, page_id, reported_user_id, note)
  values (v_user, p_board_id, p_page_id, p_user_id, nullif(btrim(coalesce(p_note, '')), ''))
  returning id into v_id;
  return v_id;
end;
$$;

/** Opens a support ticket with the device and app status. At most 5 a day. */
create function public.open_support_ticket(p_body text, p_device_info jsonb)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_user uuid := auth.uid();
  v_id uuid;
begin
  if v_user is null then
    raise exception 'not_signed_in' using errcode = '28000';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('open_support_ticket:' || v_user::text, 0));
  if (select count(*) from public.support_tickets t
      where t.user_id = v_user and t.created_at > now() - interval '1 day') >= 5 then
    raise exception 'too_many_tickets' using errcode = 'P0001';
  end if;
  insert into public.support_tickets (user_id, body, device_info)
  values (v_user, btrim(coalesce(p_body, '')), coalesce(p_device_info, '{}'::jsonb))
  returning id into v_id;
  return v_id;
end;
$$;

/** A member lets support open this board's content for 1 to 14 days. Giving it again moves the end. */
create function public.give_content_consent(p_board_id uuid, p_days int default 7)
returns timestamptz
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_until timestamptz := now() + make_interval(days => least(greatest(coalesce(p_days, 7), 1), 14));
begin
  if auth.uid() is null or not private.is_board_member(p_board_id) then
    raise exception 'not_member' using errcode = '42501';
  end if;
  insert into public.content_consents (board_id, user_id, expires_at)
  values (p_board_id, auth.uid(), v_until)
  on conflict (board_id, user_id) do update set given_at = now(), expires_at = excluded.expires_at;
  return v_until;
end;
$$;

/** Takes back the caller's consent for this board. True when there was one. */
create function public.revoke_content_consent(p_board_id uuid)
returns boolean
language sql
security definer
set search_path = ''
as $$
  with gone as (
    delete from public.content_consents c
    where c.board_id = p_board_id and c.user_id = (select auth.uid()) returning 1
  )
  select exists (select 1 from gone);
$$;

-------------------------------------------------------------------------------
-- Admin functions. Each starts with require_admin (through audit or directly) and writes one audit row.
-------------------------------------------------------------------------------

/** Finds users by part of the email or name, or by exact id. Logged, because it shows personal data. */
create function public.admin_search_users(p_query text, p_limit int default 50)
returns table (
  user_id uuid, display_name text, email text, is_anonymous boolean, created_at timestamptz,
  last_sign_in_at timestamptz, plan_id smallint, plan_kind text, plan_ends_at timestamptz,
  blocked boolean, boards_owned bigint, boards_joined bigint
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_q text := btrim(coalesce(p_query, ''));
begin
  perform private.audit('search_users', null, null, null, jsonb_build_object('query', left(v_q, 100)));
  return query
    select u.id, p.display_name, u.email::text, u.is_anonymous, u.created_at, u.last_sign_in_at,
           private.plan_of(u.id), a.kind, a.ends_at,
           exists (select 1 from public.account_blocks k where k.user_id = u.id),
           (select count(*) from public.boards b where b.owner_id = u.id),
           (select count(*) from public.board_members m where m.user_id = u.id)
    from auth.users u
    left join public.profiles p on p.id = u.id
    left join public.plan_assignments a on a.user_id = u.id
    where v_q = ''
       or u.id = private.try_uuid(v_q)
       or u.email ilike '%' || replace(replace(v_q, '%', '\%'), '_', '\_') || '%'
       or p.display_name ilike '%' || replace(replace(v_q, '%', '\%'), '_', '\_') || '%'
    order by u.created_at desc
    limit least(greatest(coalesce(p_limit, 50), 1), 200);
end;
$$;

/** One user's account, plan, block, boards (names and counts, no drawings) and devices. Logged. */
create function public.admin_user_detail(p_user_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_result jsonb;
begin
  perform private.audit('view_user', 'user', p_user_id::text, null);
  select jsonb_build_object(
    'user_id', u.id,
    'display_name', p.display_name,
    'email', u.email,
    'is_anonymous', u.is_anonymous,
    'created_at', u.created_at,
    'last_sign_in_at', u.last_sign_in_at,
    'plan', jsonb_build_object('plan_id', private.plan_of(u.id), 'kind', a.kind, 'ends_at', a.ends_at,
                               'stored_plan_id', a.plan_id),
    'block', (select to_jsonb(k) - 'user_id' from public.account_blocks k where k.user_id = u.id),
    'boards', coalesce((
      select jsonb_agg(jsonb_build_object(
        'board_id', b.id, 'name', b.name, 'kind', b.kind, 'role', m.role, 'joined_at', m.joined_at,
        'members', (select count(*) from public.board_members x where x.board_id = b.id),
        'writable', private.board_is_writable(b.id),
        'blocked', exists (select 1 from public.board_blocks bb where bb.board_id = b.id)
      ) order by m.joined_at)
      from public.board_members m join public.boards b on b.id = m.board_id
      where m.user_id = u.id), '[]'::jsonb),
    'devices', coalesce((
      select jsonb_agg(jsonb_build_object('platform', d.platform, 'updated_at', d.updated_at,
        'widget_boards', (select count(*) from public.widget_boards w where w.device_id = d.id))
        order by d.updated_at desc)
      from public.devices d where d.user_id = u.id), '[]'::jsonb),
    'open_tickets', (select count(*) from public.support_tickets t where t.user_id = u.id and t.status = 'open'),
    'reports_against', (select count(*) from public.reports r where r.reported_user_id = u.id)
  ) into v_result
  from auth.users u
  left join public.profiles p on p.id = u.id
  left join public.plan_assignments a on a.user_id = u.id
  where u.id = p_user_id;
  if v_result is null then
    raise exception 'unknown_user' using errcode = 'P0002';
  end if;
  return v_result;
end;
$$;

/** Blocks an account (the database part; the admin Edge Function also bans its sign-in). */
create function public.admin_block_user(p_user_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := private.require_admin();
begin
  if p_user_id = v_admin then
    raise exception 'cannot_block_self' using errcode = 'P0001';
  end if;
  if not exists (select 1 from auth.users u where u.id = p_user_id) then
    raise exception 'unknown_user' using errcode = 'P0002';
  end if;
  insert into public.account_blocks (user_id, blocked_by, reason) values (p_user_id, v_admin, p_reason)
  on conflict (user_id) do nothing;
  if not found then
    raise exception 'already_blocked' using errcode = 'P0001';
  end if;
  perform private.audit('block_user', 'user', p_user_id::text, p_reason);
end;
$$;

/** Removes an account block. */
create function public.admin_unblock_user(p_user_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
begin
  perform private.require_admin();
  delete from public.account_blocks k where k.user_id = p_user_id returning to_jsonb(k) into v_old;
  if v_old is null then
    raise exception 'not_blocked' using errcode = 'P0001';
  end if;
  perform private.audit('unblock_user', 'user', p_user_id::text, p_reason, jsonb_build_object('was', v_old));
end;
$$;

/**
 * Sets a user's plan. kind 'set' has no end; 'gift' and 'trial' need an end within two years.
 * Plan 1 with 'set' removes the assignment (plan 1 is the default).
 */
create function public.admin_set_plan(p_user_id uuid, p_plan_id smallint, p_kind text, p_ends_at timestamptz, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
begin
  perform private.require_admin();
  if not exists (select 1 from auth.users u where u.id = p_user_id) then
    raise exception 'unknown_user' using errcode = 'P0002';
  end if;
  if not exists (select 1 from public.plans p where p.id = p_plan_id) then
    raise exception 'unknown_plan' using errcode = 'P0002';
  end if;
  if p_kind not in ('set', 'gift', 'trial') then
    raise exception 'bad_plan_kind' using errcode = 'P0001';
  end if;
  if (p_kind = 'set') <> (p_ends_at is null)
     or (p_ends_at is not null and (p_ends_at <= now() or p_ends_at > now() + interval '2 years')) then
    raise exception 'bad_end_date' using errcode = 'P0001';
  end if;

  select to_jsonb(a) - 'user_id' into v_old from public.plan_assignments a where a.user_id = p_user_id for update;
  if p_plan_id = 1 and p_kind = 'set' then
    delete from public.plan_assignments a where a.user_id = p_user_id;
  else
    insert into public.plan_assignments (user_id, plan_id, kind, ends_at, granted_at, note)
    values (p_user_id, p_plan_id, p_kind, p_ends_at, now(), left(p_reason, 200))
    on conflict (user_id) do update
      set plan_id = excluded.plan_id, kind = excluded.kind, ends_at = excluded.ends_at,
          granted_at = excluded.granted_at, note = excluded.note;
  end if;
  perform private.audit('set_plan', 'user', p_user_id::text, p_reason,
    jsonb_build_object('old', v_old, 'new', jsonb_build_object('plan_id', p_plan_id, 'kind', p_kind, 'ends_at', p_ends_at)));
end;
$$;

/** All plans with their per-kind limits. Admins only; not logged (no personal data). */
create function public.admin_list_plans()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'plan_id', p.id, 'name', p.name, 'max_boards_total', p.max_boards_total,
      'users', (select count(*) from public.plan_assignments a
                where a.plan_id = p.id and (a.ends_at is null or a.ends_at > now())),
      'kinds', coalesce((select jsonb_agg(jsonb_build_object('kind', k.kind, 'max_boards', k.max_boards,
                                                             'max_members', k.max_members) order by k.kind)
                         from public.plan_board_kinds k where k.plan_id = p.id), '[]'::jsonb)
    ) order by p.id)
    from public.plans p), '[]'::jsonb);
end;
$$;

/**
 * Replaces a plan's limits: the total cap and the per-kind rows, as [{kind, max_boards, max_members}].
 * Member limits apply to boards made afterwards (each board keeps the limit it was made with).
 */
create function public.admin_set_plan_limits(p_plan_id smallint, p_max_boards_total int, p_kinds jsonb, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
begin
  perform private.require_admin();
  select jsonb_build_object('max_boards_total', p.max_boards_total,
    'kinds', (select jsonb_agg(to_jsonb(k) - 'plan_id' order by k.kind) from public.plan_board_kinds k where k.plan_id = p.id))
  into v_old
  from public.plans p where p.id = p_plan_id for update;
  if v_old is null then
    raise exception 'unknown_plan' using errcode = 'P0002';
  end if;
  if jsonb_typeof(p_kinds) <> 'array' or jsonb_array_length(p_kinds) = 0 then
    raise exception 'bad_limits' using errcode = 'P0001';
  end if;

  update public.plans set max_boards_total = p_max_boards_total where id = p_plan_id;
  delete from public.plan_board_kinds k where k.plan_id = p_plan_id;
  -- Bad values (unknown kind, members outside 2-50, negative counts, a kind twice) fail the table checks.
  insert into public.plan_board_kinds (plan_id, kind, max_boards, max_members)
  select p_plan_id, e ->> 'kind', (e ->> 'max_boards')::int, (e ->> 'max_members')::int
  from jsonb_array_elements(p_kinds) e;

  perform private.audit('set_plan_limits', 'plan', p_plan_id::text, p_reason,
    jsonb_build_object('old', v_old, 'new', jsonb_build_object('max_boards_total', p_max_boards_total, 'kinds', p_kinds)));
end;
$$;

/** Reports with the names of the reporter, the board and the reported person. Logged. */
create function public.admin_list_reports(p_status text default 'open', p_limit int default 100)
returns table (
  report_id uuid, created_at timestamptz, status text, note text, admin_note text,
  board_id uuid, board_name text, board_blocked boolean, page_number int,
  reporter_id uuid, reporter_name text, reported_user_id uuid, reported_name text
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.audit('list_reports', null, null, null, jsonb_build_object('status', p_status));
  return query
    select r.id, r.created_at, r.status, r.note, r.admin_note,
           b.id, b.name, exists (select 1 from public.board_blocks bb where bb.board_id = b.id), pg.number,
           r.reporter_id, rp.display_name, r.reported_user_id, tp.display_name
    from public.reports r
    join public.boards b on b.id = r.board_id
    left join public.pages pg on pg.id = r.page_id
    left join public.profiles rp on rp.id = r.reporter_id
    left join public.profiles tp on tp.id = r.reported_user_id
    where p_status is null or r.status = p_status
    order by r.created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;

/** Closes an open report as dismissed or actioned, with a note. */
create function public.admin_close_report(p_report_id uuid, p_outcome text, p_note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := private.require_admin();
begin
  if p_outcome not in ('dismissed', 'actioned') then
    raise exception 'bad_outcome' using errcode = 'P0001';
  end if;
  update public.reports r
  set status = p_outcome, closed_at = now(), closed_by = v_admin, admin_note = p_note
  where r.id = p_report_id and r.status = 'open';
  if not found then
    raise exception 'report_not_open' using errcode = 'P0001';
  end if;
  perform private.audit('close_report', 'report', p_report_id::text, p_note, jsonb_build_object('outcome', p_outcome));
end;
$$;

/** Blocks a board: view-only for everyone (enforced in step 5). Nothing is deleted. */
create function public.admin_block_board(p_board_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := private.require_admin();
begin
  if not exists (select 1 from public.boards b where b.id = p_board_id) then
    raise exception 'unknown_board' using errcode = 'P0002';
  end if;
  insert into public.board_blocks (board_id, blocked_by, reason) values (p_board_id, v_admin, p_reason)
  on conflict (board_id) do nothing;
  if not found then
    raise exception 'already_blocked' using errcode = 'P0001';
  end if;
  perform private.audit('block_board', 'board', p_board_id::text, p_reason);
end;
$$;

/** Removes a board block. */
create function public.admin_unblock_board(p_board_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old jsonb;
begin
  perform private.require_admin();
  delete from public.board_blocks k where k.board_id = p_board_id returning to_jsonb(k) into v_old;
  if v_old is null then
    raise exception 'not_blocked' using errcode = 'P0001';
  end if;
  perform private.audit('unblock_board', 'board', p_board_id::text, p_reason, jsonb_build_object('was', v_old));
end;
$$;

/**
 * Opens a board's content: its pages and the operations of one page (the live page when p_page_number is null).
 * Allowed only with an open report on the board or a member's consent that has not ended. Logged with the basis.
 */
create function public.admin_open_board(p_board_id uuid, p_page_number int, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report uuid;
  v_consent uuid;
  v_page record;
begin
  perform private.require_admin();
  if char_length(btrim(coalesce(p_reason, ''))) = 0 then
    raise exception 'reason_needed' using errcode = 'P0001';
  end if;
  select r.id into v_report from public.reports r
  where r.board_id = p_board_id and r.status = 'open' order by r.created_at limit 1;
  select c.user_id into v_consent from public.content_consents c
  where c.board_id = p_board_id and c.expires_at > now() order by c.given_at desc limit 1;
  if v_report is null and v_consent is null then
    raise exception 'no_report_or_consent' using errcode = '42501';
  end if;

  select p.id, p.number, p.created_at, p.cleared_at into v_page from public.pages p
  where p.board_id = p_board_id
    and (p.number = p_page_number or (p_page_number is null and p.cleared_at is null));
  if v_page.id is null then
    raise exception 'unknown_page' using errcode = 'P0002';
  end if;

  perform private.audit('open_board', 'board', p_board_id::text, p_reason,
    jsonb_build_object('page_number', v_page.number, 'report_id', v_report, 'consent_user_id', v_consent));

  return jsonb_build_object(
    'board', (select jsonb_build_object('board_id', b.id, 'name', b.name, 'kind', b.kind)
              from public.boards b where b.id = p_board_id),
    'pages', (select jsonb_agg(jsonb_build_object('number', p.number, 'created_at', p.created_at,
                                                  'cleared_at', p.cleared_at, 'op_count', p.op_count) order by p.number)
              from public.pages p where p.board_id = p_board_id),
    'page', jsonb_build_object('number', v_page.number, 'created_at', v_page.created_at, 'cleared_at', v_page.cleared_at),
    'operations', coalesce((
      select jsonb_agg(jsonb_build_object('id', o.id, 'page_seq', o.page_seq, 'kind', o.kind,
                                          'author_id', o.author_id, 'payload', o.payload, 'created_at', o.created_at)
                       order by o.page_seq)
      from (select * from public.operations o where o.page_id = v_page.id order by o.page_seq limit 5000) o), '[]'::jsonb)
  );
end;
$$;

/** Support tickets with the user's name. Logged. */
create function public.admin_list_tickets(p_status text default 'open', p_limit int default 100)
returns table (
  ticket_id uuid, created_at timestamptz, status text, body text, device_info jsonb, admin_note text,
  user_id uuid, display_name text, email text
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.audit('list_tickets', null, null, null, jsonb_build_object('status', p_status));
  return query
    select t.id, t.created_at, t.status, t.body, t.device_info, t.admin_note, t.user_id, p.display_name, u.email::text
    from public.support_tickets t
    left join public.profiles p on p.id = t.user_id
    left join auth.users u on u.id = t.user_id
    where p_status is null or t.status = p_status
    order by t.created_at desc
    limit least(greatest(coalesce(p_limit, 100), 1), 500);
end;
$$;

/** Closes an open support ticket with a note. */
create function public.admin_close_ticket(p_ticket_id uuid, p_note text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := private.require_admin();
begin
  update public.support_tickets t
  set status = 'closed', closed_at = now(), closed_by = v_admin, admin_note = p_note
  where t.id = p_ticket_id and t.status = 'open';
  if not found then
    raise exception 'ticket_not_open' using errcode = 'P0001';
  end if;
  perform private.audit('close_ticket', 'ticket', p_ticket_id::text, p_note);
end;
$$;

/** Sets the lowest app version allowed on a platform. */
create function public.admin_set_min_version(p_platform text, p_version text, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old text;
begin
  perform private.require_admin();
  select c.min_version into v_old from public.app_config c where c.platform = p_platform for update;
  if not found then
    raise exception 'unknown_platform' using errcode = 'P0002';
  end if;
  update public.app_config set min_version = p_version, updated_at = now() where platform = p_platform;
  perform private.audit('set_min_version', 'platform', p_platform, p_reason,
    jsonb_build_object('old', v_old, 'new', p_version));
end;
$$;

-------------------------------------------------------------------------------
-- Function grants: user functions to signed-in users; admin functions to signed-in users too,
-- because each one refuses anyone who is not a two-step admin. Nothing to anon.
-------------------------------------------------------------------------------
do $$
declare
  v_fn text;
begin
  foreach v_fn in array array[
    'public.report_content(uuid, uuid, uuid, text)',
    'public.open_support_ticket(text, jsonb)',
    'public.give_content_consent(uuid, int)',
    'public.revoke_content_consent(uuid)',
    'public.admin_search_users(text, int)',
    'public.admin_user_detail(uuid)',
    'public.admin_block_user(uuid, text)',
    'public.admin_unblock_user(uuid, text)',
    'public.admin_set_plan(uuid, smallint, text, timestamptz, text)',
    'public.admin_list_plans()',
    'public.admin_set_plan_limits(smallint, int, jsonb, text)',
    'public.admin_list_reports(text, int)',
    'public.admin_close_report(uuid, text, text)',
    'public.admin_block_board(uuid, text)',
    'public.admin_unblock_board(uuid, text)',
    'public.admin_open_board(uuid, int, text)',
    'public.admin_list_tickets(text, int)',
    'public.admin_close_ticket(uuid, text)',
    'public.admin_set_min_version(text, text, text)'
  ] loop
    execute format('revoke all on function %s from public, anon', v_fn);
    execute format('grant execute on function %s to authenticated', v_fn);
  end loop;
end;
$$;
