// Eval ADMIN-1, hosted part (Phase 6 step 11): on the hosted project, no token and a fresh guest (a normal user)
// are refused by every admin_* function, the admin Edge Function and the admin tables. The guest deletes itself
// at the end. Reads the URL and publishable key from C:\dev\secrets\supabase-client.json (never printed).
// Usage: node evals/admin1_hosted.mjs

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = join(dirname(fileURLToPath(import.meta.url)), '..');
const keys = JSON.parse(readFileSync('C:\\dev\\secrets\\supabase-client.json', 'utf8'));
const API = keys.SUPABASE_URL;
const KEY = keys.SUPABASE_PUBLISHABLE_KEY;
const NOBODY = '00000000-0000-0000-0000-000000000000';
const checks = [];

// The same functions and argument shapes as evals/admin1.mjs.
const ARGS = {
  admin_list_audit: { p_before_id: null, p_limit: 5 },
  admin_set_feature_flag: { p_key: 'apple_sign_in', p_enabled: false, p_reason: 'probe' },
  admin_search_users: { p_query: 'probe', p_limit: 5 },
  admin_user_detail: { p_user_id: NOBODY },
  admin_block_user: { p_user_id: NOBODY, p_reason: 'probe' },
  admin_unblock_user: { p_user_id: NOBODY, p_reason: 'probe' },
  admin_set_plan: { p_user_id: NOBODY, p_plan_id: 1, p_kind: 'set', p_ends_at: null, p_reason: 'probe' },
  admin_list_plans: {},
  admin_set_plan_limits: { p_plan_id: 9, p_max_boards_total: 1, p_kinds: [], p_reason: 'probe' },
  admin_list_reports: { p_status: 'open', p_limit: 5 },
  admin_close_report: { p_report_id: NOBODY, p_outcome: 'dismissed', p_note: 'probe' },
  admin_block_board: { p_board_id: NOBODY, p_reason: 'probe' },
  admin_unblock_board: { p_board_id: NOBODY, p_reason: 'probe' },
  admin_open_board: { p_board_id: NOBODY, p_page_number: null, p_reason: 'probe' },
  admin_list_tickets: { p_status: 'open', p_limit: 5 },
  admin_close_ticket: { p_ticket_id: NOBODY, p_note: 'probe' },
  admin_set_min_version: { p_platform: 'linux', p_version: '1.0.0', p_reason: 'probe' },
  admin_delete_user: { p_user_id: NOBODY, p_confirm_email: 'nobody@example.test', p_reason: 'probe' },
  admin_system_stats: {},
  admin_record_ban_sync: { p_user_id: NOBODY, p_ban: true, p_reason: 'probe' },
  admin_set_setting: { p_key: 'no_such_setting', p_value: 1, p_reason: 'probe' },
};

/** Records one named check. */
function check(name, ok, detail = '') {
  checks.push({ name, ok: Boolean(ok), detail });
  if (!ok) console.log(`FAIL ${name}: ${detail}`);
}

/** Calls the hosted API with the public key and an optional user token. */
async function call(method, path, token, body) {
  const headers = { apikey: KEY, 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  const r = await fetch(`${API}${path}`, { method, headers, body: body === undefined ? undefined : JSON.stringify(body) });
  const text = await r.text();
  let parsed = text;
  try { parsed = JSON.parse(text); } catch { /* keep text */ }
  return { status: r.status, body: parsed };
}

const guest = await call('POST', '/auth/v1/signup', null, { data: { name: 'Admin probe' } });
if (guest.status !== 200 || !guest.body?.access_token) throw new Error(`guest sign-in failed: ${guest.status}`);
const token = guest.body.access_token;

try {
  for (const [name, args] of Object.entries(ARGS)) {
    const anon = await call('POST', `/rest/v1/rpc/${name}`, null, args);
    check(`no token: ${name}`, anon.status === 401 || anon.status === 403 || anon.status === 404, `${anon.status}`);
    const user = await call('POST', `/rest/v1/rpc/${name}`, token, args);
    check(`guest: ${name}`, user.status === 403 && user.body?.message === 'not_admin', `${user.status} ${JSON.stringify(user.body)}`);
  }
  const fnNoToken = await call('POST', '/functions/v1/admin', null, { action: 'ban_user', user_id: NOBODY, reason: 'probe' });
  check('admin function, no token', fnNoToken.status === 401, `${fnNoToken.status}`);
  const fnGuest = await call('POST', '/functions/v1/admin', token, { action: 'ban_user', user_id: NOBODY, reason: 'probe' });
  check('admin function, guest', fnGuest.status === 403 && fnGuest.body?.error === 'not_admin', `${fnGuest.status} ${JSON.stringify(fnGuest.body)}`);
  for (const table of ['admin_users', 'admin_audit_log', 'account_blocks', 'board_blocks', 'admin_settings']) {
    const read = await call('GET', `/rest/v1/${table}?select=*&limit=1`, token);
    check(`guest cannot read ${table}`, read.status === 401 || read.status === 403, `${read.status}`);
  }
  const selfAdmin = await call('POST', '/rest/v1/admin_users', token, { user_id: guest.body.user.id });
  check('guest cannot make itself an admin', selfAdmin.status === 401 || selfAdmin.status === 403, `${selfAdmin.status}`);
  const who = await call('POST', '/rest/v1/rpc/admin_whoami', token, {});
  check('whoami says the guest is not an admin', who.body?.is_admin_user === false, JSON.stringify(who.body));
  const blockedAnon = await call('POST', '/rest/v1/rpc/my_blocked_people', null, {});
  check('no token cannot read a blocked list', [401, 403, 404].includes(blockedAnon.status), `${blockedAnon.status}`);
  const blockedGuest = await call('POST', '/rest/v1/rpc/my_blocked_people', token, {});
  check('a new guest has an empty blocked list', blockedGuest.status === 200 && Array.isArray(blockedGuest.body) && blockedGuest.body.length === 0, `${blockedGuest.status}`);
  const config = await call('GET', '/rest/v1/app_config?select=platform,min_version', null);
  check('anyone reads the minimum versions (3 platforms)', config.status === 200 && config.body.length === 3, `${config.status}`);
} finally {
  const gone = await call('POST', '/rest/v1/rpc/delete_my_account', token, {});
  check('the probe guest deleted itself', gone.status === 204 || gone.status === 200, `${gone.status}`);
}

const failed = checks.filter((c) => !c.ok).length;
const out = join(REPO, 'docs', 'evidence', 'phase-6');
mkdirSync(out, { recursive: true });
const file = join(out, `admin1-hosted-${new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19)}.json`);
writeFileSync(file, JSON.stringify({ eval: 'ADMIN-1 hosted', when: new Date().toISOString(), passed: checks.length - failed, failed, checks }, null, 2));
console.log(`${failed === 0 ? 'ADMIN-1 HOSTED PASS' : 'ADMIN-1 HOSTED FAIL'} ${checks.length - failed}/${checks.length} (${file})`);
process.exit(failed === 0 ? 0 : 1);
