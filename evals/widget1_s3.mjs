// Eval WIDGET-1 (spike S3): sends silent pushes to the phone while the app is closed and
// measures how long until the home screen widget shows the new image. Pass: within 60 s in 19 of 20.
// Usage: node evals/widget1_s3.mjs [--runs 20] [--serial R5CY52PQS0A] [--priority NORMAL|HIGH]
// Needs C:\dev\secrets\firebase-admin.json (service account key, outside the repo). Prints no secrets.

import { execFileSync } from 'node:child_process';
import { createSign } from 'node:crypto';
import { readFileSync, writeFileSync, mkdirSync } from 'node:fs';
import { deflateSync } from 'node:zlib';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const args = Object.fromEntries(
  process.argv.slice(2).map((a, i, all) => (a.startsWith('--') ? [a.slice(2), all[i + 1]] : null)).filter(Boolean),
);
const RUNS = Number(args.runs ?? 20);
const SERIAL = args.serial ?? 'R5CY52PQS0A';
const PRIORITY = args.priority ?? 'NORMAL'; // plan section 4: normal priority for silent widget updates
const KEY_FILE = 'C:\\dev\\secrets\\firebase-admin.json';
const ADB = 'C:\\dev\\android-sdk\\platform-tools\\adb.exe';
const PACKAGE = 'com.benshirom.loudlines';
const LIMIT_MS = 60_000;
const REPO = join(dirname(fileURLToPath(import.meta.url)), '..');

/** Runs adb on the phone and returns its output as text. */
function adb(...command) {
  return execFileSync(ADB, ['-s', SERIAL, ...command], { encoding: 'utf8' });
}

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Phone clock minus PC clock in ms, measured over adb (error is half the adb round trip). */
function clockOffsetMs() {
  const before = Date.now();
  const phone = Number(adb('shell', 'date +%s%3N').trim());
  const after = Date.now();
  return phone - (before + after) / 2;
}

/** Gets an OAuth access token for FCM from the service account key (signed JWT, RS256). */
async function accessToken(key) {
  const now = Math.floor(Date.now() / 1000);
  const encode = (obj) => Buffer.from(JSON.stringify(obj)).toString('base64url');
  const unsigned = `${encode({ alg: 'RS256', typ: 'JWT' })}.${encode({
    iss: key.client_email,
    scope: 'https://www.googleapis.com/auth/firebase.messaging',
    aud: 'https://oauth2.googleapis.com/token',
    iat: now,
    exp: now + 3600,
  })}`;
  const signature = createSign('RSA-SHA256').update(unsigned).sign(key.private_key, 'base64url');
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'content-type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: `${unsigned}.${signature}`,
    }),
  });
  if (!response.ok) throw new Error(`token request failed: ${response.status}`);
  return (await response.json()).access_token;
}

/** Makes a tiny PNG (96x96): white with a colored bar whose place depends on [seq]. */
function boardPng(seq) {
  const size = 96;
  const colors = [[230, 59, 46], [31, 79, 216], [17, 17, 17], [11, 143, 90]];
  const [r, g, b] = colors[seq % colors.length];
  const barTop = (seq * 17) % (size - 20);
  const rows = [];
  for (let y = 0; y < size; y++) {
    const row = [0]; // PNG filter byte: none
    for (let x = 0; x < size; x++) {
      const inBar = y >= barTop && y < barTop + 20;
      row.push(...(inBar ? [r, g, b] : [255, 255, 255]));
    }
    rows.push(...row);
  }
  const chunk = (type, data) => {
    const length = Buffer.alloc(4);
    length.writeUInt32BE(data.length);
    const body = Buffer.concat([Buffer.from(type), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(body));
    return Buffer.concat([length, body, crc]);
  };
  const header = Buffer.alloc(13);
  header.writeUInt32BE(size, 0);
  header.writeUInt32BE(size, 4);
  header[8] = 8; // bit depth
  header[9] = 2; // color type: RGB
  return Buffer.concat([
    Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
    chunk('IHDR', header),
    chunk('IDAT', deflateSync(Buffer.from(rows))),
    chunk('IEND', Buffer.alloc(0)),
  ]);
}

/** CRC-32 as PNG needs it. */
function crc32(buffer) {
  let crc = 0xffffffff;
  for (const byte of buffer) {
    crc ^= byte;
    for (let k = 0; k < 8; k++) crc = crc & 1 ? (crc >>> 1) ^ 0xedb88320 : crc >>> 1;
  }
  return (crc ^ 0xffffffff) >>> 0;
}

/** Sends one data-only push with the image inside it. */
async function sendPush(token, deviceToken, seq) {
  const sentAt = Date.now();
  const url = `data:image/png;base64,${boardPng(seq).toString('base64')}`;
  const response = await fetch('https://fcm.googleapis.com/v1/projects/loud-lines-app/messages:send', {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      message: {
        token: deviceToken,
        data: { url, seq: String(seq), sentAt: String(sentAt) },
        android: { priority: PRIORITY },
      },
    }),
  });
  if (!response.ok) throw new Error(`push failed: ${response.status} ${await response.text()}`);
  return { sentAt, bytes: url.length };
}

/** Starts the app once to log its push token, then reads it from logcat. */
async function deviceToken() {
  adb('logcat', '-c');
  adb('shell', 'am', 'start', '-n', `${PACKAGE}/.MainActivity`);
  for (let i = 0; i < 20; i++) {
    await sleep(1000);
    const match = adb('logcat', '-d', '-s', 'S3').match(/S3TOKEN (\S+)/);
    if (match) return match[1];
  }
  throw new Error('No push token in logcat. Is google-services.json in the build?');
}

/** Closes the app the way a user does (home, then the system kills it), not force-stop,
 * because a force-stopped app gets no pushes at all on Android. */
async function closeApp() {
  adb('shell', 'input', 'keyevent', 'KEYCODE_HOME');
  await sleep(1500);
  adb('shell', 'am', 'kill', PACKAGE);
  await sleep(1500);
  try {
    return adb('shell', 'pidof', PACKAGE).trim() === '';
  } catch {
    return true; // pidof exits with an error when no such process runs: the app is closed.
  }
}

/** Waits for the phone to log that the widget shows [seq]; returns the phone's shownAt or null. */
async function waitForWidget(seq, timeoutMs) {
  const end = Date.now() + timeoutMs;
  while (Date.now() < end) {
    await sleep(500);
    let log = '';
    try {
      log = execFileSync(ADB, ['-s', SERIAL, 'logcat', '-d', '-s', 'S3'], { encoding: 'utf8' });
    } catch {
      continue;
    }
    const match = log.match(new RegExp(`S3WIDGET seq=${seq} .*shownAt=(\\d+)`));
    if (match) return Number(match[1]);
  }
  return null;
}

/** Reads the push token, then runs every closed-app push and writes the summary. */
async function main() {
  const key = JSON.parse(readFileSync(KEY_FILE, 'utf8'));
  const token = await accessToken(key);
  const device = await deviceToken();
  console.log(`push token found (${device.length} chars); priority ${PRIORITY}; ${RUNS} runs`);
  const results = [];
  for (let run = 1; run <= RUNS; run++) {
    const closed = await closeApp();
    const offset = clockOffsetMs();
    adb('logcat', '-c');
    // Always larger than any earlier run, so the phone never skips it as "older".
    const seq = Math.floor(Date.now() / 1000) * 100 + run;
    const { sentAt, bytes } = await sendPush(token, device, seq);
    const shownAt = await waitForWidget(seq, LIMIT_MS + 30_000);
    const latencyMs = shownAt === null ? null : Math.round(shownAt - offset - sentAt);
    const pass = latencyMs !== null && latencyMs <= LIMIT_MS && closed;
    results.push({ run, seq, appWasClosed: closed, latencyMs, pass, pushChars: bytes });
    console.log(`run ${run}: closed=${closed} latency=${latencyMs ?? 'none'} ms ${pass ? 'PASS' : 'FAIL'}`);
    await sleep(3000);
  }
  const latencies = results.map((r) => r.latencyMs).filter((v) => v !== null).sort((a, b) => a - b);
  const passed = results.filter((r) => r.pass).length;
  const summary = {
    eval: 'WIDGET-1',
    priority: PRIORITY,
    runs: RUNS,
    passed,
    passesWidget1: passed >= Math.ceil(RUNS * 0.95),
    latencyP50Ms: latencies[Math.floor(latencies.length / 2)] ?? null,
    latencyMaxMs: latencies.at(-1) ?? null,
    results,
  };
  const out = join(REPO, 'docs', 'evidence', 'phase-1');
  mkdirSync(out, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
  writeFileSync(join(out, `s3-widget1-${PRIORITY.toLowerCase()}-${stamp}.json`), JSON.stringify(summary, null, 2));
  console.log(`WIDGET1 ${passed}/${RUNS} passed, p50 ${summary.latencyP50Ms} ms, max ${summary.latencyMaxMs} ms`);
}

main().catch((error) => {
  console.error(`WIDGET1 ERROR ${error.message}`);
  process.exit(1);
});
