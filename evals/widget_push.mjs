// Eval WIDGET-PUSH (Phase 5 step 3, decision 0015): the board-image Edge Function on the local stack with a fake FCM.
// Checks: caller check, signed OAuth to "Google", push only to other members' widget devices, a working image URL,
// gone tokens deleted, the 15 s throttle with retry, replaced files removed, and the app code end to end
// (apps/client/test_stack_widget). Backs WIDGET-1 and WIDGET-2 (server half).
// Usage: node evals/widget_push.mjs   (needs: supabase start --workdir .; it runs `supabase functions serve` itself)

import { spawn, spawnSync } from 'node:child_process';
import { createVerify, generateKeyPairSync, randomUUID } from 'node:crypto';
import { mkdtempSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import {
  API, PUBLISHABLE_KEY, REPO, call, expect, makeAccount, rpc, signInAsGuest, sleep, writeEvidence,
} from './lib/local_stack.mjs';

const SUPABASE = process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe';
const FLUTTER = process.env.FLUTTER_EXE ?? 'C:\\dev\\flutter\\bin\\flutter.bat';
const FAKE_PORT = 54399;
const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);

/** A fake Google: /token checks the JWT signature, /v1/projects/fake/messages:send records pushes. */
function startFakeFcm(publicKey) {
  // dropNext: the next send gets its connection cut, so the function's push throws (review M1 check).
  const state = { tokens: 0, badJwt: 0, pushes: [], dropNext: false };
  const server = createServer(async (req, res) => {
    let body = '';
    for await (const chunk of req) body += chunk;
    if (req.url === '/token') {
      const assertion = new URLSearchParams(body).get('assertion') ?? '';
      const [h, c, s] = assertion.split('.');
      const ok = createVerify('RSA-SHA256').update(`${h}.${c}`).verify(publicKey, Buffer.from(s ?? '', 'base64url'));
      const claims = JSON.parse(Buffer.from(c ?? '', 'base64url').toString() || '{}');
      if (!ok || claims.scope !== 'https://www.googleapis.com/auth/firebase.messaging') {
        state.badJwt++;
        res.writeHead(401).end();
        return;
      }
      state.tokens++;
      res.writeHead(200, { 'content-type': 'application/json' })
        .end(JSON.stringify({ access_token: 'fake-access', expires_in: 3600 }));
      return;
    }
    if (req.url === '/v1/projects/fake/messages:send' && req.headers.authorization === 'Bearer fake-access') {
      if (state.dropNext) {
        state.dropNext = false;
        req.socket.destroy();
        return;
      }
      const { message } = JSON.parse(body);
      state.pushes.push(message);
      if (message.token.startsWith('gone-')) {
        res.writeHead(404).end('{"error":{"status":"NOT_FOUND","message":"UNREGISTERED"}}');
        return;
      }
      res.writeHead(200).end('{"name":"projects/fake/messages/1"}');
      return;
    }
    res.writeHead(404).end();
  });
  server.listen(FAKE_PORT, '0.0.0.0');
  return { state, server };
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

/** Runs `supabase functions serve` with the fake FCM settings and waits until the function answers. */
async function serveFunctions(privateKey) {
  await stopEdgeRuntime();
  const dir = mkdtempSync(join(tmpdir(), 'widget-push-'));
  const envFile = join(dir, 'functions.env');
  const account = { client_email: 'fake@fake.iam', private_key: privateKey, project_id: 'fake' };
  const fake = `http://host.docker.internal:${FAKE_PORT}`;
  writeFileSync(envFile, [
    `FCM_SERVICE_ACCOUNT=${JSON.stringify(account)}`,
    `FCM_OAUTH_URL=${fake}/token`,
    `FCM_SEND_BASE=${fake}`,
    `PUBLIC_SUPABASE_URL=${API}`,
  ].join('\n'));
  const child = spawn(SUPABASE, ['functions', 'serve', '--workdir', REPO, '--env-file', envFile], { stdio: 'pipe' });
  let log = '';
  child.stdout.on('data', (d) => { log += d; });
  child.stderr.on('data', (d) => { log += d; });
  for (let i = 0; i < 90; i++) {
    const r = await fetch(`${API}/functions/v1/board-image`, { method: 'GET' }).catch(() => null);
    if (r && r.status !== 502 && r.status !== 503) return { child, log: () => log };
    await sleep(1000);
  }
  child.kill();
  throw new Error(`functions serve did not start:\n${log.slice(-2000)}`);
}

/** Runs a shell command without blocking this process; resolves with its exit status and output. */
function runAsync(command, { cwd, env }) {
  return new Promise((resolve) => {
    const child = spawn(command, { cwd, env, shell: true });
    let out = '';
    child.stdout.on('data', (d) => { out += d; });
    child.stderr.on('data', (d) => { out += d; });
    const timer = setTimeout(() => child.kill(), 300000);
    child.on('close', (status) => {
      clearTimeout(timer);
      resolve({ status, out });
    });
  });
}

/** Uploads a PNG to the board's widget folder as the user. */
async function upload(token, path) {
  const r = await call('POST', `/storage/v1/object/board-files/${path}`, { token, raw: PNG, contentType: 'image/png' });
  expect(r.status === 200, `upload ${path} failed: ${r.status} ${JSON.stringify(r.body)}`);
}

/** Calls the board-image function as the user. */
async function report(token, body) {
  const r = await fetch(`${API}/functions/v1/board-image`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify(body),
  });
  const text = await r.text();
  let parsed = text;
  try { parsed = JSON.parse(text); } catch { /* keep text */ }
  return { status: r.status, body: parsed };
}

/** Adds one stroke so the page has a newer page_seq. */
async function draw(token, board, page) {
  const r = await call('POST', '/rest/v1/operations', {
    token, body: { id: randomUUID(), board_id: board, page_id: page, kind: 'stroke', payload: {} },
  });
  expect(r.status === 201, `draw failed: ${r.status} ${JSON.stringify(r.body)}`);
}

/** Runs the checks and returns them. */
async function run(fake) {
  const checks = {};
  const ada = await makeAccount('wpada', 'Ada');
  const bo = await signInAsGuest('Bo');
  const boToken = bo.access_token;
  const cy = await signInAsGuest('Cy');

  const board = (await rpc('create_board', ada.token, { p_name: 'Ours', p_kind: 'couple' })).body;
  const page = (await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id`, { token: ada.token })).body[0].id;
  const code = (await rpc('current_invite', ada.token, { p_board_id: board })).body[0].code;
  expect((await rpc('join_board', boToken, { p_code: code })).body?.status === 'joined', 'Bo could not join');

  const adaPhone = (await rpc('register_device', ada.token, { p_token: `ada-${randomUUID()}`, p_platform: 'android' })).body;
  const boToken1 = `bo-${randomUUID()}`;
  const boPhone = (await rpc('register_device', boToken, { p_token: boToken1, p_platform: 'android' })).body;
  const boOld = (await rpc('register_device', boToken, { p_token: `gone-${randomUUID()}`, p_platform: 'android' })).body;
  for (const [token, device] of [[ada.token, adaPhone], [boToken, boPhone], [boToken, boOld]]) {
    await rpc('set_widget_boards', token, { p_device_id: device, p_board_ids: [board] });
  }

  // A stranger is refused, even with a real file name.
  await upload(ada.token, `${board}/widget/1-0.png`);
  const stranger = await report(cy.access_token, { board_id: board, page_id: page, page_seq: 0, path: `${board}/widget/1-0.png` });
  checks['a stranger is refused (403 not_member)'] = stranger.status === 403 && stranger.body?.error === 'not_member';
  checks['no push after a refusal'] = fake.state.pushes.length === 0;

  // First image: pushed to Bo's phones only.
  const first = await report(ada.token, { board_id: board, page_id: page, page_seq: 0, path: `${board}/widget/1-0.png`, device_id: adaPhone });
  checks.first = first.body;
  checks['first image: kept and pushed'] = first.status === 200 && first.body.status === 'kept' && first.body.push === true;
  const tokensPushed = fake.state.pushes.map((m) => m.token);
  checks['push went to Bo\'s two devices, not to Ada\'s own phone'] =
    tokensPushed.length === 2 && tokensPushed.every((t) => !t.startsWith('ada-'));
  checks['OAuth JWT signed with the service account key'] = fake.state.tokens >= 1 && fake.state.badJwt === 0;
  const message = fake.state.pushes.find((m) => m.token === boToken1);
  checks['push is data-only, normal priority, with board, number and seq'] = !!message && !message.notification &&
    message.android?.priority === 'normal' && message.data.board === board && message.data.number === '1' &&
    message.data.seq === '0';
  const image = message ? await fetch(message.data.url) : null;
  const bytes = image ? Buffer.from(await image.arrayBuffer()) : Buffer.alloc(0);
  checks['the pushed URL downloads the image without a session'] = image?.status === 200 && bytes.equals(PNG);
  checks['FCM gone token: device deleted'] = first.body.gone === 1 &&
    (await rpc('register_device', boToken, { p_token: boToken1, p_platform: 'android' })).status === 200 &&
    (await call('GET', `/rest/v1/devices?id=eq.${boOld}&select=id`, { token: boToken })).body.length === 0;

  // A newer image inside 15 s: kept, not pushed; the old file is removed.
  await draw(ada.token, board, page);
  await upload(ada.token, `${board}/widget/1-1.png`);
  const before = fake.state.pushes.length;
  const second = await report(ada.token, { board_id: board, page_id: page, page_seq: 1, path: `${board}/widget/1-1.png`, device_id: adaPhone });
  checks.second = second.body;
  checks['newer image inside 15 s: kept, no push, retry_after given'] = second.body.status === 'kept' &&
    second.body.push === false && second.body.retry_after >= 1 && fake.state.pushes.length === before;
  const oldFile = await call('GET', `/storage/v1/object/board-files/${board}/widget/1-0.png`, { token: ada.token });
  checks['the replaced file is removed'] = oldFile.status === 400 || oldFile.status === 404;

  // The retry after the window pushes the last image.
  await sleep((second.body.retry_after + 1) * 1000);
  // Review M1: the push fails after the database marked it pushed; the retry must still push it.
  fake.state.dropNext = true;
  const failed = await report(ada.token, { board_id: board, page_id: page, page_seq: 1, path: `${board}/widget/1-1.png`, device_id: adaPhone });
  checks['a push that fails is answered 502 push_failed'] = failed.status === 502 && failed.body?.error === 'push_failed';
  await sleep(16000);
  const retry = await report(ada.token, { board_id: board, page_id: page, page_seq: 1, path: `${board}/widget/1-1.png`, device_id: adaPhone });
  checks.retry = retry.body;
  const last = fake.state.pushes.at(-1);
  checks['retry after the window: pushed, seq 1, only to Bo\'s live device'] = retry.body.push === true &&
    retry.body.sent === 1 && last?.token === boToken1 && last?.data.seq === '1';

  // A bad report never reaches the database.
  const bad = await report(ada.token, { board_id: 'x', page_id: page, page_seq: 0, path: 'y' });
  checks['a malformed report is refused (400)'] = bad.status === 400;

  // The app's own code: WidgetPublisher and SupabaseWidgetServer (apps/client/test_stack_widget).
  const appToken = `bo-app-${randomUUID()}`;
  // Not spawnSync: the fake FCM lives in this process and must keep answering while the app test runs.
  const app = await runAsync(`"${FLUTTER}" test test_stack_widget --reporter expanded`, {
    cwd: join(REPO, 'apps', 'client'),
    env: { ...process.env, LL_SUPABASE_URL: API, LL_SUPABASE_KEY: PUBLISHABLE_KEY, LL_BO_TOKEN: appToken },
  });
  const appOut = app.out;
  if (app.status !== 0) console.error(appOut.slice(-5000));
  const appBoard = appOut.match(/WIDGETBOARD ([0-9a-f-]{36})/)?.[1];
  checks.app_tail = appOut.split('\n').filter((l) => l.trim()).slice(-4);
  checks['app test passed (publisher, upload, report through the app code)'] =
    app.status === 0 && /All tests passed/.test(appOut) && !/Skip:/.test(appOut);
  const appPush = fake.state.pushes.find((m) => m.token === appToken);
  checks['the app image reached the friend widget device (board, page 1, seq 1)'] =
    !!appPush && appPush.data.board === appBoard && appPush.data.number === '1' && appPush.data.seq === '1';
  return checks;
}

const { publicKey, privateKey } = generateKeyPairSync('rsa', {
  modulusLength: 2048,
  publicKeyEncoding: { type: 'spki', format: 'pem' },
  privateKeyEncoding: { type: 'pkcs8', format: 'pem' },
});
const fake = startFakeFcm(publicKey);
const served = await serveFunctions(privateKey);
let checks;
try {
  checks = await run(fake);
} finally {
  served.child.kill();
  await stopEdgeRuntime();
  fake.server.close();
}
const failed = Object.entries(checks).filter(([, v]) => v === false).map(([k]) => k);
const file = writeEvidence('widget-push', { checks, failed }, 'phase-5');
console.log(JSON.stringify(checks, null, 2));
console.log(failed.length === 0 ? `WIDGET-PUSH PASS (${file})` : `WIDGET-PUSH FAIL: ${failed.join('; ')}`);
process.exit(failed.length === 0 ? 0 : 1);
