// Evals SYNC-1, COST-1 and COST-2 on the real live channel of the local stack.
// Runs apps/client/tool/sync1_pair.dart (two devices, the app's own live and sync code) and checks:
// SYNC-1 live line on the second device in under 1 s (p95); COST-1 drawing alone sends 0 live messages;
// COST-2 at most 300 batches per drawing minute. Local network only: the hosted numbers differ (decision 0004).
// Usage: node evals/sync1.mjs [--seconds 60]   (needs: supabase start --workdir .; flutter pub get in apps/client)

import { spawn } from 'node:child_process';
import { join } from 'node:path';
import { API, PUBLISHABLE_KEY, REPO, writeEvidence } from './lib/local_stack.mjs';

const DART = process.env.DART_EXE ?? 'C:\\dev\\flutter\\bin\\cache\\dart-sdk\\bin\\dart.exe';
const secondsArg = process.argv.indexOf('--seconds');
const seconds = secondsArg > 0 ? process.argv[secondsArg + 1] : '60';

/** Runs the pair script and returns its JSON line. */
function runPair() {
  return new Promise((resolve, reject) => {
    const child = spawn(DART, ['tool/sync1_pair.dart', '--seconds', seconds], {
      cwd: join(REPO, 'apps', 'client'),
      env: { ...process.env, LL_SUPABASE_URL: API, LL_SUPABASE_KEY: PUBLISHABLE_KEY },
    });
    let out = '';
    let err = '';
    child.stdout.on('data', (d) => (out += d));
    child.stderr.on('data', (d) => (err += d));
    child.on('exit', (code) => {
      const line = out.split('\n').find((l) => l.startsWith('{'));
      if (code !== 0 || !line) reject(new Error(`pair exited ${code}: ${err.slice(0, 800)}`));
      else resolve(JSON.parse(line));
    });
  });
}

const r = await runPair();
const checks = {
  'COST-1: alone, 0 live batches sent': r.alone_batches_sent === 0,
  'COST-1: alone, 0 hints sent': r.alone_hints_sent === 0,
  'COST-2: at most 300 batches per drawing minute': r.batches_per_minute <= 300,
  'SYNC-1: every drawn point arrived live': r.points_measured === r.points_drawn && r.points_drawn > 0,
  'SYNC-1: live point p95 under 1000 ms': r.point_latency_ms.p95 !== null && r.point_latency_ms.p95 < 1000,
  'every finished line arrived through the hint (before the final sync)': r.lines_arrived_by_hint === r.lines,
  'finished lines arrive within 1000 ms (p95)': r.line_latency_ms.p95 !== null && r.line_latency_ms.p95 < 1000,
  'no live copy is left after its line landed': r.ghost_live_lines === 0,
  'rule 6: batches (hints inside) plus presence stay within 300 per minute': r.messages_per_minute <= 300,
  'both devices end with the same board': r.boards_identical === true,
};
const failed = Object.entries(checks).filter(([, v]) => !v).map(([k]) => k);
const file = writeEvidence('sync1', { eval: 'SYNC-1, COST-1, COST-2 (local stack)', pass: failed.length === 0, failed, checks, measured: r }, 'phase-4');
console.log(JSON.stringify({ checks, measured: r }, null, 1));
console.log(`SYNC1 ${failed.length === 0 ? 'PASS' : 'FAIL'} (${failed.length} failed) -> ${file}`);
process.exit(failed.length === 0 ? 0 : 1);
