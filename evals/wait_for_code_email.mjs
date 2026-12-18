// Waits until the local stack sends the code-only email, not the default link email.
// Right after `supabase start`, auth may not have loaded our templates yet (ATTEMPTS.md, CI).
// Used by CI before the evals. Exits 1 if the code email does not arrive within 90 s.

import { call, expect, sleep } from './lib/local_stack.mjs';
import { execFileSync } from 'node:child_process';

const MAIL = JSON.parse(
  execFileSync(process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe', ['status', '-o', 'json', '--workdir', '.'], { encoding: 'utf8' }),
).MAILPIT_URL;

/** Sends one sign-in email to a new test address and returns its subject. */
async function probe(i) {
  const email = `probe-${Date.now()}-${i}@example.test`;
  const made = await call('POST', '/auth/v1/admin/users', { asServer: true, body: { email, email_confirm: true } });
  expect(made.status === 200, `making probe user failed: ${made.status}`);
  await sleep(1500); // one email per address per second
  const otp = await call('POST', '/auth/v1/otp', { body: { email, create_user: false } });
  expect(otp.status === 200, `probe email failed: ${otp.status} ${JSON.stringify(otp.body)}`);
  for (let j = 0; j < 20; j++) {
    const search = await (await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`)).json();
    if (search.messages?.length) return search.messages[0].Subject;
    await sleep(250);
  }
  return '(no email)';
}

for (let i = 0; i < 18; i++) {
  const subject = await probe(i);
  if (subject === 'Your Loud Lines code') {
    console.log(`code-only email after ${i + 1} probe(s)`);
    process.exit(0);
  }
  console.log(`probe ${i + 1}: "${subject}", waiting`);
  await sleep(3500);
}
console.log('auth still sends the default email after 90 s');
process.exit(1);
