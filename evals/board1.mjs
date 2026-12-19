// Eval BOARD-1 (Phase 4 server rules under load): joins, clears and join tries at the same moment,
// and a resent operation. Backs PLAN-1 (member limit via invites), CLEAR-1 and sync rule 2 (decision 0011).
// Usage: node evals/board1.mjs   (needs: supabase start --workdir .)

import { randomUUID } from 'node:crypto';
import { call, rpc, expect, makeAccount, signInAsGuest, writeEvidence } from './lib/local_stack.mjs';

/** Runs the checks and returns them. */
async function run() {
  const checks = {};
  const owner = await makeAccount('b1owner', 'Owner');
  const made = await rpc('create_board', owner.token, { p_name: 'Ours', p_kind: 'couple' });
  expect(made.status === 200, `create_board failed: ${made.status} ${JSON.stringify(made.body)}`);
  const board = made.body;
  const invite = await rpc('create_invite', owner.token, { p_board_id: board });
  expect(invite.status === 200, `create_invite failed: ${invite.status} ${JSON.stringify(invite.body)}`);
  const code = invite.body[0].code;

  // 6 people join a couple board with the same code at the same moment: exactly 1 gets in.
  // Joiners are guests (as most people who get an invite will be); this also keeps CI under the email sign-in limit.
  const joiners = (await Promise.all(Array.from({ length: 6 }, (_, i) => signInAsGuest(`J${i}`))))
    .map((g) => ({ id: g.user.id, token: g.access_token }));
  const joins = await Promise.all(joiners.map((j) => rpc('join_board', j.token, { p_code: code })));
  const statuses = joins.map((r) => r.body?.status);
  checks.join_statuses = statuses;
  checks['6 joins at once: exactly 1 joined'] = statuses.filter((s) => s === 'joined').length === 1;
  checks['6 joins at once: the other 5 hear board_full'] = statuses.filter((s) => s === 'board_full').length === 5;
  const members = await call('GET', `/rest/v1/board_members?board_id=eq.${board}&select=user_id`, { asServer: true });
  checks['couple board ends with exactly 2 members'] = members.body.length === 2;

  // One person tries 15 codes at once (14 wrong, 1 right): only 10 tries count in 10 minutes.
  // The guesser already used 1 try in the joins above, so 9 go through and 6 are refused.
  const guesser = joiners.find((j, i) => statuses[i] !== 'joined');
  const second = await makeAccount('b1owner2', 'Owner2');
  const board2 = (await rpc('create_board', second.token, { p_name: 'Theirs', p_kind: 'couple' })).body;
  const code2 = (await rpc('create_invite', second.token, { p_board_id: board2 })).body[0].code;
  const tries = await Promise.all(
    Array.from({ length: 15 }, (_, i) => rpc('join_board', guesser.token, { p_code: i === 14 ? code2 : `WRONG${i}` })),
  );
  const tryStatuses = tries.map((r) => r.body?.status);
  checks.try_statuses = tryStatuses;
  checks['15 tries at once (1 used before): 6 refused as too_many_tries'] =
    tryStatuses.filter((s) => s === 'too_many_tries').length === 6;
  const after = await rpc('join_board', guesser.token, { p_code: code2 });
  checks['after the burst the good code is still refused'] = after.body?.status === 'too_many_tries';

  // 10 clears of the same page at the same moment: exactly one new page.
  const pages = await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id`, { token: owner.token });
  const page1 = pages.body[0].id;
  const clears = await Promise.all(
    Array.from({ length: 10 }, () => rpc('clear_page', owner.token, { p_board_id: board, p_page_id: page1 })),
  );
  const newPages = new Set(clears.filter((r) => r.status === 200).map((r) => r.body));
  checks['10 clears at once: all succeed'] = clears.every((r) => r.status === 200);
  checks['10 clears at once: one new page'] = newPages.size === 1 && !newPages.has(page1);
  const allPages = await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id,cleared_at`, { token: owner.token });
  checks['board has 2 pages, 1 live'] =
    allPages.body.length === 2 && allPages.body.filter((p) => p.cleared_at === null).length === 1;

  // Sending the same operation twice is harmless (sync rule 2): the second is refused, one row stays.
  const live = [...newPages][0];
  const op = { id: randomUUID(), board_id: board, page_id: live, kind: 'stroke', payload: { points: [[0.1, 0.1, 0]] } };
  const first = await call('POST', '/rest/v1/operations', { token: owner.token, body: op });
  const again = await call('POST', '/rest/v1/operations', { token: owner.token, body: op });
  checks.resend_statuses = [first.status, again.status];
  checks['a resent operation is refused as a duplicate (409)'] = first.status === 201 && again.status === 409;
  const rows = await call('GET', `/rest/v1/operations?id=eq.${op.id}&select=id`, { token: owner.token });
  checks['a resent operation is stored once'] = rows.body.length === 1;

  // 30 operations at once on one page: numbered 1..N on that page with no gaps (catch-up relies on it).
  const burst = await Promise.all(Array.from({ length: 30 }, () => call('POST', '/rest/v1/operations', {
    token: owner.token,
    body: { id: randomUUID(), board_id: board, page_id: live, kind: 'stroke', payload: { points: [[0.5, 0.5, 0]] } },
  })));
  checks['30 inserts at once: all stored'] = burst.every((r) => r.status === 201);
  const numbered = await call('GET', `/rest/v1/operations?page_id=eq.${live}&select=page_seq&order=page_seq`, { token: owner.token });
  const seqs = numbered.body.map((r) => r.page_seq);
  checks['page_seq is 1..N with no gaps'] = seqs.length === 31 && seqs.every((n, i) => n === i + 1);

  // 20 inserts racing one clear: each insert is either stored on the page before it closed, or refused.
  const race = await Promise.all([
    ...Array.from({ length: 20 }, () => call('POST', '/rest/v1/operations', {
      token: owner.token,
      body: { id: randomUUID(), board_id: board, page_id: live, kind: 'stroke', payload: { points: [[0.6, 0.6, 0]] } },
    })),
    rpc('clear_page', owner.token, { p_board_id: board, p_page_id: live }),
  ]);
  checks.race_clear_status = race[20].status;
  checks['the clear racing 20 inserts succeeds (no deadlock)'] = race[20].status === 200 && race[20].body !== live;
  const inserts = race.slice(0, 20);
  const stored = inserts.filter((r) => r.status === 201).length;
  const refused = inserts.filter((r) => r.status >= 400 && r.body?.message === 'page_closed').length;
  checks.race_stored_refused = [stored, refused];
  checks['inserts racing a clear: each stored or refused as page_closed'] = stored + refused === 20;
  const oldPage = await call('GET', `/rest/v1/pages?id=eq.${live}&select=op_count,cleared_at`, { token: owner.token });
  const onOld = await call('GET', `/rest/v1/operations?page_id=eq.${live}&select=page_seq&order=page_seq`, { token: owner.token });
  checks['the cleared page holds exactly the stored ones, numbered without gaps'] =
    oldPage.body[0].cleared_at !== null && onOld.body.length === 31 + stored &&
    onOld.body.every((r, i) => r.page_seq === i + 1) && oldPage.body[0].op_count === 31 + stored;
  return checks;
}

const checks = await run();
const failed = Object.entries(checks).filter(([, v]) => v === false).map(([k]) => k);
const file = writeEvidence('board1', { eval: 'BOARD-1', pass: failed.length === 0, failed, checks }, 'phase-4');
console.log(JSON.stringify(checks, null, 1));
console.log(`BOARD1 ${failed.length === 0 ? 'PASS' : 'FAIL'} (${failed.length} failed) -> ${file}`);
process.exit(failed.length === 0 ? 0 : 1);
