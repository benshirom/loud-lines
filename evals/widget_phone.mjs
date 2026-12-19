// Evals WIDGET-1 and WIDGET-2 on Ben's phone (Phase 5 step 6, decision 0015), against the LOCAL stack with real FCM.
// A script "friend" joins the phone user's two widget boards, draws one line, and sends that board's image through
// the real board-image function (red image for board A, blue for board B). The phone app is closed before each run.
// WIDGET-1: the widget of that board shows the new image within 60 s, in 19 of 20 runs (push to shown).
// WIDGET-2: each image is shown only by the widgets of its own board, never by the other board's widget.
// Needs: evals/phone_local.ps1 (app on the phone, adb reverse), evals/serve_functions_fcm.ps1 running, and on the
// phone: a guest signed in, two boards, two widgets (one per board), and the app opened once after adding them.
// Usage: node evals/widget_phone.mjs [--runs 20]

import { execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { deflateSync } from 'node:zlib';
import { execFileSync as run } from 'node:child_process';
import { createHmac } from 'node:crypto';
import { REPO, call, expect, signInAsGuest, sleep, writeEvidence } from './lib/local_stack.mjs';

const ADB = 'C:\\dev\\android-sdk\\platform-tools\\adb.exe';
const PACKAGE = 'com.benshirom.loudlines';
const LIMIT_MS = 60_000;
const RUNS = Number(process.argv[process.argv.indexOf('--runs') + 1]) || 20;
const SERIAL = execFileSync(ADB, ['devices'], { encoding: 'utf8' })
  .split(/\r?\n/).map((l) => l.trim().match(/^(\S+)\s+device$/)?.[1]).find((s) => s && !s.startsWith('emulator-'));
expect(!!SERIAL, 'no phone connected');

/** Runs adb on the phone and returns its output. */
function adb(...command) {
  return execFileSync(ADB, ['-s', SERIAL, ...command], { encoding: 'utf8' });
}

/** Phone clock minus PC clock in ms (error: half the adb round trip). */
function clockOffsetMs() {
  const before = Date.now();
  const phone = Number(adb('shell', 'date +%s%3N').trim());
  return phone - (before + Date.now()) / 2;
}

/** Goes Home and lets Android kill the app process, like a person leaving the app (not force-stop). */
async function closeApp() {
  adb('shell', 'input', 'keyevent', 'KEYCODE_HOME');
  await sleep(800);
  adb('shell', 'am', 'kill', PACKAGE);
  await sleep(800);
  try {
    adb('shell', 'pidof', PACKAGE);
    return false;
  } catch {
    return true;
  }
}

/** CRC-32 for PNG chunks. */
function crc32(bytes) {
  let c = ~0;
  for (const b of bytes) {
    c ^= b;
    for (let k = 0; k < 8; k++) c = (c >>> 1) ^ (0xedb88320 & -(c & 1));
  }
  return ~c >>> 0;
}

/** A solid-color PNG of the board's shape (200 x 320) with a darker band at a height that changes per run. */
function png([r, g, b], band) {
  const w = 200;
  const h = 320;
  const raw = Buffer.alloc((w * 3 + 1) * h);
  for (let y = 0; y < h; y++) {
    const dark = Math.abs(y - band) < 12;
    for (let x = 0; x < w; x++) {
      const o = y * (w * 3 + 1) + 1 + x * 3;
      raw[o] = dark ? r >> 1 : r;
      raw[o + 1] = dark ? g >> 1 : g;
      raw[o + 2] = dark ? b >> 1 : b;
    }
  }
  const chunk = (type, data) => {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(td));
    return Buffer.concat([len, td, crc]);
  };
  const ihdr = Buffer.alloc(13);
  ihdr.writeUInt32BE(w, 0);
  ihdr.writeUInt32BE(h, 4);
  ihdr[8] = 8;
  ihdr[9] = 2; // RGB
  return Buffer.concat([
    Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
    chunk('IHDR', ihdr),
    chunk('IDAT', deflateSync(raw)),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/** The phone: its newest Android device row, its user and its two widget boards. */
async function findPhone() {
  const devices = await call('GET', '/rest/v1/devices?platform=eq.android&select=id,user_id,updated_at&order=updated_at.desc&limit=1', { asServer: true });
  expect(devices.status === 200 && devices.body.length === 1, 'no Android device registered: open the app on the phone');
  const device = devices.body[0];
  const boards = await call('GET', `/rest/v1/widget_boards?device_id=eq.${device.id}&select=board_id`, { asServer: true });
  const ids = boards.body.map((b) => b.board_id);
  expect(ids.length === 2, `the phone has widgets for ${ids.length} boards, needs 2 (open the app after adding the widgets)`);
  return { device, boards: ids };
}

/** The friend joins a board (local stack only: added directly as a member, like a joined invite). */
async function addFriend(friendId, board) {
  const r = await call('POST', '/rest/v1/board_members', {
    asServer: true, body: { board_id: board, user_id: friendId, role: 'member' }, prefer: 'resolution=ignore-duplicates',
  });
  expect(r.status === 201 || r.status === 200 || r.status === 409, `adding the friend failed: ${r.status} ${JSON.stringify(r.body)}`);
}

/** The friend draws one line and sends the board's widget image; returns what was sent. */
async function drawAndSend(friend, board, color, run) {
  const pages = await call('GET', `/rest/v1/pages?board_id=eq.${board}&cleared_at=is.null&select=id,number`, { token: friend.token });
  const page = pages.body[0];
  const op = await call('POST', '/rest/v1/operations', {
    token: friend.token, prefer: 'return=representation',
    body: { id: randomUUID(), board_id: board, page_id: page.id, kind: 'stroke', payload: {} },
  });
  expect(op.status === 201, `draw failed: ${op.status} ${JSON.stringify(op.body)}`);
  const seq = op.body[0].page_seq;
  const path = `${board}/widget/${page.number}-${seq}.png`;
  const sentAt = Date.now();
  const up = await call('POST', `/storage/v1/object/board-files/${path}`, {
    token: friend.token, raw: png(color, 40 + (run * 37) % 240), contentType: 'image/png',
  });
  expect(up.status === 200, `upload failed: ${up.status} ${JSON.stringify(up.body)}`);
  const report = await fetch(`${process.env.LL_API ?? 'http://127.0.0.1:54321'}/functions/v1/board-image`, {
    method: 'POST',
    headers: { authorization: `Bearer ${friend.token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ board_id: board, page_id: page.id, page_seq: seq, path }),
  });
  const answer = await report.json();
  return { number: page.number, seq, sentAt, answer };
}

/** Waits for "LLWIDGET SHOWN board=<board> ... seq=<seq>"; returns { shownAt, widgets } or null. */
async function waitShown(board, seq, timeoutMs) {
  const end = Date.now() + timeoutMs;
  const pattern = new RegExp(`LLWIDGET SHOWN board=${board} number=\\d+ seq=${seq} widgets=(\\d+) .*shownAt=(\\d+)`);
  while (Date.now() < end) {
    await sleep(500);
    const log = adb('logcat', '-d', '-s', 'LLWIDGET');
    const m = log.match(pattern);
    if (m) return { widgets: Number(m[1]), shownAt: Number(m[2]), log };
  }
  return null;
}

const COLORS = [[230, 59, 46], [31, 79, 216]]; // red for board A, blue for board B

const { device, boards } = await findPhone();
console.log(`phone device ${device.id.slice(0, 8)}…, boards A=${boards[0].slice(0, 8)}… (red) B=${boards[1].slice(0, 8)}… (blue)`);
/** A user token signed with the LOCAL stack's demo JWT secret (never for the hosted project). */
function localToken(userId) {
  const status = JSON.parse(run('C:\\dev\\tools\\supabase\\supabase.exe', ['status', '-o', 'json', '--workdir', REPO], { encoding: 'utf8' }));
  expect(/^http:\/\/127\.0\.0\.1:/.test(status.API_URL), 'local stack only');
  const b64 = (o) => Buffer.from(JSON.stringify(o)).toString('base64url');
  const now = Math.floor(Date.now() / 1000);
  const body = `${b64({ alg: 'HS256', typ: 'JWT' })}.${b64({ sub: userId, role: 'authenticated', aud: 'authenticated', iat: now, exp: now + 3600 })}`;
  return `${body}.${createHmac('sha256', status.JWT_SECRET).update(body).digest('base64url')}`;
}

/** The friend who draws on [board]: a member already there besides the phone user, else a new guest who joins. */
async function friendFor(board) {
  const members = await call('GET', `/rest/v1/board_members?board_id=eq.${board}&select=user_id`, { asServer: true });
  const other = members.body.map((m) => m.user_id).find((u) => u !== device.user_id);
  if (other) return { id: other, token: localToken(other) };
  const guest = await signInAsGuest('Widget friend');
  await addFriend(guest.user.id, board);
  return { id: guest.user.id, token: guest.access_token };
}

const friends = [await friendFor(boards[0]), await friendFor(boards[1])];

const results = [];
for (let run = 1; run <= RUNS; run++) {
  const started = Date.now();
  const which = (run - 1) % 2;
  const board = boards[which];
  const closed = await closeApp();
  const offset = clockOffsetMs();
  adb('logcat', '-c');
  const sent = await drawAndSend(friends[which], board, COLORS[which], run);
  const shown = sent.answer.push ? await waitShown(board, sent.seq, LIMIT_MS + 15_000) : null;
  const latencyMs = shown ? Math.round(shown.shownAt - offset - sent.sentAt) : null;
  // WIDGET-2: in this run nothing was shown for the other board.
  const other = boards[1 - which];
  const mixed = shown ? new RegExp(`LLWIDGET SHOWN board=${other}`).test(shown.log) : false;
  const pass = closed && latencyMs !== null && latencyMs <= LIMIT_MS && shown.widgets >= 1 && !mixed;
  results.push({ run, board: which === 0 ? 'A' : 'B', seq: sent.seq, appWasClosed: closed, pushed: sent.answer.push,
    retryAfter: sent.answer.retry_after, latencyMs, widgets: shown?.widgets ?? 0, otherBoardShown: mixed, pass });
  console.log(`run ${run} board ${which === 0 ? 'A' : 'B'}: closed=${closed} pushed=${sent.answer.push} latency=${latencyMs ?? 'none'} ms widgets=${shown?.widgets ?? 0} ${pass ? 'PASS' : 'FAIL'}`);
  // Each board gets at most one push per 15 s (decision 0015): two boards alternate, ~8.5 s apart.
  await sleep(Math.max(0, 8500 - (Date.now() - started)));
}

const latencies = results.map((r) => r.latencyMs).filter((v) => v !== null).sort((a, b) => a - b);
const passed = results.filter((r) => r.pass).length;
const summary = {
  eval: 'WIDGET-1 and WIDGET-2 (phone, local stack, real FCM)',
  runs: RUNS,
  passed,
  widget1: passed >= Math.ceil(RUNS * 0.95),
  widget2: results.every((r) => !r.otherBoardShown),
  p50: latencies[Math.floor(latencies.length / 2)] ?? null,
  max: latencies.at(-1) ?? null,
  results,
  note: 'Push to shown only. The app side (20 s pause, paint, upload) is measured apart; the phone was awake on USB.',
};
const file = writeEvidence('widget-phone', summary, 'phase-5');
console.log(`WIDGET-1 ${summary.widget1 ? 'PASS' : 'FAIL'} (${passed}/${RUNS}, p50 ${summary.p50} ms, max ${summary.max} ms); WIDGET-2 ${summary.widget2 ? 'PASS' : 'FAIL'} -> ${file}`);
process.exit(summary.widget1 && summary.widget2 ? 0 : 1);
