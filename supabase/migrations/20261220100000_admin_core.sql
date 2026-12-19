-- Phase 6 step 2 (decision 0016): who is an admin, the append-only audit log, and the server-side admin check.
-- Owns admin_users, admin_audit_log, private.is_admin, private.require_admin, private.audit, admin_whoami,
-- admin_list_audit and the first admin action admin_set_feature_flag. Used by the admin site and the admin Edge Function.

-------------------------------------------------------------------------------
-- admin_users: added only by a script Ben runs with the service role, never from the site.
-------------------------------------------------------------------------------
create table public.admin_users (
  user_id uuid primary key references auth.users (id) on delete cascade,
  added_at timestamptz not null default now(),
  disabled_at timestamptz,
  note text check (char_length(note) <= 200)
);

revoke all on public.admin_users from anon, authenticated;
alter table public.admin_users enable row level security;
-- No policies: nobody reads or writes it through the API. Admin functions read it as the owner.

-------------------------------------------------------------------------------
-- admin_audit_log: one row per admin action, never changed or removed.
-- admin_id has no foreign key on purpose: the log must outlive a deleted admin account.
-------------------------------------------------------------------------------
create table public.admin_audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  admin_id uuid not null,
  action text not null check (action ~ '^[a-z_]{1,60}$'),
  target_kind text check (target_kind ~ '^[a-z_]{1,30}$'),
  target_id text check (char_length(target_id) <= 100),
  reason text check (char_length(reason) <= 500),
  details jsonb not null default '{}'::jsonb check (pg_column_size(details) <= 8000)
);

create index admin_audit_log_at on public.admin_audit_log (at desc);

revoke all on public.admin_audit_log from anon, authenticated, service_role;
alter table public.admin_audit_log enable row level security;
-- No policies and no grants: rows are added only by private.audit() and read only by admin_list_audit().

/** Refuses any change to an audit row, for every role. */
create function private.refuse_audit_change()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'admin_audit_log is append only' using errcode = '42501';
end;
$$;

create trigger admin_audit_log_no_update_delete
  before update or delete on public.admin_audit_log
  for each row execute function private.refuse_audit_change();

create trigger admin_audit_log_no_truncate
  before truncate on public.admin_audit_log
  for each statement execute function private.refuse_audit_change();

-------------------------------------------------------------------------------
-- The admin check. An admin needs the row, not disabled, AND a two-step session (aal2) in this token.
-------------------------------------------------------------------------------

/** True when the caller is an enabled admin signed in with both steps. */
create function private.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select auth.jwt() ->> 'aal'), '') = 'aal2'
     and exists (
       select 1 from public.admin_users a
       where a.user_id = (select auth.uid()) and a.disabled_at is null
     );
$$;

/** Returns the caller's id when they are an admin; otherwise stops the whole request with not_admin. */
create function private.require_admin()
returns uuid
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not private.is_admin() then
    raise exception 'not_admin' using errcode = '42501';
  end if;
  return auth.uid();
end;
$$;

/** Adds one audit row for the calling admin. Called inside each admin function, in the same transaction. */
create function private.audit(
  p_action text,
  p_target_kind text,
  p_target_id text,
  p_reason text,
  p_details jsonb default '{}'::jsonb
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id bigint;
begin
  insert into public.admin_audit_log (admin_id, action, target_kind, target_id, reason, details)
  values (private.require_admin(), p_action, p_target_kind, p_target_id, p_reason, coalesce(p_details, '{}'::jsonb))
  returning id into v_id;
  return v_id;
end;
$$;

revoke all on function private.refuse_audit_change() from public;
revoke all on function private.is_admin() from public;
revoke all on function private.require_admin() from public;
revoke all on function private.audit(text, text, text, text, jsonb) from public;

-------------------------------------------------------------------------------
-- Functions the admin site calls.
-------------------------------------------------------------------------------

/** Tells the site whether the caller is an admin and whether this session already has the second step. */
create function public.admin_whoami()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select jsonb_build_object(
    'is_admin_user', exists (
      select 1 from public.admin_users a
      where a.user_id = (select auth.uid()) and a.disabled_at is null
    ),
    'aal', coalesce((select auth.jwt() ->> 'aal'), 'aal1')
  );
$$;

/** Lists audit rows, newest first, older than p_before_id when given. Admins only. */
create function public.admin_list_audit(p_before_id bigint default null, p_limit int default 50)
returns setof public.admin_audit_log
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform private.require_admin();
  return query
    select * from public.admin_audit_log l
    where p_before_id is null or l.id < p_before_id
    order by l.id desc
    limit least(greatest(coalesce(p_limit, 50), 1), 200);
end;
$$;

/** Turns a feature switch on or off and logs it with the old and new value. Admins only. */
create function public.admin_set_feature_flag(p_key text, p_enabled boolean, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old boolean;
begin
  perform private.require_admin();
  select f.enabled into v_old from public.feature_flags f where f.key = p_key for update;
  if not found then
    raise exception 'unknown_flag' using errcode = 'P0002';
  end if;
  update public.feature_flags set enabled = p_enabled where key = p_key;
  perform private.audit('set_feature_flag', 'feature_flag', p_key, p_reason,
    jsonb_build_object('old', v_old, 'new', p_enabled));
end;
$$;

revoke all on function public.admin_whoami() from public, anon;
revoke all on function public.admin_list_audit(bigint, int) from public, anon;
revoke all on function public.admin_set_feature_flag(text, boolean, text) from public, anon;
grant execute on function public.admin_whoami() to authenticated;
grant execute on function public.admin_list_audit(bigint, int) to authenticated;
grant execute on function public.admin_set_feature_flag(text, boolean, text) to authenticated;
