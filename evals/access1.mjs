// Eval ACCESS-1: a non-member cannot read or write a board, page, operation, file (photo or
// snapshot) or live channel; a member can. Runs through the real APIs of the local stack.
// Usage: node evals/access1.mjs   (needs: supabase start --workdir .)

import {
  call, rpc, expect, sleep, makeAccount, writeEvidence, joinChannel, sendBroadcast,
} from './lib/local_stack.mjs';

// A 1x1 PNG, enough to stand for a photo or a snapshot.
const PNG = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64',
);

/** Runs every ACCESS-1 check and returns them as name -> true/false. */
async function run() {
  const checks = {};
  const owner = await makeAccount('access-owner', 'Owner');
  const friend = await makeAccount('access-friend', 'Friend');
  const stranger = await makeAccount('access-stranger', 'Stranger');

  const made = await rpc('create_board', owner.token, { p_name: 'Access board', p_kind: 'couple' });
  expect(made.status === 200, `create_board failed: ${made.status} ${JSON.stringify(made.body)}`);
  const board = made.body;
  const pages = await call('GET', `/rest/v1/pages?board_id=eq.${board}&select=id`, { token: owner.token });
  const page = pages.body[0].id;
  // The friend joins through the server (invites arrive in Phase 4).
  const joined = await call('POST', '/rest/v1/board_members', {
    asServer: true, body: { board_id: board, user_id: friend.id },
  });
  expect(joined.status === 201, `adding friend failed: ${joined.status} ${JSON.stringify(joined.body)}`);

  const op = await call('POST', '/rest/v1/operations', {
    token: owner.token, body: { id: crypto.randomUUID(), board_id: board, page_id: page, kind: 'stroke', payload: { p: [1, 2] } },
  });
  checks.memberWritesOperation = op.status === 201;

  // Tables.
  for (const table of ['boards', 'board_members', 'pages', 'operations']) {
    const column = table === 'boards' ? 'id' : 'board_id';
    const asStranger = await call('GET', `/rest/v1/${table}?${column}=eq.${board}`, { token: stranger.token });
    const asFriend = await call('GET', `/rest/v1/${table}?${column}=eq.${board}`, { token: friend.token });
    checks[`stranger reads no ${table}`] = asStranger.status === 200 && asStranger.body.length === 0;
    checks[`friend reads ${table}`] = asFriend.status === 200 && asFriend.body.length > 0;
  }
  const strangerWrite = await call('POST', '/rest/v1/operations', {
    token: stranger.token, body: { id: crypto.randomUUID(), board_id: board, page_id: page, kind: 'stroke' },
  });
  checks['stranger cannot write an operation'] = strangerWrite.status >= 400;
  const strangerJoin = await call('POST', '/rest/v1/board_members', {
    token: stranger.token, body: { board_id: board, user_id: stranger.id },
  });
  checks['stranger cannot add themself as a member'] = strangerJoin.status >= 400;
  const anonRead = await call('GET', `/rest/v1/operations?board_id=eq.${board}`);
  checks['no sign-in reads nothing'] = anonRead.status >= 400 || anonRead.body.length === 0;

  // Files: photos and snapshots live under "<board id>/" in the private bucket.
  for (const [label, path] of [['photo', `${board}/photos/a.png`], ['snapshot', `${board}/snapshots/1.png`], ['widget image', `${board}/widget/1-1.png`]]) {
    const up = await call('POST', `/storage/v1/object/board-files/${path}`, { token: owner.token, raw: PNG, contentType: 'image/png' });
    checks[`member uploads a ${label}`] = up.status === 200;
    const strangerUp = await call('POST', `/storage/v1/object/board-files/${board}/${label}-stranger.png`, {
      token: stranger.token, raw: PNG, contentType: 'image/png',
    });
    checks[`stranger cannot upload a ${label}`] = strangerUp.status >= 400;
    const friendGet = await call('GET', `/storage/v1/object/authenticated/board-files/${path}`, { token: friend.token });
    const strangerGet = await call('GET', `/storage/v1/object/authenticated/board-files/${path}`, { token: stranger.token });
    const publicGet = await call('GET', `/storage/v1/object/public/board-files/${path}`);
    checks[`friend reads the ${label}`] = friendGet.status === 200;
    checks[`stranger cannot read the ${label}`] = strangerGet.status >= 400;
    checks[`no public link to the ${label}`] = publicGet.status >= 400;
    const strangerDelete = await call('DELETE', `/storage/v1/object/board-files/${path}`, { token: stranger.token });
    const stillThere = await call('GET', `/storage/v1/object/authenticated/board-files/${path}`, { token: friend.token });
    checks[`stranger cannot delete the ${label}`] = strangerDelete.status >= 400 || stillThere.status === 200;
  }

  // Widget images (Phase 5): only members see a board's image row; strangers cannot set one or see devices.
  const set = await rpc('set_board_image', owner.token, { p_board_id: board, p_page_id: page, p_page_seq: 1, p_path: `${board}/widget/1-1.png` });
  checks['member sets the widget image'] = set.status === 200;
  const imgStranger = await call('GET', `/rest/v1/board_images?board_id=eq.${board}`, { token: stranger.token });
  const imgFriend = await call('GET', `/rest/v1/board_images?board_id=eq.${board}`, { token: friend.token });
  checks['stranger reads no board_images'] = imgStranger.status === 200 && imgStranger.body.length === 0;
  checks['friend reads board_images'] = imgFriend.status === 200 && imgFriend.body.length === 1;
  const strangerSet = await rpc('set_board_image', stranger.token, { p_board_id: board, p_page_id: page, p_page_seq: 1, p_path: `${board}/widget/1-1.png` });
  checks['stranger cannot set the widget image'] = strangerSet.status >= 400;
  const device = await rpc('register_device', owner.token, { p_token: `access-${crypto.randomUUID()}`, p_platform: 'android' });
  checks['member registers a device'] = device.status === 200;
  const devStranger = await call('GET', '/rest/v1/devices?select=id', { token: stranger.token });
  const wbStranger = await call('GET', '/rest/v1/widget_boards?select=board_id', { token: stranger.token });
  checks['stranger sees no devices or widget boards'] = devStranger.status === 200 && devStranger.body.length === 0 &&
    wbStranger.status === 200 && wbStranger.body.length === 0;

  // Live channel.
  const topic = `board:${board}`;
  const ownerChannel = await joinChannel(topic, owner.token);
  const friendChannel = await joinChannel(topic, friend.token);
  const strangerChannel = await joinChannel(topic, stranger.token).catch((e) => ({ ok: false, reason: e.message }));
  checks['owner joins the live channel'] = ownerChannel.ok;
  checks['friend joins the live channel'] = friendChannel.ok;
  checks['stranger cannot join the live channel'] = !strangerChannel.ok;
  sendBroadcast(ownerChannel.socket, topic, { points: [1, 2, 3] });
  await sleep(1500);
  checks['friend receives live points'] = friendChannel.received.some((m) => m.event === 'points');
  // A stranger also cannot send into the channel through the REST broadcast endpoint.
  const strangerSend = await call('POST', '/realtime/v1/api/broadcast', {
    token: stranger.token,
    body: { messages: [{ topic, event: 'points', payload: { evil: true }, private: true }] },
  });
  await sleep(1500);
  checks['stranger cannot send into the live channel'] =
    !friendChannel.received.some((m) => m.payload?.evil === true);
  checks.strangerSendStatus = strangerSend.status;
  for (const channel of [ownerChannel, friendChannel, strangerChannel]) channel.socket?.close();
  return checks;
}

const checks = await run();
const failed = Object.entries(checks).filter(([, v]) => v === false).map(([k]) => k);
const file = writeEvidence('access1', { eval: 'ACCESS-1', pass: failed.length === 0, failed, checks });
console.log(JSON.stringify(checks, null, 1));
console.log(`ACCESS1 ${failed.length === 0 ? 'PASS' : 'FAIL'} (${failed.length} failed) -> ${file}`);
process.exit(failed.length === 0 ? 0 : 1);
