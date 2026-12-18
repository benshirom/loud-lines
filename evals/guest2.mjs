// Eval GUEST-2: a guest whose email already has an account gets a clear answer and a path with no loss.
// The guest asks for a transfer code, signs in to the account with the email code, then claims it:
// the guest's boards, memberships and lines move to the account in one server transaction.
// Usage: node evals/guest2.mjs [--runs 3]   (needs: supabase start --workdir .)

import { call, rpc, expect, signInAsGuest, makeAccount, signInWithEmailCode, writeEvidence } from './lib/local_stack.mjs';

const RUNS = Number(process.argv[process.argv.indexOf('--runs') + 1] || 3);

/** One full GUEST-2 run. */
async function runOnce(run) {
  const checks = {};
  const account = await makeAccount(`guest2-account-${run}`, 'Account');
  // The account already has its own board, which must stay too.
  const accountBoard = (await rpc('create_board', account.token, { p_name: 'Account board', p_kind: 'couple' })).body;

  // A friend's board the guest joined, to check that memberships move as well.
  const friend = await makeAccount(`guest2-friend-${run}`, 'Friend');
  const friendBoard = (await rpc('create_board', friend.token, { p_name: 'Friend board', p_kind: 'couple' })).body;

  const guest = await signInAsGuest('Guest');
  const guestBoard = (await rpc('create_board', guest.access_token, { p_name: 'Guest board', p_kind: 'couple' })).body;
  expect(typeof guestBoard === 'string', `guest create_board failed: ${JSON.stringify(guestBoard)}`);
  await call('POST', '/rest/v1/board_members', { asServer: true, body: { board_id: friendBoard, user_id: guest.user.id } });
  for (const board of [guestBoard, friendBoard]) {
    const page = (await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id`, { token: guest.access_token })).body[0].id;
    const drawn = await call('POST', '/rest/v1/operations', {
      token: guest.access_token, body: { id: crypto.randomUUID(), board_id: board, page_id: page, kind: 'stroke' },
    });
    expect(drawn.status === 201, `guest could not draw: ${drawn.status}`);
  }

  // 1. The clash is refused clearly, and the account is untouched.
  const clash = await call('PUT', '/auth/v1/user', { token: guest.access_token, body: { email: account.email } });
  checks.clashRefused = clash.status >= 400;
  checks.clashCode = clash.body?.error_code ?? String(clash.status);
  checks.clashIsClear = clash.body?.error_code === 'email_exists';

  // 2. The path: transfer code as the guest, then sign in to the account and claim it.
  const started = await rpc('start_guest_transfer', guest.access_token);
  expect(started.status === 200, `start_guest_transfer failed: ${started.status} ${JSON.stringify(started.body)}`);
  const session = await signInWithEmailCode(account.email);
  const claimed = await rpc('claim_guest_transfer', session.access_token, { p_token: started.body });
  checks.claimOk = claimed.status === 200 && claimed.body === 2;

  // 3. Nothing is lost: the account sees its own board, the guest's board and the friend's board,
  //    with every line, and is owner of the guest's board.
  const boards = await call('GET', '/rest/v1/boards?select=id,owner_id', { token: session.access_token });
  const ids = boards.body.map((b) => b.id);
  checks.accountBoardKept = ids.includes(accountBoard);
  checks.guestBoardMoved = boards.body.some((b) => b.id === guestBoard && b.owner_id === account.id);
  checks.friendBoardMembershipMoved = ids.includes(friendBoard);
  const ops = await call('GET', `/rest/v1/operations?author_id=eq.${account.id}&select=board_id`, { token: session.access_token });
  checks.linesMoved = ops.body.length === 2;
  // The friend still sees the guest's line on their board, now under the account's name.
  const friendView = await call('GET', `/rest/v1/operations?board_id=eq.${friendBoard}&select=author_id`, { token: friend.token });
  checks.friendStillSeesLine = friendView.body.length === 1 && friendView.body[0].author_id === account.id;

  // 4. The code is single-use and the old guest session is gone.
  const replay = await rpc('claim_guest_transfer', session.access_token, { p_token: started.body });
  checks.codeSingleUse = replay.status >= 400;
  const oldGuest = await call('GET', '/rest/v1/boards?select=id', { token: guest.access_token });
  checks.oldGuestSeesNothing = oldGuest.status >= 400 || oldGuest.body.length === 0;

  const { clashCode, ...booleans } = checks;
  return { run, pass: Object.values(booleans).every(Boolean), ...checks };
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
const file = writeEvidence('guest2', { eval: 'GUEST-2', runs: RUNS, passed, pass: passed === RUNS, results });
console.log(`GUEST2 ${passed}/${RUNS} passed -> ${file}`);
process.exit(passed === RUNS ? 0 : 1);
