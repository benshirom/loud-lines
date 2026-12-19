// Eval ACCESS-1, hosted part: a stranger with only the public key cannot join a PUBLIC realtime
// channel named like a board channel. Passes only when Realtime "allow public access" is off on
// the hosted project (Phase 4 step 12). Reads the URL and publishable key from
// C:\dev\secrets\supabase-client.json (never printed). Usage: node evals/access1_public_hosted.mjs

import { randomUUID } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const REPO = join(dirname(fileURLToPath(import.meta.url)), '..');
const keys = JSON.parse(readFileSync('C:\\dev\\secrets\\supabase-client.json', 'utf8'));
const API = keys.SUPABASE_URL;
const KEY = keys.SUPABASE_PUBLISHABLE_KEY;

/** Tries to join [topic] as a public channel with no user token; resolves { ok, reason }. */
function joinPublic(topic) {
  return new Promise((resolve, reject) => {
    const socket = new WebSocket(`${API.replace('https', 'wss')}/realtime/v1/websocket?apikey=${KEY}&vsn=1.0.0`);
    const timer = setTimeout(() => { socket.close(); reject(new Error('no join reply')); }, 10000);
    socket.onopen = () => socket.send(JSON.stringify({
      topic: `realtime:${topic}`,
      event: 'phx_join',
      payload: { config: { broadcast: { self: false }, presence: { key: '' }, private: false } },
      ref: '1',
      join_ref: '1',
    }));
    socket.onmessage = (event) => {
      const message = JSON.parse(event.data);
      if (message.event === 'phx_reply' && message.ref === '1') {
        clearTimeout(timer);
        socket.close();
        resolve({ ok: message.payload.status === 'ok', reason: message.payload.response?.reason ?? '' });
      }
    };
    socket.onerror = () => { clearTimeout(timer); reject(new Error('socket error')); };
  });
}

const topic = `board:${randomUUID()}`;
const result = await joinPublic(topic);
// Refused for the right reason only: a wrong key or a server error must not count as a pass.
const checks = {
  'a stranger cannot join a public board-named channel': !result.ok && /PrivateOnly/.test(result.reason),
};
const pass = Object.values(checks).every(Boolean);
const out = join(REPO, 'docs', 'evidence', 'phase-4');
mkdirSync(out, { recursive: true });
const file = join(out, `access1-public-hosted-${new Date().toISOString().replace(/[:.]/g, '-').slice(0, 19)}${pass ? '' : '-FAIL'}.json`);
writeFileSync(file, JSON.stringify({ target: 'hosted', checks, joinReason: result.reason }, null, 2));
console.log(`${pass ? 'ACCESS-1 PUBLIC PASS' : 'ACCESS-1 PUBLIC FAIL'} (${result.ok ? 'joined' : `refused: ${result.reason}`}) -> ${file}`);
process.exit(pass ? 0 : 1);
