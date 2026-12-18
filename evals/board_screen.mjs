// Eval: the synced board (BoardModel on the sync engine and live channel) against the local stack.
// Runs apps/client/test_stack/board_stack_test.dart with the local stack's URL and public key:
// two guests draw, erase, undo and clear; the other board follows (decision 0012).
// Usage: node evals/board_screen.mjs   (needs: supabase start --workdir .; flutter pub get in apps/client)

import { spawnSync } from 'node:child_process';
import { join } from 'node:path';
import { API, PUBLISHABLE_KEY, REPO, writeEvidence } from './lib/local_stack.mjs';

const FLUTTER = process.env.FLUTTER_EXE ?? 'C:\\dev\\flutter\\bin\\flutter.bat';
const run = spawnSync(`"${FLUTTER}" test test_stack --reporter expanded`, {
  cwd: join(REPO, 'apps', 'client'),
  env: { ...process.env, LL_SUPABASE_URL: API, LL_SUPABASE_KEY: PUBLISHABLE_KEY },
  encoding: 'utf8',
  shell: true,
  timeout: 300000,
});
const out = `${run.stdout ?? ''}${run.stderr ?? ''}`;
const pass = run.status === 0 && /All tests passed/.test(out) && !/Skip:/.test(out);
const file = writeEvidence('board-screen', { eval: 'synced board on the local stack', pass, tail: out.split('\n').slice(-15) }, 'phase-4');
console.log(out.split('\n').slice(-8).join('\n'));
console.log(`BOARD-SCREEN ${pass ? 'PASS' : 'FAIL'} -> ${file}`);
process.exit(pass ? 0 : 1);
