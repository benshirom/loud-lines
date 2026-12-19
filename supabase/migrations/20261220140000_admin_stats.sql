-- Phase 6 step 9 (decision 0016): numbers for the admin System page, and the settings they are measured against.
-- Owns admin_settings, admin_set_setting and admin_system_stats. Used by the admin site.
-- The realtime figure is an upper estimate from our own tables: live point batches are not stored.

-------------------------------------------------------------------------------
-- admin_settings: numbers the System page compares against. Values from supabase.com/docs (checked 2026-12-19):
-- Realtime messages: Free 2 million a month (no overage, grace period), Pro 5 million, then 2.50 USD per million.
-------------------------------------------------------------------------------
create table public.admin_settings (
  key text primary key check (key ~ '^[a-z0-9_]{1,40}$'),
  value numeric not null check (value >= 0),
  note text check (char_length(note) <= 200)
);
insert into public.admin_settings (key, value, note) values
  ('realtime_quota_month', 2000000, 'Realtime messages per month in the current Supabase plan (Free 2M, Pro 5M).'),
  ('realtime_usd_per_million', 2.5, 'Price per million messages above the quota (Pro). Free has no overage.'),
  ('live_batches_per_minute', 300, 'Budget of live batches per drawing minute per device (COST-2, decision 0004).');

revoke all on public.admin_settings from anon, authenticated;
alter table public.admin_settings enable row level security;

/** Changes one setting and logs the old and new value. Admins only. */
create function public.admin_set_setting(p_key text, p_value numeric, p_reason text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_old numeric;
begin
  perform private.require_admin();
  select s.value into v_old from public.admin_settings s where s.key = p_key for update;
  if not found then
    raise exception 'unknown_setting' using errcode = 'P0002';
  end if;
  update public.admin_settings set value = p_value where key = p_key;
  perform private.audit('set_setting', 'setting', p_key, p_reason, jsonb_build_object('old', v_old, 'new', p_value));
end;
$$;

/**
 * Counts for the System page: people, boards, drawing per day, a realtime upper estimate against the quota,
 * devices, open work, switches and minimum versions. No personal data, so it is not logged.
 */
create function public.admin_system_stats()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_settings jsonb;
  v_weighted bigint;
  v_minutes bigint;
  v_estimate numeric;
  v_quota numeric;
begin
  perform private.require_admin();
  select jsonb_object_agg(s.key, s.value) into v_settings from public.admin_settings s;

  -- Each (board, author, minute) with a stored line was a drawing minute. Every member of that board counts:
  -- the sender's batches and each other member's copy are all messages (assumes everyone was online: upper bound).
  select count(*), coalesce(sum(m.members), 0) into v_minutes, v_weighted
  from (
    select distinct o.board_id, o.author_id, date_trunc('minute', o.created_at) as minute
    from public.operations o
    where o.created_at > now() - interval '30 days' and o.author_id is not null
  ) d
  join lateral (select count(*) as members from public.board_members bm where bm.board_id = d.board_id) m on true;
  v_estimate := v_weighted * (v_settings ->> 'live_batches_per_minute')::numeric;
  v_quota := (v_settings ->> 'realtime_quota_month')::numeric;

  return jsonb_build_object(
    'at', now(),
    'users', (select jsonb_build_object(
      'total', count(*),
      'guests', count(*) filter (where u.is_anonymous),
      'new_7d', count(*) filter (where u.created_at > now() - interval '7 days'),
      'signed_in_7d', count(*) filter (where u.last_sign_in_at > now() - interval '7 days'),
      'blocked', (select count(*) from public.account_blocks)
    ) from auth.users u),
    'boards', jsonb_build_object(
      'total', (select count(*) from public.boards),
      'blocked', (select count(*) from public.board_blocks),
      'drawn_on_7d', (select count(distinct o.board_id) from public.operations o where o.created_at > now() - interval '7 days')
    ),
    'drawing_by_day', coalesce((
      select jsonb_agg(jsonb_build_object('day', d.day, 'operations', d.ops, 'people', d.people) order by d.day)
      from (
        select g.day::date as day,
               count(o.id) as ops,
               count(distinct o.author_id) as people
        from generate_series(current_date - 13, current_date, interval '1 day') g(day)
        left join public.operations o on o.created_at >= g.day and o.created_at < g.day + interval '1 day'
        group by g.day
      ) d), '[]'::jsonb),
    'realtime', jsonb_build_object(
      'drawing_minutes_30d', v_minutes,
      'messages_30d_upper', v_estimate,
      'quota_month', v_quota,
      'share_of_quota', case when v_quota > 0 then round(v_estimate / v_quota, 3) else null end,
      'usd_above_quota_upper', ceil(greatest(v_estimate - v_quota, 0) / 1000000)
                               * (v_settings ->> 'realtime_usd_per_million')::numeric
    ),
    'devices', jsonb_build_object(
      'android', (select count(*) from public.devices d where d.platform = 'android'),
      'ios', (select count(*) from public.devices d where d.platform = 'ios'),
      'widget_boards', (select count(*) from public.widget_boards)
    ),
    'open', jsonb_build_object(
      'reports', (select count(*) from public.reports r where r.status = 'open'),
      'tickets', (select count(*) from public.support_tickets t where t.status = 'open')
    ),
    'settings', v_settings,
    'feature_flags', (select jsonb_agg(jsonb_build_object('key', f.key, 'enabled', f.enabled, 'note', f.note) order by f.key)
                      from public.feature_flags f),
    'min_versions', (select jsonb_object_agg(c.platform, c.min_version) from public.app_config c)
  );
end;
$$;

revoke all on function public.admin_set_setting(text, numeric, text) from public, anon;
revoke all on function public.admin_system_stats() from public, anon;
grant execute on function public.admin_set_setting(text, numeric, text) to authenticated;
grant execute on function public.admin_system_stats() to authenticated;
