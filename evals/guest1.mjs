// Eval GUEST-1 (Phase 3, real schema): a guest draws on their own board, links an email with a code,
// and keeps the same user id, board, membership and lines; then signs in again with only a code.
// Google and Apple are not covered here (no OAuth clients on the local stack): see decision 0010.
// Usage: node evals/guest1.mjs [--runs 3]   (needs: supabase start --workdir .)

import {
  call, rpc, expect, signInAsGuest, codeFor, signInWithEmailCode, writeEvidence,
} from './lib/local_stack.mjs';

const RUNS = Number(process.argv[process.argv.indexOf('--runs') + 1] || 3);

/** Reads what this token can see of one board: board, membership role and number of lines. */
async function viewOf(token, board) {
  const boards = await call('GET', `/rest/v1/boards?id=eq.${board}&select=id`, { token });
  const members = await call('GET', `/rest/v1/board_members?board_id=eq.${board}&select=user_id,role`, { token });
  const ops = await call('GET', `/rest/v1/operations?board_id=eq.${board}&select=id,author_id`, { token });
  return { boards: boards.body.length, members: members.body, ops: ops.body };
}

/** One full GUEST-1 run. */
async function runOnce(run) {
  const checks = {};
  const email = `guest1-${Date.now()}-${run}@example.test`;

  const guest = await signInAsGuest('Gili');
  const guestId = guest.user.id;
  const board = (await rpc('create_board', guest.access_token, { p_name: 'Guest board', p_kind: 'couple' })).body;
  const page = (await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id`, { token: guest.access_token })).body[0].id;
  const drawn = await call('POST', '/rest/v1/operations', {
    token: guest.access_token, body: { id: crypto.randomUUID(), board_id: board, page_id: page, kind: 'stroke', payload: { p: [1] } },
  });
  expect(drawn.status === 201, `guest could not draw: ${drawn.status}`);

  let sentAt = Date.now() - 1000;
  const link = await call('PUT', '/auth/v1/user', { token: guest.access_token, body: { email } });
  expect(link.status === 200, `linking email failed: ${link.status} ${JSON.stringify(link.body)}`);
  const code = await codeFor(email, sentAt);
  const wrong = await call('POST', '/auth/v1/verify', {
    body: { type: 'email_change', email, token: code === '000000' ? '111111' : '000000' },
  });
  checks.wrongCodeRefused = wrong.status >= 400;
  const linked = await call('POST', '/auth/v1/verify', { body: { type: 'email_change', email, token: code } });
  expect(linked.status === 200, `email code not accepted: ${linked.status} ${JSON.stringify(linked.body)}`);
  checks.sameId = linked.body.user.id === guestId;
  checks.noLongerGuest = linked.body.user.is_anonymous === false;
  const after = await viewOf(linked.body.access_token, board);
  checks.boardKept = after.boards === 1;
  checks.stillOwner = after.members.some((m) => m.user_id === guestId && m.role === 'owner');
  checks.linesKept = after.ops.length === 1 && after.ops[0].author_id === guestId;
  const profile = await call('GET', `/rest/v1/profiles?id=eq.${guestId}&select=display_name`, { token: linked.body.access_token });
  checks.nameKept = profile.body[0]?.display_name === 'Gili';

  await call('POST', '/auth/v1/logout', { token: linked.body.access_token });
  sentAt = Date.now() - 1000;
  const again = await signInWithEmailCode(email);
  checks.sameIdOnNewDevice = again.user.id === guestId;
  const later = await viewOf(again.access_token, board);
  checks.boardOnNewDevice = later.boards === 1 && later.ops.length === 1;

  return { run, pass: Object.values(checks).every(Boolean), ...checks };
}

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
const file = writeEvidence('guest1', { eval: 'GUEST-1 (email code, Phase 3 schema)', runs: RUNS, passed, pass: passed === RUNS, results });
console.log(`GUEST1 ${passed}/${RUNS} passed -> ${file}`);
process.exit(passed === RUNS ? 0 : 1);
