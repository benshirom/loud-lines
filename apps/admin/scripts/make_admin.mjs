// Makes an existing account an admin (or disables one). Admins are added only here, never from the site
// (decision 0016). Run by Ben. Prints no key.
// Local stack:  node scripts/make_admin.mjs --local --email ben@example.com
// Hosted:       node scripts/make_admin.mjs --url https://<ref>.supabase.co --key-file C:\dev\secrets\<secret-key>.txt --email ...
// Disable:      add --disable

import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';

const arg = (name) => (process.argv.includes(name) ? process.argv[process.argv.indexOf(name) + 1] : null);
const email = arg('--email');
if (!email) throw new Error('--email is needed');

let url;
let key;
if (process.argv.includes('--local')) {
  const status = JSON.parse(execFileSync(process.env.SUPABASE_CLI ?? 'C:\\dev\\tools\\supabase\\supabase.exe',
    ['status', '-o', 'json', '--workdir', new URL('../../..', import.meta.url).pathname.replace(/^\/([A-Z]:)/, '$1')], { encoding: 'utf8' }));
  url = status.API_URL;
  key = status.SECRET_KEY;
} else {
  url = arg('--url');
  key = readFileSync(arg('--key-file') ?? '', 'utf8').trim();
  if (!url?.startsWith('https://') || !key) throw new Error('--url (https) and --key-file are needed');
}

const headers = { apikey: key, authorization: `Bearer ${key}`, 'content-type': 'application/json' };

/** Finds the account id for the email (pages through the user list). */
async function findUser() {
  for (let page = 1; page < 50; page++) {
    const r = await fetch(`${url}/auth/v1/admin/users?page=${page}&per_page=200`, { headers });
    if (!r.ok) throw new Error(`listing users failed: ${r.status}`);
    const { users = [] } = await r.json();
    const hit = users.find((u) => (u.email ?? '').toLowerCase() === email.toLowerCase());
    if (hit) return hit.id;
    if (users.length < 200) return null;
  }
  return null;
}

const id = await findUser();
if (!id) throw new Error(`no account with that email; sign in to the app once with it first`);
const body = process.argv.includes('--disable')
  ? { user_id: id, disabled_at: new Date().toISOString() }
  : { user_id: id, disabled_at: null, note: 'added by make_admin.mjs' };
const r = await fetch(`${url}/rest/v1/admin_users?on_conflict=user_id`, {
  method: 'POST', headers: { ...headers, prefer: 'resolution=merge-duplicates' }, body: JSON.stringify(body),
});
if (!r.ok) throw new Error(`saving the admin row failed: ${r.status} ${await r.text()}`);
console.log(process.argv.includes('--disable') ? `disabled admin ${id}` : `admin ${id} is set.`);
if (!process.argv.includes('--disable')) {
  // Until the authenticator is connected, the email code alone lets someone connect theirs (review m5).
  console.log('NOW: sign in on the admin site and connect the authenticator app right away.');
}
