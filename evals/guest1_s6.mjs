// Eval GUEST-1 (spike S6): a guest links an email with a code and keeps the same identity and data.
// Runs against the separate local stack in spikes/s6 (supabase start --workdir spikes/s6) and reads
// the codes from its local mail catcher (Mailpit). Also checks two GUEST-2 / ACCESS cases.
// Usage: node evals/guest1_s6.mjs [--runs 3]

import { execFileSync } from 'node:child_process';
import { writeFileSync, mkdirSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = join(dirname(fileURLToPath(import.meta.url)), '..');
const SUPABASE = process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe';
const RUNS = Number(process.argv[process.argv.indexOf('--runs') + 1] || 3);

// URLs and the public key of the running local stack, read at start (no key in the repo).
const status = JSON.parse(
  execFileSync(SUPABASE, ['status', '-o', 'json', '--workdir', join(REPO, 'spikes', 's6')], {
    encoding: 'utf8',
  }),
);
const API = status.API_URL;
const MAIL = status.MAILPIT_URL;
const KEY = status.PUBLISHABLE_KEY;

/** Calls the local Supabase API and returns { status, body }. */
async function call(method, path, { token, body, prefer } = {}) {
  const headers = { apikey: KEY, 'content-type': 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  if (prefer) headers.prefer = prefer;
  const response = await fetch(`${API}${path}`, {
    method,
    headers,
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await response.text();
  return { status: response.status, body: text ? JSON.parse(text) : null };
}

/** Fails the run with a clear message when [ok] is false. */
function expect(ok, message) {
  if (!ok) throw new Error(message);
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Waits for the newest email to [address] in Mailpit and returns the 6-digit code in it. */
async function codeFor(address, after) {
  for (let i = 0; i < 30; i++) {
    const search = await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent(`to:"${address}"`)}`);
    const { messages = [] } = await search.json();
    const fresh = messages.find((m) => new Date(m.Created).getTime() >= after);
    if (fresh) {
      const message = await (await fetch(`${MAIL}/api/v1/message/${fresh.ID}`)).json();
      const match = (message.Text || message.HTML).match(/\b(\d{6})\b/);
      if (match) return match[1];
    }
    await sleep(500);
  }
  throw new Error(`no code email for ${address}`);
}

/** Starts a guest session: no email, no password, just a name. */
async function signInAsGuest(name) {
  const { status, body } = await call('POST', '/auth/v1/signup', { body: { data: { name } } });
  expect(status === 200 && body.user?.is_anonymous === true, `guest sign-in failed: ${status}`);
  return body;
}

/** Reads the boards this token can see (RLS decides). */
async function boardsOf(token) {
  const { status, body } = await call('GET', '/rest/v1/spike_boards?select=id,name,owner_id', { token });
  expect(status === 200, `reading boards failed: ${status}`);
  return body;
}

/** One full GUEST-1 run. Returns what was checked. */
async function runOnce(run) {
  const email = `s6-${Date.now()}-${run}@example.test`;
  const checks = {};

  // 1. Guest creates a board.
  const guest = await signInAsGuest('Ben');
  const guestId = guest.user.id;
  const created = await call('POST', '/rest/v1/spike_boards', {
    token: guest.access_token,
    body: { name: `Guest board ${run}` },
    prefer: 'return=representation',
  });
  expect(created.status === 201, `guest could not create a board: ${created.status}`);
  const boardId = created.body[0].id;

  // 2. Guest links an email; the code arrives by mail.
  let sentAt = Date.now() - 1000;
  const link = await call('PUT', '/auth/v1/user', { token: guest.access_token, body: { email } });
  expect(link.status === 200, `linking email failed: ${link.status} ${JSON.stringify(link.body)}`);
  const linkCode = await codeFor(email, sentAt);
  // A wrong code must be refused (otherwise anyone could claim any email).
  const wrongCode = linkCode === '000000' ? '111111' : '000000';
  const wrong = await call('POST', '/auth/v1/verify', { body: { type: 'email_change', email, token: wrongCode } });
  checks.wrongCodeRefused = wrong.status >= 400;
  const linked = await call('POST', '/auth/v1/verify', { body: { type: 'email_change', email, token: linkCode } });
  expect(linked.status === 200, `email code not accepted: ${linked.status} ${JSON.stringify(linked.body)}`);
  checks.sameIdAfterLinking = linked.body.user.id === guestId;
  checks.noLongerGuest = linked.body.user.is_anonymous === false;
  checks.boardAfterLinking = (await boardsOf(linked.body.access_token)).some((b) => b.id === boardId);

  // 3. Sign out, then sign in again on "another device" with only the email code.
  await call('POST', '/auth/v1/logout', { token: linked.body.access_token });
  sentAt = Date.now() - 1000;
  const otp = await call('POST', '/auth/v1/otp', { body: { email, create_user: false } });
  expect(otp.status === 200, `asking for a sign-in code failed: ${otp.status}`);
  const signInCode = await codeFor(email, sentAt);
  const again = await call('POST', '/auth/v1/verify', { body: { type: 'email', email, token: signInCode } });
  expect(again.status === 200, `sign-in code not accepted: ${again.status}`);
  checks.sameIdAfterNewSignIn = again.body.user.id === guestId;
  checks.boardAfterNewSignIn = (await boardsOf(again.body.access_token)).some((b) => b.id === boardId);

  // 4. ACCESS: another guest must not see that board.
  const stranger = await signInAsGuest('Stranger');
  checks.strangerSeesNothing = (await boardsOf(stranger.access_token)).every((b) => b.id !== boardId);

  // 5. GUEST-2: a second guest tries to link the same email. It must be refused clearly,
  // and must not take over or empty the first account.
  const other = await signInAsGuest('Other');
  const clash = await call('PUT', '/auth/v1/user', { token: other.access_token, body: { email } });
  checks.clashRefused = clash.status >= 400;
  checks.clashMessage = clash.body?.error_code || clash.body?.msg || String(clash.status);
  checks.firstAccountStillHasBoard = (await boardsOf(again.body.access_token)).some((b) => b.id === boardId);

  const pass =
    checks.wrongCodeRefused && checks.sameIdAfterLinking && checks.noLongerGuest && checks.boardAfterLinking &&
    checks.sameIdAfterNewSignIn && checks.boardAfterNewSignIn && checks.strangerSeesNothing;
  return { run, pass, ...checks };
}

/** Runs all GUEST-1 runs and writes the summary file. */
async function main() {
  const results = [];
  for (let run = 1; run <= RUNS; run++) {
    try {
      results.push(await runOnce(run));
    } catch (error) {
      results.push({ run, pass: false, error: error.message });
    }
    console.log(JSON.stringify(results.at(-1)));
  }
  const passed = results.filter((r) => r.pass).length;
  const summary = { eval: 'GUEST-1 (email code)', runs: RUNS, passed, passesGuest1: passed === RUNS, results };
  const out = join(REPO, 'docs', 'evidence', 'phase-1');
  mkdirSync(out, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
  writeFileSync(join(out, `s6-guest1-${stamp}.json`), JSON.stringify(summary, null, 2));
  console.log(`GUEST1 ${passed}/${RUNS} passed`);
}

main();
