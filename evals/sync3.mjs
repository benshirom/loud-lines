// Eval SYNC-3: draw offline, kill the app, reopen, reconnect: nothing lost, nothing doubled.
// Runs the app's own sync code as a separate process (apps/client/tool/sync3_device.dart), kills it
// hard after it drew, starts it again online, and checks the server and the reopened device.
// Usage: node evals/sync3.mjs [--runs N]   (needs: supabase start --workdir .; flutter pub get in apps/client)

import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomUUID } from 'node:crypto';
import { API, PUBLISHABLE_KEY, REPO, call, rpc, expect, signInAsGuest, sleep, writeEvidence } from './lib/local_stack.mjs';

const CLIENT = join(REPO, 'apps', 'client');
const DART = process.env.DART_EXE ?? 'C:\\dev\\flutter\\bin\\cache\\dart-sdk\\bin\\dart.exe';

/** Starts the device script; resolves with { child, ready } once it printed its ready line (or exited). */
function startDevice(args, refreshToken) {
  const child = spawn(DART, ['tool/sync3_device.dart', ...args], {
    cwd: CLIENT,
    env: { ...process.env, LL_SUPABASE_URL: API, LL_SUPABASE_KEY: PUBLISHABLE_KEY, LL_REFRESH_TOKEN: refreshToken ?? '' },
  });
  let out = '';
  let err = '';
  child.stderr.on('data', (d) => (err += d));
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error(`device timed out: ${err.slice(0, 400)}`)), 120000);
    child.stdout.on('data', (d) => {
      out += d;
      const line = out.split('\n').find((l) => l.startsWith('{'));
      if (line && out.includes('\n')) {
        clearTimeout(timer);
        resolve({ child, result: JSON.parse(line) });
      }
    });
    child.on('exit', (code) => {
      clearTimeout(timer);
      if (!out.includes('{')) reject(new Error(`device exited ${code}: ${err.slice(0, 600)}`));
    });
  });
}

/** Kills the device hard (TerminateProcess on Windows, SIGKILL elsewhere) and waits for it to be gone. */
async function kill(child) {
  const gone = new Promise((resolve) => child.on('exit', resolve));
  child.kill('SIGKILL');
  await gone;
}

/** A new guest with a board and two online lines. */
async function newBoard(label) {
  const guest = await signInAsGuest(label);
  const token = guest.access_token;
  const board = (await rpc('create_board', token, { p_name: label, p_kind: 'couple' })).body;
  const page = (await call('GET', `/rest/v1/pages?board_id=eq.${board}&cleared_at=is.null&select=id`, { token })).body[0].id;
  for (let i = 0; i < 2; i++) {
    const r = await call('POST', '/rest/v1/operations', {
      token,
      body: { id: randomUUID(), board_id: board, page_id: page, kind: 'stroke', payload: { style: 'brush', color: 1, points: [[0.1 * i, 0.1, 0]] } },
    });
    expect(r.status === 201, `online line failed: ${r.status}`);
  }
  return { token, refresh: guest.refresh_token, board, page };
}

/** All operations of a board, as the owner sees them. */
const opsOf = async (b) => (await call('GET', `/rest/v1/operations?board_id=eq.${b.board}&select=id,page_id,kind,payload,page_seq`, { token: b.token })).body;

/** How many stored strokes have exactly these points. */
const copies = (ops, points) => ops.filter((o) => o.kind === 'stroke' && JSON.stringify(o.payload.points) === JSON.stringify(points)).length;

/** Case A: offline lines, an erase and an undo, then a hard kill and a reopen. */
async function caseOffline(run, dir) {
  const b = await newBoard(`S3A${run}`);
  const { child, result } = await startDevice(['--mode', 'draw-offline', '--dir', dir, '--board', b.board, '--lines', '3', '--erase', '--undo', '--seed', `${run}`], b.refresh);
  await kill(child);
  const before = await opsOf(b);
  const { result: reopened } = await startDevice(['--mode', 'reopen', '--dir', dir, '--board', b.board]);
  const after = await opsOf(b);
  return {
    data: { result, before: before.length, reopened, after: after.map((o) => [o.kind, o.page_seq]) },
    'offline: nothing reached the server before the kill': before.length === 2 && result.pending === 5,
    'offline: every offline line stored exactly once': result.drawn.every((p) => copies(after, p) === 1),
    'offline: the erase and the undo arrived once each':
      after.filter((o) => o.kind === 'erase').length === 1 && after.filter((o) => o.kind === 'undo').length === 1,
    'offline: outbox empty after reopen': reopened.pending === 0,
    'offline: reopened device shows what the server holds': JSON.stringify(reopened.visible) === JSON.stringify(reopened.server_visible),
    'offline: 5 lines visible (undo brought the erased one back)': reopened.visible.length === 5,
  };
}

/** Case B: lines stored but their answers lost, then a kill and a reopen: resent, never doubled. */
async function caseLostAnswers(run, dir) {
  const b = await newBoard(`S3B${run}`);
  const { child, result } = await startDevice(['--mode', 'answers-lost', '--dir', dir, '--board', b.board, '--lines', '3', '--seed', `${100 + run}`], b.refresh);
  await kill(child);
  const before = await opsOf(b);
  const { result: reopened } = await startDevice(['--mode', 'reopen', '--dir', dir, '--board', b.board]);
  const after = await opsOf(b);
  return {
    data: { result, before: before.length, reopened, after: after.length },
    // The engine sends in order and stops at a lost answer, so only the first line reached the server
    // (unknown to the device); all 3 are still in the outbox. The reopen must resend without doubling it.
    'lost answers: the first line was stored, all 3 still in the outbox at the kill': before.length === 3 && result.pending === 3,
    'lost answers: every line stored exactly once after reopen': result.drawn.every((p) => copies(after, p) === 1),
    'lost answers: outbox empty after reopen': reopened.pending === 0,
    'lost answers: reopened device shows what the server holds': JSON.stringify(reopened.visible) === JSON.stringify(reopened.server_visible),
  };
}

/** Case C: offline lines, kill, someone clears the board, reopen: the lines land once on the new page. */
async function caseClearedMeanwhile(run, dir) {
  const b = await newBoard(`S3C${run}`);
  const { child, result } = await startDevice(['--mode', 'draw-offline', '--dir', dir, '--board', b.board, '--lines', '2', '--seed', `${200 + run}`], b.refresh);
  await kill(child);
  const cleared = await rpc('clear_page', b.token, { p_board_id: b.board, p_page_id: b.page });
  expect(cleared.status === 200, `clear failed: ${cleared.status}`);
  const newPage = cleared.body;
  const { result: reopened } = await startDevice(['--mode', 'reopen', '--dir', dir, '--board', b.board]);
  const after = await opsOf(b);
  const onNew = after.filter((o) => o.page_id === newPage);
  const onOld = after.filter((o) => o.page_id === b.page);
  return {
    data: { result, reopened, onNew: onNew.length, onOld: onOld.length },
    'cleared meanwhile: each offline line is on the new page exactly once': result.drawn.every((p) => copies(onNew, p) === 1),
    'cleared meanwhile: the cleared page did not change': onOld.length === 2,
    'cleared meanwhile: device moved to the new page': reopened.page === newPage && reopened.pending === 0,
    'cleared meanwhile: reopened device shows what the server holds': JSON.stringify(reopened.visible) === JSON.stringify(reopened.server_visible),
  };
}

/** Case D: the app was opened online once, then starts with no network and draws; kill; reopen online. */
async function caseStartOffline(run, dir) {
  const b = await newBoard(`S3D${run}`);
  await startDevice(['--mode', 'reopen', '--dir', dir, '--board', b.board], b.refresh); // seen online once
  const { child, result } = await startDevice(['--mode', 'start-offline', '--dir', dir, '--board', b.board, '--lines', '2', '--seed', `${300 + run}`]);
  await kill(child);
  const before = await opsOf(b);
  const { result: reopened } = await startDevice(['--mode', 'reopen', '--dir', dir, '--board', b.board]);
  const after = await opsOf(b);
  return {
    data: { result, before: before.length, reopened, after: after.length },
    'start offline: drawing worked with no network': result.pending === 2 && before.length === 2,
    'start offline: every line stored exactly once after reopen': result.drawn.every((p) => copies(after, p) === 1),
    'start offline: reopened device shows what the server holds':
      reopened.pending === 0 && JSON.stringify(reopened.visible) === JSON.stringify(reopened.server_visible),
  };
}

const runsArg = process.argv.indexOf('--runs');
const runs = runsArg > 0 ? Number(process.argv[runsArg + 1]) : 1;
const all = [];
for (let run = 1; run <= runs; run++) {
  for (const testCase of [caseOffline, caseLostAnswers, caseClearedMeanwhile, caseStartOffline]) {
    const dir = mkdtempSync(join(tmpdir(), 'll-sync3-'));
    try {
      all.push({ run, case: testCase.name, checks: await testCase(run, dir) });
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
    await sleep(200);
  }
}
const failed = all.flatMap((r) => Object.entries(r.checks).filter(([, v]) => v === false).map(([k]) => `run ${r.run}: ${k}`));
const file = writeEvidence('sync3', { eval: 'SYNC-3', pass: failed.length === 0, runs, failed, results: all }, 'phase-4');
console.log(JSON.stringify(all, null, 1));
console.log(`SYNC3 ${failed.length === 0 ? 'PASS' : 'FAIL'} (${runs} runs x 4 cases, ${failed.length} failed checks) -> ${file}`);
process.exit(failed.length === 0 ? 0 : 1);
