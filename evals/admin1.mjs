// Eval ADMIN-1 (Phase 6 step 6, docs/PLAN.md section 7): every admin action requires an admin role and two-step
// sign-in, and appears in the audit log; a normal user calling the admin functions directly is refused.
// Runs through the real Data API with real sign-ins on the local stack: every admin_* function (read from the API's
// own function list, so a new one cannot be missed) as no token, a normal user WITH a second step, a one-step admin,
// the server key, and a two-step admin. Also: the log and admin_users cannot be changed through the API.
// The admin Edge Function is checked by evals/admin_function.mjs (ADMIN-FN).
// Usage: node evals/admin1.mjs [--mutation-label NAME]   (needs: supabase start --workdir . with TOTP on)

import { createHmac, randomUUID } from 'node:crypto';
import { call, expect, makeAccount, rpc, writeEvidence } from './lib/local_stack.mjs';

const label = process.argv.includes('--mutation-label') ? process.argv[process.argv.indexOf('--mutation-label') + 1] : null;
const checks = [];
const NOBODY = '00000000-0000-0000-0000-000000000000';

/** Records one named check; a failed check does not stop the run. */
function check(name, ok, detail = '') {
  checks.push({ name, ok: Boolean(ok), detail });
  if (!ok) console.log(`FAIL ${name}: ${detail}`);
}

/** A six-digit authenticator code (RFC 6238, SHA-1, 30 s) for a base32 secret. */
function totp(secret, at = Date.now()) {
  const alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZ234567';
  let bits = '';
  for (const ch of secret.replace(/=+$/, '').toUpperCase()) bits += alphabet.indexOf(ch).toString(2).padStart(5, '0');
  const key = Buffer.from(bits.match(/.{8}/g).map((b) => parseInt(b, 2)));
  const counter = Buffer.alloc(8);
  counter.writeBigUInt64BE(BigInt(Math.floor(at / 30000)));
  const hash = createHmac('sha1', key).update(counter).digest();
  const offset = hash[hash.length - 1] & 0xf;
  return String((hash.readUInt32BE(offset) & 0x7fffffff) % 1e6).padStart(6, '0');
}

/** Enrolls an authenticator for the signed-in user and returns a two-step (aal2) access token. */
async function secondStep(token) {
  const factor = await call('POST', '/auth/v1/factors', { token, body: { factor_type: 'totp', friendly_name: `admin1-${randomUUID()}` } });
  expect(factor.status === 200, `TOTP enroll failed: ${factor.status} ${JSON.stringify(factor.body)}`);
  const challenge = await call('POST', `/auth/v1/factors/${factor.body.id}/challenge`, { token, body: {} });
  const verified = await call('POST', `/auth/v1/factors/${factor.body.id}/verify`, {
    token, body: { challenge_id: challenge.body.id, code: totp(factor.body.totp.secret) },
  });
  expect(verified.status === 200, `TOTP verify failed: ${verified.status} ${JSON.stringify(verified.body)}`);
  return verified.body.access_token;
}

// Arguments for each admin function, shaped right so a refusal can only come from the admin check.
const ARGS = {
  admin_list_audit: { p_before_id: null, p_limit: 5 },
  admin_set_feature_flag: { p_key: 'apple_sign_in', p_enabled: false, p_reason: 'admin1' },
  admin_search_users: { p_query: 'admin1', p_limit: 5 },
  admin_user_detail: { p_user_id: NOBODY },
  admin_block_user: { p_user_id: NOBODY, p_reason: 'admin1' },
  admin_unblock_user: { p_user_id: NOBODY, p_reason: 'admin1' },
  admin_set_plan: { p_user_id: NOBODY, p_plan_id: 1, p_kind: 'set', p_ends_at: null, p_reason: 'admin1' },
  admin_list_plans: {},
  admin_set_plan_limits: { p_plan_id: 9, p_max_boards_total: 1, p_kinds: [], p_reason: 'admin1' },
  admin_list_reports: { p_status: 'open', p_limit: 5 },
  admin_close_report: { p_report_id: NOBODY, p_outcome: 'dismissed', p_note: 'admin1' },
  admin_block_board: { p_board_id: NOBODY, p_reason: 'admin1' },
  admin_unblock_board: { p_board_id: NOBODY, p_reason: 'admin1' },
  admin_open_board: { p_board_id: NOBODY, p_page_number: null, p_reason: 'admin1' },
  admin_list_tickets: { p_status: 'open', p_limit: 5 },
  admin_close_ticket: { p_ticket_id: NOBODY, p_note: 'admin1' },
  admin_set_min_version: { p_platform: 'linux', p_version: '1.0.0', p_reason: 'admin1' },
  admin_delete_user: { p_user_id: NOBODY, p_confirm_email: 'nobody@example.test', p_reason: 'admin1' },
  admin_system_stats: {},
  admin_record_ban_sync: { p_user_id: NOBODY, p_ban: true, p_reason: 'admin1' },
  admin_set_setting: { p_key: 'no_such_setting', p_value: 1, p_reason: 'admin1' },
};

/** Calls a database function with the server key. */
function rpcAsServer(name, args) {
  return call('POST', `/rest/v1/rpc/${name}`, { asServer: true, body: args });
}

/** The newest audit row id, read by a two-step admin. */
async function newestAuditId(token) {
  const r = await rpc('admin_list_audit', token, { p_before_id: null, p_limit: 1 });
  return r.body?.[0]?.id ?? 0;
}

async function main() {
  // Every admin_* function the API exposes (the server key sees them all) must be in ARGS.
  const spec = await call('GET', '/rest/v1/', { asServer: true });
  const exposed = Object.keys(spec.body?.paths ?? {})
    .filter((p) => p.startsWith('/rpc/admin_')).map((p) => p.slice(5)).filter((n) => n !== 'admin_whoami').sort();
  check('every admin function the API exposes is tested', JSON.stringify(exposed) === JSON.stringify(Object.keys(ARGS).sort()),
    `exposed ${JSON.stringify(exposed)}`);

  const admin = await makeAccount('admin1-ada', 'Ada');
  const user = await makeAccount('admin1-bo', 'Bo');
  const added = await call('POST', '/rest/v1/admin_users', { asServer: true, body: { user_id: admin.id, note: 'admin1 eval' } });
  expect(added.status === 201, `adding the admin row failed: ${added.status}`);
  const adminStrong = await secondStep(admin.token);
  const userStrong = await secondStep(user.token);

  const before = await newestAuditId(adminStrong);

  // Refusals: every function, four kinds of caller.
  for (const [name, args] of Object.entries(ARGS)) {
    const anon = await rpc(name, null, args);
    check(`no token: ${name}`, anon.status === 401 || anon.status === 403, `${anon.status} ${JSON.stringify(anon.body)}`);
    const plain = await rpc(name, userStrong, args);
    check(`normal user with a second step: ${name}`, plain.status === 403 && plain.body?.message === 'not_admin',
      `${plain.status} ${JSON.stringify(plain.body)}`);
    const weak = await rpc(name, admin.token, args);
    check(`admin with only the email step: ${name}`, weak.status === 403 && weak.body?.message === 'not_admin',
      `${weak.status} ${JSON.stringify(weak.body)}`);
    const server = await rpcAsServer(name, args);
    check(`server key: ${name}`, server.status === 403 && server.body?.message === 'not_admin',
      `${server.status} ${JSON.stringify(server.body)}`);
  }
  check('refused calls added no audit rows', (await newestAuditId(adminStrong)) === before);

  // A two-step admin passes the check on every function (the fake ids then give "unknown", never not_admin).
  let logged = 0;
  for (const [name, args] of Object.entries(ARGS)) {
    const r = await rpc(name, adminStrong, args);
    check(`two-step admin passes the admin check: ${name}`, r.body?.message !== 'not_admin' && r.status !== 401,
      `${r.status} ${JSON.stringify(r.body)}`);
    if (r.status >= 200 && r.status < 300 && ['admin_set_feature_flag', 'admin_search_users', 'admin_list_reports', 'admin_list_tickets'].includes(name)) logged++;
  }
  const rows = (await rpc('admin_list_audit', adminStrong, { p_before_id: null, p_limit: 50 })).body.filter((r) => r.id > before);
  check('each successful logged action added exactly one audit row', rows.length === logged, `${rows.length} rows, ${logged} expected`);
  check('every new audit row names the admin', rows.every((r) => r.admin_id === admin.id));

  // The log and the admin list cannot be changed through the API, by anyone.
  const target = rows[0]?.id ?? before;
  for (const [who, opts] of [['two-step admin', { token: adminStrong }], ['server key', { asServer: true }]]) {
    const patch = await call('PATCH', `/rest/v1/admin_audit_log?id=eq.${target}`, { ...opts, body: { reason: 'changed' } });
    check(`${who} cannot change an audit row`, patch.status === 401 || patch.status === 403, `${patch.status}`);
    const del = await call('DELETE', `/rest/v1/admin_audit_log?id=eq.${target}`, opts);
    check(`${who} cannot delete an audit row`, del.status === 401 || del.status === 403, `${del.status}`);
    const add = await call('POST', '/rest/v1/admin_audit_log', { ...opts, body: { admin_id: admin.id, action: 'fake' } });
    check(`${who} cannot add an audit row directly`, add.status === 401 || add.status === 403, `${add.status}`);
  }
  const still = (await rpc('admin_list_audit', adminStrong, { p_before_id: target + 1, p_limit: 1 })).body?.[0];
  check('the audit row is unchanged', still?.id === target && still?.reason !== 'changed', JSON.stringify(still));

  const selfAdd = await call('POST', '/rest/v1/admin_users', { token: userStrong, body: { user_id: user.id } });
  check('a normal user cannot make themself an admin', selfAdd.status === 401 || selfAdd.status === 403, `${selfAdd.status}`);
  const readAdmins = await call('GET', '/rest/v1/admin_users?select=user_id', { token: userStrong });
  check('a normal user cannot read the admin list', readAdmins.status === 401 || readAdmins.status === 403, `${readAdmins.status}`);
  const promote = await call('PATCH', `/rest/v1/admin_users?user_id=eq.${admin.id}`, { token: adminStrong, body: { disabled_at: null } });
  check('even an admin cannot change the admin list through the API', promote.status === 401 || promote.status === 403, `${promote.status}`);
  const who = await rpc('admin_whoami', userStrong);
  check('the normal user is still not an admin', who.body?.is_admin_user === false, JSON.stringify(who.body));

  const failed = checks.filter((c) => !c.ok).length;
  const file = writeEvidence(`admin1${label ? `-MUTATION-${label}` : ''}`, {
    eval: 'ADMIN-1', when: new Date().toISOString(), functions: Object.keys(ARGS).length,
    passed: checks.length - failed, failed, checks,
  }, 'phase-6');
  console.log(`${failed === 0 ? 'ADMIN-1 PASS' : 'ADMIN-1 FAIL'} ${checks.length - failed}/${checks.length} (${file})`);
  process.exit(failed === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
