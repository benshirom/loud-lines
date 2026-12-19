# 0004: Live points over Supabase Realtime Broadcast, only while someone else is on the board

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
- Live points travel as Supabase Realtime **Broadcast** messages, batched every 200 ms.
- Supabase **Presence** tells each device whether anyone else has the board open. Alone, nothing is sent.
- Everything goes through the small `LiveTransport` interface (`apps/client/lib/spikes/s2_sync/live_transport.dart`),
  so the service can be replaced (sync rule 8).
- Finished strokes are still saved to the database (sync rule 4). The spike did not test that part.

## Measured (spike S2, 2026-12-18, Ben's PC and S25 Ultra, home network, project in eu-central-1)
One device draws with the fake finger for 60 s; the other answers every batch with an ack.
One-way delay is at most the round trip, so the round trip is a safe upper bound that needs no shared clock.

| Direction | Batches | Arrived | Round trip p50 / p95 / max | Points per batch | Bytes per batch | Batches per minute |
|---|---|---|---|---|---|---|
| Windows draws, phone watches | 362 | 362 | 151 / 188 / 230 ms | 8.3 | 169 | 362 |
| Phone draws, Windows watches | 455 | 455 | 155 / 179 / 272 ms | 15.5 | 241 | 455 |

- **SYNC-1 passes.** Finger to friend's screen, worst case: up to 200 ms waiting for the batch, plus the
  one-way trip (below 188 ms at p95), plus one frame. That is about 0.4 s, under the 1 s target.
- **COST-1 passes.** Drawing alone for 10 s: 0 batches sent (61 and 74 batches dropped locally).
- Evidence: `docs/evidence/phase-1/s2-*.txt`. One run per direction.

## Cost per pair per month
Supabase counts each message once when sent and once per receiver **[checked, plan section 4]**.
Assumption from the plan: two people, each draws 10 minutes a day, 30 days.

| Rate used | Messages per pair per month | Pairs on Free (2 M) | Pro: pairs in 5 M | Pro, per extra pair |
|---|---|---|---|---|
| Target 300 batches/min (5 per second) | 360,000 | 5 | 13 | 0.90 USD |
| Measured worst 455 batches/min | 546,000 | 3 | 9 | 1.37 USD |

Presence adds a few messages per session (4 to 6 seen per device per run), which is small next to points.
The acks in the spike are for measuring only and are not counted.

**Peak limit matters more than the monthly quota.** Free allows 100 messages per second for the whole
project **[checked]**. One pair drawing at the same moment uses about 4 x 7.6 = 30 per second
(2 senders, each also received once), using the spike's 455 batches per minute. So only about 3 pairs can draw
at the same second on Free. At the 300-per-minute budget (COST-2) it is 4 x 5 = 20 per second, about 5 pairs.
Both figures assume received messages count toward the 100 per second limit; that is **[not checked]**.
Pro raises the limit **[verify the exact number before Gate B]**.

## Why the phone sent more than 5 per second
The spike sends the rest of a line at once when a new line starts. The fake finger draws very short
lines (0.4 s), so that adds about 2.6 extra batches per second. Real drawing has longer lines.

## Consequences for Phase 4
- Do not send an extra batch when a new line starts: one batch may carry the end of one line and the start of the next.
- Budget for COST-2: at most 300 batches per drawing minute per device.
- Use private channels with RLS (sync rule 9). The spike used a public channel with throwaway data.
- Watch the peak rate per project. Before public release (Gate B, Pro plan), measure again with several pairs.

## Phase 4: built and measured on the local stack (2026-12-18)
- `lib/sync/live_channel.dart` (`LiveLink` interface, Supabase private channel `board:<id>`, presence key = device id,
  so my other devices count as "others"), `live_points.dart` (batches only on the 200 ms tick, so one batch carries the
  end of one line and the start of the next), `live_session.dart` (wiring with the sync engine; a stored line sends
  a hint `{page, seq}` so others fetch it at once; friends' live lines go away when their operation lands).
- A live line uses the id its stroke operation will get, so the live copy and the stored line are matched exactly.
- `evals/sync1.mjs`, 60 s of fake-finger drawing between two devices on the local stack: 2950 of 2950 points arrived
  live, p50 109 ms, p95 190 ms, max 231 ms (includes up to 200 ms waiting for the batch); 273 batches per drawing
  minute (COST-2 <= 300); drawing alone sent 0 batches and 0 hints (COST-1); finished lines arrived through the hint
  p95 76 ms. Local network: the hosted project in eu-central-1 adds the trip measured in S2 (p95 under 190 ms).
- The client delivers broadcasts with our payload at the top level (realtime_client 2.13); the reader accepts both
  shapes (first run: 0 points arrived).
- Open: public channels off on the hosted project (Phase 4 step 12); a removed member may still receive until the
  channel checks again (Minor).

## Phase 4 review fixes (2026-12-18)
- The "new operation" hint rides inside the next point batch (`op: {page, seq}`) instead of its own message. So
  finishing a line costs no extra message (rule 6), and the hint always arrives with or after the end of the line,
  which removed live "ghost" copies that came back after their line had landed. One batch per 200 ms tick at most,
  hints included: 283 per drawing minute in the 60 s run; presence messages are counted too (0 during the run).
- Receivers check every batch (types, at most 20 segments, 2000 points per segment, 20000 per line, finite numbers)
  and ignore a broken one whole. Lines that landed are remembered, so a late batch cannot bring one back.
- Broadcast carries no server-checked sender: `from` is what the sender wrote. Live lines are kept per named sender;
  a member could still pretend to be another member in the live preview (the stored line is checked by RLS).
  Hints for another page (a clear) cost a full sync, so they are taken at most once per 2 s.
- My other device counts as "someone here" (presence key = device). PLAN.md rule 5 says "another person"; the device
  reading is chosen so a line shows live on the same person's phone and PC.
- A board closed while still opening never joins the channel or sends. `LiveSession.resume()` rejoins after a failed join.
- Measured again (60 s, local stack): 100% of points live, p95 190 ms; finished lines through the hint p95 240 ms;
  0 live copies left. A mutation that ignores hints fails 3 checks.
