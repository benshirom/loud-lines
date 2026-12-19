# 0016: Admin site: power on the server, two-step admins, append-only audit log

Date: 2026-12-19. Status: accepted (Phase 6). Builds on 0010 (schema, RLS, plans, account deletion hand-over).
Ben's choices (2026-12-19): host on Netlify; plain TypeScript site (Vite + supabase-js); "block a person" as below.

## Where the power lives
- The site is static files on Netlify. It holds only the public project URL and the public key, like the app.
  Every check is on the server, so a copy of the site, or a normal user calling the API directly, gets nothing.
- The API calls only functions in exposed schemas, so admin functions are `public.admin_*`, granted to
  `authenticated` only, and each one starts with `private.require_admin()`. Anon cannot call them at all.
- Actions that need the service role (ban a sign-in, sign links for photos) go through one Edge Function `admin`.
  It first calls the matching `admin_*` database function with the caller's own token, so the admin check and the
  audit row happen in the database; only then does it act with the service role. A ban that half fails (database
  blocked, sign-in not banned) is repaired by pressing again: "already_blocked" still sets the sign-in ban.
- Deleting an account needs no service role: `admin_delete_user` runs the same `private.remove_account` as
  `delete_my_account`, in the database (changed from the first plan, which put it in the Edge Function).

## Who is an admin
- A row in `admin_users` (user id, added time, disabled time). Added only by a script Ben runs with the service role,
  never from the site, so a taken-over admin session cannot add others.
- And a two-step session: email code (no passwords, as in the app), then a code from an authenticator app
  (Supabase Auth TOTP). The token then carries `aal = 'aal2'`. `private.is_admin()` needs the row, not disabled,
  and `aal2` in the current token. An admin with only the email step is refused like a stranger.
- TOTP is turned on for the project. Any user may enroll a factor; that gives nothing without the admin row.

## Audit log
- `admin_audit_log`: time, admin id, action, target kind and id, details (json), reason. Never changed:
  no insert, update or delete grant for any API role; a trigger refuses update and delete, and another refuses
  truncate, for every role including the service role and the table owner's normal path.
- Rows are added only by `private.audit()`, called inside each admin function in the same transaction.
  If the audit write fails, the action is rolled back.
- Admins read the log through `admin_list_audit()`, which is itself an admin function.

## Privacy
- Lists show names, counts and dates, never drawings.
- Consent comes only from the board's current owner (give_content_consent), for 1 to 14 days; it ends when the
  owner changes or the person leaves (review M1). Reads with no personal data (plans, system numbers, the log
  itself) are not logged; every change and every read of people's data is.
- Board content opens only through `admin_open_board(board, reason)`: it needs an open report on that board or
  the owner's recorded consent, and logs each opening with the reason.

## Blocks
- Admin blocks a user: sign-in banned (Auth ban, via the Edge Function) and all writes refused on the server.
  Nothing deleted. Unblock undoes both.
- Admin blocks a board: view-only for everyone. Nothing deleted.
- A user blocks a person (Ben's choice): the person leaves boards I own and cannot join them again. On someone
  else's board I can leave or report. Their lines are not hidden.
- A person sees the list of people they blocked (my_blocked_people, names from profiles even after leaving the
  boards) and can unblock them from the account page (2026-12-20).
- Blocks also cover renames and profile edits (review M2) and memberships moved by a guest transfer, which are
  skipped, not failed, so the transfer still finishes (review M3).
- Reports from the app in V1 name the board and optionally a person; no note or page yet (the server takes both).

## Delete on request
Same hand-over as `delete_my_account` (0010), through the shared `private.remove_account`: owned boards go to the
longest-standing member, the person's support tickets are deleted, then the auth user. The admin types the account's
email to confirm; admin accounts are refused; the audit row keeps the id and board counts, not the email. Guests have
no email, so they cannot be deleted from the site (they can delete themselves, and unused guests go after 30 days).
Running it on a real person's account is Gate D.

## Rejected
- A hidden admin web route inside the app: PLAN says no browser version for users, and it would mix admin code into
  the app.
- Checking the admin role only in the site: anyone can call the API directly.
- A separate admin password: the product has no passwords; TOTP gives the second step without one.
