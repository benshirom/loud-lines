// Shared helpers for the Phase 3 evals against the local Supabase stack (supabase start --workdir .).
// Owns: reading the stack's URLs and local keys at run time, HTTP calls, test users, email codes.
// Used by evals/access1.mjs, plan1.mjs, guest1.mjs and guest2.mjs. Never point it at the hosted project.

import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

export const REPO = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const SUPABASE = process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe';

// URLs and keys of the running local stack, read at start (nothing in the repo).
const status = JSON.parse(execFileSync(SUPABASE, ['status', '-o', 'json', '--workdir', REPO], { encoding: 'utf8' }));
export const API = status.API_URL;
const MAIL = status.MAILPIT_URL;
const PUBLIC_KEY = status.PUBLISHABLE_KEY;
// The publishable key is public (it ships in the app); the SYNC-3 device script needs it.
export const PUBLISHABLE_KEY = PUBLIC_KEY;
const SERVER_KEY = status.SECRET_KEY;
if (!/^http:\/\/127\.0\.0\.1:/.test(API)) throw new Error(`refusing to run against ${API}: local stack only`);

/** Calls the local API as a user token (or as the server with asServer) and returns { status, body }. */
export async function call(method, path, { token, body, prefer, asServer, raw, contentType } = {}) {
  const key = asServer ? SERVER_KEY : PUBLIC_KEY;
  const headers = { apikey: key, 'content-type': contentType ?? 'application/json' };
  if (token) headers.authorization = `Bearer ${token}`;
  if (asServer) headers.authorization = `Bearer ${SERVER_KEY}`;
  if (prefer) headers.prefer = prefer;
  const response = await fetch(`${API}${path}`, {
    method,
    headers,
    body: raw ?? (body === undefined ? undefined : JSON.stringify(body)),
  });
  const text = await response.text();
  let parsed = text;
  try {
    parsed = text ? JSON.parse(text) : null;
  } catch {
    // Not JSON (for example a downloaded file); keep the text.
  }
  return { status: response.status, body: parsed };
}

/** Calls a database function through the Data API. */
export function rpc(name, token, args = {}) {
  return call('POST', `/rest/v1/rpc/${name}`, { token, body: args });
}

/** Fails the run with a clear message when ok is false. */
export function expect(ok, message) {
  if (!ok) throw new Error(message);
}

export const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

/** Starts a guest session with only a name, like the app does. */
export async function signInAsGuest(name) {
  const { status, body } = await call('POST', '/auth/v1/signup', { body: { data: { name } } });
  expect(status === 200 && body.user?.is_anonymous === true, `guest sign-in failed: ${status} ${JSON.stringify(body)}`);
  return body;
}

/** Waits for the newest email to address in the local mail catcher and returns the 6-digit code. */
export async function codeFor(address, after) {
  for (let i = 0; i < 30; i++) {
    const search = await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent(`to:"${address}"`)}`);
    const { messages = [] } = await search.json();
    const fresh = messages.find((m) => new Date(m.Created).getTime() >= after);
    if (fresh) {
      const message = await (await fetch(`${MAIL}/api/v1/message/${fresh.ID}`)).json();
      const body = message.Text || message.HTML;
      expect(
        !/https?:\/\//.test(message.Text || ''),
        `email to ${address} contains a link (subject "${message.Subject}"): ${(message.Text || '').slice(0, 200)}`,
      );
      const match = body.match(/\b(\d{6})\b/);
      if (match) return match[1];
    }
    await sleep(500);
  }
  throw new Error(`no code email for ${address}`);
}

/** Signs in an existing email account with an emailed code, like the app does. */
export async function signInWithEmailCode(email) {
  const sentAt = Date.now() - 1000;
  let otp = await call('POST', '/auth/v1/otp', { body: { email, create_user: false } });
  // The server allows one code email per address per second (max_frequency); wait and ask once more.
  if (otp.status === 429 && /after \d+ seconds/.test(otp.body?.msg ?? '')) {
    await sleep(2000);
    otp = await call('POST', '/auth/v1/otp', { body: { email, create_user: false } });
  }
  expect(otp.status === 200, `asking for a sign-in code failed: ${otp.status} ${JSON.stringify(otp.body)}`);
  const code = await codeFor(email, sentAt);
  const session = await call('POST', '/auth/v1/verify', { body: { type: 'email', email, token: code } });
  expect(session.status === 200, `sign-in code not accepted: ${session.status} ${JSON.stringify(session.body)}`);
  return session.body;
}

/** Makes a confirmed email account through the server API and signs it in with an email code. */
export async function makeAccount(label, name) {
  const email = `${label}-${Date.now()}-${Math.floor(Math.random() * 1e6)}@example.test`;
  const made = await call('POST', '/auth/v1/admin/users', {
    asServer: true,
    body: { email, email_confirm: true, user_metadata: { name } },
  });
  expect(made.status === 200, `making account failed: ${made.status} ${JSON.stringify(made.body)}`);
  const session = await signInWithEmailCode(email);
  return { email, id: session.user.id, token: session.access_token };
}

/** Writes an eval summary to docs/evidence/<phase> (phase-3 unless given) and returns the file path. */
export function writeEvidence(name, summary, phase = 'phase-3') {
  const out = join(REPO, 'docs', 'evidence', phase);
  mkdirSync(out, { recursive: true });
  const stamp = new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19);
  const file = join(out, `${name}-${stamp}.json`);
  writeFileSync(file, JSON.stringify(summary, null, 2));
  return file;
}

/** Joins a private board channel over the realtime socket; resolves with { ok, reason, socket, received }. */
export function joinChannel(topic, token) {
  return new Promise((resolve, reject) => {
    const url = `${API.replace('http', 'ws')}/realtime/v1/websocket?apikey=${PUBLIC_KEY}&vsn=1.0.0`;
    const socket = new WebSocket(url);
    const received = [];
    const timer = setTimeout(() => reject(new Error(`no join reply for ${topic}`)), 10000);
    socket.onopen = () => {
      socket.send(JSON.stringify({
        topic: `realtime:${topic}`,
        event: 'phx_join',
        payload: { config: { broadcast: { self: false }, presence: { key: '' }, private: true }, access_token: token },
        ref: '1',
        join_ref: '1',
      }));
    };
    socket.onmessage = (event) => {
      const message = JSON.parse(event.data);
      if (message.event === 'phx_reply' && message.ref === '1') {
        clearTimeout(timer);
        const ok = message.payload.status === 'ok';
        resolve({ ok, reason: message.payload.response?.reason ?? '', socket, received });
      } else if (message.event === 'broadcast') {
        received.push(message.payload);
      } else if (message.event === 'phx_error' || message.event === 'system') {
        received.push({ system: message.payload });
      }
    };
    socket.onerror = () => {
      clearTimeout(timer);
      reject(new Error(`socket error for ${topic}`));
    };
  });
}

/** Sends one broadcast message on a joined channel. */
export function sendBroadcast(socket, topic, payload) {
  socket.send(JSON.stringify({
    topic: `realtime:${topic}`,
    event: 'broadcast',
    payload: { type: 'broadcast', event: 'points', payload },
    ref: String(Date.now()),
    join_ref: '1',
  }));
}
