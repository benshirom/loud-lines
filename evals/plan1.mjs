// Eval PLAN-1: direct API calls cannot pass a plan or member limit, also with many requests at once.
// Fires parallel create_board calls (plan 1 and plan 3) and parallel member inserts on a full board.
// Usage: node evals/plan1.mjs   (needs: supabase start --workdir .)

import { call, rpc, expect, makeAccount, writeEvidence } from './lib/local_stack.mjs';

/** Fires count create_board calls at once and returns how many succeeded and the error codes. */
async function createAtOnce(token, kind, count) {
  const results = await Promise.all(
    Array.from({ length: count }, (_, i) => rpc('create_board', token, { p_name: `Board ${i}`, p_kind: kind })),
  );
  const ok = results.filter((r) => r.status === 200).length;
  const errors = [...new Set(results.filter((r) => r.status !== 200).map((r) => r.body?.message))];
  return { ok, errors };
}

/** Runs the PLAN-1 checks and returns them. */
async function run() {
  const checks = {};

  // Plan 1: 10 requests at once, exactly 1 couple board.
  const plan1 = await makeAccount('plan1', 'One');
  const burst1 = await createAtOnce(plan1.token, 'couple', 10);
  checks.plan1_parallel_creates_ok = burst1.ok;
  checks.plan1_errors = burst1.errors;
  checks['plan 1: 10 at once make exactly 1 board'] = burst1.ok === 1;
  const group = await rpc('create_board', plan1.token, { p_name: 'G', p_kind: 'group' });
  checks['plan 1: no group board'] = group.status >= 400;

  // A user cannot raise their own plan.
  const selfGrant = await call('POST', '/rest/v1/plan_assignments', { token: plan1.token, body: { user_id: plan1.id, plan_id: 3 } });
  checks['a user cannot give themself plan 3'] = selfGrant.status >= 400;
  const selfLimit = await call('PATCH', `/rest/v1/boards?owner_id=eq.${plan1.id}`, { token: plan1.token, body: { member_limit: 50 } });
  checks['a user cannot raise a board member limit'] = selfLimit.status >= 400;

  // Plan 3 (granted by the server, like the admin site will): 30 at once, exactly 20 (hidden cap).
  const plan3 = await makeAccount('plan3', 'Three');
  const grant = await call('POST', '/rest/v1/plan_assignments', { asServer: true, body: { user_id: plan3.id, plan_id: 3 } });
  expect(grant.status === 201, `granting plan 3 failed: ${grant.status} ${JSON.stringify(grant.body)}`);
  const burst3 = await createAtOnce(plan3.token, 'open', 30);
  checks.plan3_parallel_creates_ok = burst3.ok;
  checks['plan 3: 30 at once make exactly 20 boards'] = burst3.ok === 20;

  // Member limit: a couple board (2) and 6 people trying to join at the same moment.
  const boards = await call('GET', `/rest/v1/boards?owner_id=eq.${plan1.id}&select=id`, { token: plan1.token });
  const board = boards.body[0].id;
  const joiners = await Promise.all(Array.from({ length: 6 }, (_, i) => makeAccount(`joiner${i}`, `J${i}`)));
  const joins = await Promise.all(
    joiners.map((j) => call('POST', '/rest/v1/board_members', { asServer: true, body: { board_id: board, user_id: j.id } })),
  );
  checks.parallel_joins_ok = joins.filter((r) => r.status === 201).length;
  const members = await call('GET', `/rest/v1/board_members?board_id=eq.${board}&select=user_id`, { asServer: true });
  checks['couple board: 6 joins at once leave exactly 2 members'] = members.body.length === 2;
  return checks;
}

const checks = await run();
const failed = Object.entries(checks).filter(([, v]) => v === false).map(([k]) => k);
const file = writeEvidence('plan1', { eval: 'PLAN-1', pass: failed.length === 0, failed, checks });
console.log(JSON.stringify(checks, null, 1));
console.log(`PLAN1 ${failed.length === 0 ? 'PASS' : 'FAIL'} (${failed.length} failed) -> ${file}`);
process.exit(failed.length === 0 ? 0 : 1);
