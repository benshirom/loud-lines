// Eval ADMIN-FN (Phase 6 step 4, decision 0016): the "admin" Edge Function on the local stack.
// Checks: no token, a normal user and a one-step admin are refused and change nothing; a two-step admin bans and
// unbans sign-in (and a repeat repairs it); a board opens only with a reason and a report, with working photo links;
// every successful action leaves its audit row. Part of ADMIN-1.
// Usage: node evals/admin_function.mjs [--mutation-label NAME]
//   (needs: supabase start --workdir . with TOTP on; it runs `supabase functions serve` itself)

import { spawn, spawnSync } from 'node:child_process';
import { createHmac, randomUUID } from 'node:crypto';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  API, PUBLISHABLE_KEY, REPO, call, expect, makeAccount, rpc, signInWithEmailCode, sleep, writeEvidence,
} from './lib/local_stack.mjs';

const SUPABASE = process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe';
const FN = `${API}/functions/v1/admin`;
const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);
const label = process.argv.includes('--mutation-label') ? process.argv[process.argv.indexOf('--mutation-label') + 1] : null;
const checks = [];

/** Records one named check; a failed check does not stop the run, so the summary shows all of them. */
function check(name, ok, detail = '') {
  checks.push({ name, ok: Boolean(ok), detail });
  console.log(`${ok ? 'PASS' : 'FAIL'} ${name}${detail && !ok ? `: ${detail}` : ''}`);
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
  const factor = await call('POST', '/auth/v1/factors', { token, body: { factor_type: 'totp', friendly_name: `eval-${randomUUID()}` } });
  expect(factor.status === 200, `TOTP enroll failed (is TOTP on in config.jsonc and the stack restarted?): ${factor.status} ${JSON.stringify(factor.body)}`);
  const challenge = await call('POST', `/auth/v1/factors/${factor.body.id}/challenge`, { token, body: {} });
  expect(challenge.status === 200, `TOTP challenge failed: ${challenge.status} ${JSON.stringify(challenge.body)}`);
  const verified = await call('POST', `/auth/v1/factors/${factor.body.id}/verify`, {
    token, body: { challenge_id: challenge.body.id, code: totp(factor.body.totp.secret) },
  });
  expect(verified.status === 200, `TOTP verify failed: ${verified.status} ${JSON.stringify(verified.body)}`);
  return verified.body.access_token;
}

/** Calls the admin function with a token (or none). */
async function admin(token, body) {
  const headers = { apikey: PUBLISHABLE_KEY, 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  const response = await fetch(FN, { method: 'POST', headers, body: JSON.stringify(body) });
  const text = await response.text();
  let parsed = text;
  try { parsed = JSON.parse(text); } catch { /* keep the text */ }
  return { status: response.status, body: parsed };
}

/** The sign-in ban end of a user, read with the server key. */
async function bannedUntil(id) {
  const user = await call('GET', `/auth/v1/admin/users/${id}`, { asServer: true });
  const until = user.body?.banned_until;
  return until && new Date(until).getTime() > Date.now() ? until : null;
}

/** Stops the stack's own edge runtime and waits until it is gone, so no old function code can answer. */
async function stopEdgeRuntime() {
  const name = 'supabase_edge_runtime_loud-lines';
  spawnSync('docker', ['stop', name], { stdio: 'ignore' });
  for (let i = 0; i < 60; i++) {
    const ps = spawnSync('docker', ['ps', '-a', '--filter', `name=^${name}$`, '--format', '{{.Names}}'], { encoding: 'utf8' });
    if (!ps.stdout.trim()) return;
    spawnSync('docker', ['rm', '-f', name], { stdio: 'ignore' });
    await sleep(500);
  }
  throw new Error('the old edge runtime did not stop');
}

/** Runs `supabase functions serve` and waits until the admin function answers. */
async function serveFunctions() {
  await stopEdgeRuntime();
  // The function must hand out photo links on the outside address, not the stack's inside name.
  const envFile = join(mkdtempSync(join(tmpdir(), 'admin-fn-')), 'functions.env');
  writeFileSync(envFile, `PUBLIC_SUPABASE_URL=${API}
`);
  const child = spawn(SUPABASE, ['functions', 'serve', '--workdir', REPO, '--env-file', envFile], { stdio: 'pipe' });
  let log = '';
  child.stdout.on('data', (d) => { log += d; });
  child.stderr.on('data', (d) => { log += d; });
  for (let i = 0; i < 120; i++) {
    await sleep(1000);
    try {
      const r = await admin(null, {});
      if (r.status === 401) return child;
    } catch { /* not up yet */ }
  }
  child.kill();
  throw new Error(`functions serve did not start:\n${log.slice(-2000)}`);
}

async function main() {
  const server = await serveFunctions();
  try {
    // People: Ada (admin), Bo (normal user, owns a board with a photo), Cy (member who reports it).
    const ada = await makeAccount('admin-fn-ada', 'Ada');
    const bo = await makeAccount('admin-fn-bo', 'Bo');
    const cyEmail = `admin-fn-cy-${Date.now()}@example.test`;
    const made = await call('POST', '/auth/v1/admin/users', { asServer: true, body: { email: cyEmail, email_confirm: true, user_metadata: { name: 'Cy' } } });
    expect(made.status === 200, `making Cy failed: ${made.status}`);
    const cySession = await signInWithEmailCode(cyEmail);
    const cy = { id: cySession.user.id, token: cySession.access_token, refresh: cySession.refresh_token };

    const addAdmin = await call('POST', '/rest/v1/admin_users', { asServer: true, body: { user_id: ada.id, note: 'eval' } });
    expect(addAdmin.status === 201, `adding the admin row failed: ${addAdmin.status} ${JSON.stringify(addAdmin.body)}`);
    const adaStrong = await secondStep(ada.token);

    const board = (await rpc('create_board', bo.token, { p_name: 'Admin eval', p_kind: 'couple' })).body;
    const code = (await rpc('create_invite', bo.token, { p_board_id: board })).body[0].code;
    expect((await rpc('join_board', cy.token, { p_code: code })).body.status === 'joined', 'Cy could not join');
    const page = (await call('GET', `/rest/v1/pages?board_id=eq.${board}&cleared_at=is.null&select=id`, { token: bo.token })).body[0].id;
    const photoPath = `${board}/photos/${randomUUID()}.png`;
    const upload = await call('POST', `/storage/v1/object/board-files/${photoPath}`, { token: bo.token, raw: PNG, contentType: 'image/png' });
    expect(upload.status === 200, `photo upload failed: ${upload.status} ${JSON.stringify(upload.body)}`);
    const op = await call('POST', '/rest/v1/operations', {
      token: bo.token,
      body: { id: randomUUID(), board_id: board, page_id: page, kind: 'photo', payload: { path: photoPath, x: 0, y: 0, w: 1, h: 1 } },
    });
    expect(op.status === 201, `photo operation failed: ${op.status} ${JSON.stringify(op.body)}`);

    // Refusals change nothing.
    check('no token is refused (401)', (await admin(null, { action: 'ban_user', user_id: cy.id, reason: 'x' })).status === 401);
    const asUser = await admin(bo.token, { action: 'ban_user', user_id: cy.id, reason: 'x' });
    check('a normal user cannot ban (403 not_admin)', asUser.status === 403 && asUser.body?.error === 'not_admin', JSON.stringify(asUser));
    const asWeakAdmin = await admin(ada.token, { action: 'ban_user', user_id: cy.id, reason: 'x' });
    check('an admin with only the email step cannot ban (403)', asWeakAdmin.status === 403, JSON.stringify(asWeakAdmin));
    check('after the refusals Cy is not banned', (await bannedUntil(cy.id)) === null);
    const openAsUser = await admin(cy.token, { action: 'open_board', board_id: board, reason: 'x' });
    check('a normal user cannot open a board (403)', openAsUser.status === 403, JSON.stringify(openAsUser));
    check('a request without a reason is refused (400)',
      (await admin(adaStrong, { action: 'ban_user', user_id: cy.id })).body?.error === 'reason_needed');
    check('an unknown action is refused (400)', (await admin(adaStrong, { action: 'drop_table', reason: 'x' })).status === 400);

    // Ban and unban.
    const ban = await admin(adaStrong, { action: 'ban_user', user_id: cy.id, reason: 'eval: spam' });
    check('a two-step admin bans a user (200)', ban.status === 200 && ban.body?.blocked === true, JSON.stringify(ban));
    check('the sign-in ban is set', (await bannedUntil(cy.id)) !== null);
    const refresh = await call('POST', '/auth/v1/token?grant_type=refresh_token', { body: { refresh_token: cy.refresh } });
    check('the banned user cannot refresh the session', refresh.status !== 200, `status ${refresh.status}`);
    // Simulate a half-done ban (database blocked, sign-in not banned): pressing again repairs it.
    await call('PUT', `/auth/v1/admin/users/${cy.id}`, { asServer: true, body: { ban_duration: 'none' } });
    const again = await admin(adaStrong, { action: 'ban_user', user_id: cy.id, reason: 'eval: repeat' });
    check('banning again repairs a half-done ban', again.status === 200 && again.body?.repeated === true && (await bannedUntil(cy.id)) !== null,
      JSON.stringify(again));
    const unban = await admin(adaStrong, { action: 'unban_user', user_id: cy.id, reason: 'eval: mistake' });
    check('a two-step admin unbans (200)', unban.status === 200 && unban.body?.blocked === false, JSON.stringify(unban));
    check('the sign-in ban is lifted', (await bannedUntil(cy.id)) === null);
    let back = null;
    try { back = await signInWithEmailCode(cyEmail); } catch (e) { back = null; }
    check('the unbanned user signs in again', back?.user?.id === cy.id);

    // Opening a board needs a report (or consent).
    const noReport = await admin(adaStrong, { action: 'open_board', board_id: board, reason: 'curious' });
    check('without a report the board does not open (403)', noReport.status === 403 && noReport.body?.error === 'no_report_or_consent',
      JSON.stringify(noReport));
    const reported = await rpc('report_content', back.access_token, { p_board_id: board, p_page_id: null, p_user_id: bo.id, p_note: 'eval' });
    expect(reported.status === 200, `report failed: ${reported.status} ${JSON.stringify(reported.body)}`);
    const opened = await admin(adaStrong, { action: 'open_board', board_id: board, reason: 'eval: checking the report' });
    check('with a report the board opens (200)', opened.status === 200 && opened.body?.operations?.length === 1, JSON.stringify(opened).slice(0, 300));
    const link = opened.body?.photos?.[photoPath];
    check('the opened board has a link for its photo', typeof link === 'string');
    if (link) {
      const file = await fetch(link.startsWith('http') ? link : `${API}/storage/v1${link}`);
      const bytes = Buffer.from(await file.arrayBuffer());
      check('the photo link downloads the photo', file.status === 200 && bytes.equals(PNG), `status ${file.status}`);
    }

    // The audit log has exactly the successful actions, by Ada.
    const log = await rpc('admin_list_audit', adaStrong, { p_limit: 200 });
    const mine = (log.body ?? []).filter((row) => row.target_id === cy.id || row.target_id === board);
    const actions = mine.map((row) => row.action).reverse();
    check('the audit log has block, the ban repair, unblock and one opening, in order',
      JSON.stringify(actions) === JSON.stringify(['block_user', 'sync_ban', 'unblock_user', 'open_board']), JSON.stringify(actions));
    check('every audit row names Ada', mine.every((row) => row.admin_id === ada.id));
  } finally {
    server.kill();
  }

  const failed = checks.filter((c) => !c.ok).length;
  const file = writeEvidence(`admin-fn${label ? `-MUTATION-${label}` : ''}`, {
    eval: 'ADMIN-FN', when: new Date().toISOString(), passed: checks.length - failed, failed, checks,
  }, 'phase-6');
  console.log(`${failed === 0 ? 'ADMIN-FN PASS' : 'ADMIN-FN FAIL'} ${checks.length - failed}/${checks.length} (${file})`);
  process.exit(failed === 0 ? 0 : 1);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
