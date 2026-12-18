# 0010: Foundation schema, server-side limits, and the sign-in paths

Date: 2026-12-18. Status: accepted (Phase 3). Builds on 0007 (guests and email codes).

## Schema (supabase/migrations/20261218100000-100300)
- `profiles`, `boards`, `board_members`, `pages`, `operations`, `plans`, `plan_board_kinds`,
  `plan_assignments`, `feature_flags`, `guest_transfers`. RLS is on for every table (a database test checks it).
- Privileges start from nothing: every table first revokes all from `anon` and `authenticated`, then grants
  only what the app needs. Boards, members and pages have no insert grant: they are made only by server functions.
- Policies call `private.is_board_member()` (security definer, in a schema the API does not expose),
  so the `board_members` policy does not call itself.
- Operations are never changed: no update or delete grant. `seq` is the server order; `id` comes from the device.
- Live channel: private topics `board:<board id>`; only members join, send or receive (policies on `realtime.messages`).
- Files: one private bucket `board-files`, paths `<board id>/...`, PNG, JPEG or WebP, 10 MB. Members read and add;
  nobody updates or deletes through the API.
- `feature_flags` is readable before sign-in (`apple_sign_in`, `google_sign_in`), so never store a secret there.

## Plan limits on the server (PLAN-1)
- Plans are rows: plan 1 = 1 couple board (2 people); plan 2 = 1 couple (2) + 1 group (5); plan 3 = open boards
  of 10, hidden cap 20. No row in `plan_assignments` means plan 1. Only the server (admin site later) writes it.
- `create_board()` takes a per-user advisory lock, so many requests at once cannot all pass the count.
  Without the lock, 10 requests at once made more than one board (mutation run, 2026-12-18).
- The member limit is a trigger on `board_members` that locks the board row; it applies to every insert,
  also the server's own. 6 joins at once on a couple board leave exactly 2 members.
- The limit is copied to `boards.member_limit` when the board is made; the app cannot change it.

## GUEST-2: the guest's email already has an account
Linking that email is refused with `email_exists` (unchanged from 0007). The app then offers:
1. While still the guest: `start_guest_transfer()` gives a one-time code (32 random bytes, stored only as a
   SHA-256 hash, 10 minutes).
2. Sign in to the account with the email code.
3. `claim_guest_transfer(code)` moves, in one transaction, the guest's owned boards, memberships and own lines to
   the account, then deletes the empty guest. If the account is already on a board, the guest's row is dropped
   and the stronger role is kept.
Holding the code proves being that guest, because only the guest's session could ask for it.
The app keeps the guest's refresh token until the claim succeeds. A claim that fails on the network can be
retried from the account page; a code that ran out brings the guest's session back (`MoveNeedsRestart`),
so the boards are never left under a guest nobody can sign in to. Remaining gap: if the app is killed in the
seconds between the account sign-in and the claim, the guest session is gone from the device (not persisted).
Rejected: merging on the server by email alone (anyone who knows an email could pull a guest's boards), and
asking the guest to give up their boards (silent loss, fails GUEST-2).
Known gap: after a move the account may own more boards than its plan allows, and repeated moves can pass
even the hidden cap of 20 (reviewer probe: 4 boards on plan 1). Nothing is deleted; PLAN-2 in Phase 4 makes the
extra boards view-only, and must also cover boards that arrive by a move.

## Account deletion and export
- `delete_my_account()`: each owned board goes to the longest-standing other member; a board with no other member
  is deleted with its pages and lines. The user's lines on boards that stay are kept with `author_id` null
  (the drawing belongs to the shared board; the link to the person is removed).
- `export_my_data()`: account, profile, plan, boards with role, and the user's own operations. Nothing of others.
- Files of deleted boards stay in storage until a server clean-up job (Phase 4); the database cannot delete them.
- A user who owns a board cannot be deleted from the dashboard or the admin API (`boards.owner_id` is "restrict").
  That is on purpose: Phase 6 "delete on request" must run the same hand-over as `delete_my_account`.

## Abandoned guests
`cleanup_abandoned_guests(30)` (server only) deletes guests with no board membership, not seen for 30 days.
Scheduled nightly at 03:17 UTC with pg_cron (migration 20261218100400).

## Live channel: private topics only
Our policies cover only private channels. A client can still open a *public* channel with the same name
(reviewer probe: joins and REST broadcast accepted), and it is isolated from the private one, so nothing leaks;
but it is an open relay that costs quota. Phase 4, when the live channel is built: turn off public channels on
the hosted project (Realtime setting "allow public access") and add a public-join check to ACCESS-1.

## Code guessing
Codes are 6 digits and live 10 minutes. Verify is limited to 30 per 5 minutes per IP (default), so one IP gets
at most 60 tries per code, a 1 in 16,000 chance. GoTrue has no per-code attempt limit (not found in its settings).
Many IPs together could do better; before Gate C add a captcha on code requests or tighter limits.

## Auth settings (local config and hosted project)
Anonymous sign-ins on (30 per hour per IP), "confirm email" on, codes 6 digits and 10 minutes (`otp_expiry` 600),
every template (confirmation, invite, recovery, magic link, email change, reauthentication) shows only the code
(local only: the hosted free project refuses template changes without its own SMTP sender, so hosted emails
still carry the default text until an SMTP provider is set before Gate C),
manual linking on (for linking Google to a guest), Google and Apple off until their clients exist.

## Sign-in paths in the app
- Guest: name only (anonymous sign-in, name in metadata, a trigger makes the profile).
- Email code: sign in (`otp` with `create_user: false`, then `verify`), or link to a guest (`email_change` code).
- Google: native sign-in on Android and iOS (`google_sign_in`), then `signInWithIdToken`, or for a guest
  `linkIdentityWithIdToken`, so the user id stays. Windows has no native Google sign-in; Windows uses guest and
  email code until a browser flow is added. Off behind `google_sign_in` until Ben creates the OAuth clients.
- Apple: same shape with `sign_in_with_apple`, behind `apple_sign_in`, off until Gate B.
