# 0016: Admin site: power on the server, two-step admins, append-only audit log

Date: 2026-12-19. Status: accepted (Phase 6). Builds on 0010 (schema, RLS, plans, account deletion hand-over).
Ben's choices (2026-12-19): host on Netlify; plain TypeScript site (Vite + supabase-js); "block a person" as below.

## Where the power lives
- The site is static files on Netlify. It holds only the public project URL and the public key, like the app.
  Every check is on the server, so a copy of the site, or a normal user calling the API directly, gets nothing.
- The API calls only functions in exposed schemas, so admin functions are `public.admin_*`, granted to
  `authenticated` only, and each one starts with `private.require_admin()`. Anon cannot call them at all.
- Actions that need the service role (ban a sign-in, delete an auth user) go through one Edge Function `admin`.
  It checks the caller's own token by calling `private.require_admin()` through the database as that caller,
  then acts with the service role, then writes the audit row.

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
- Board content opens only through `admin_open_board(board, reason)`: it needs an open report on that board or
  the owner's recorded consent, and logs each opening with the reason.

## Blocks
- Admin blocks a user: sign-in banned (Auth ban, via the Edge Function) and all writes refused on the server.
  Nothing deleted. Unblock undoes both.
- Admin blocks a board: view-only for everyone. Nothing deleted.
- A user blocks a person (Ben's choice): the person leaves boards I own and cannot join them again. On someone
  else's board I can leave or report. Their lines are not hidden.

## Delete on request
Same hand-over as `delete_my_account` (0010): owned boards go to the longest-standing member, then the auth user is
deleted. Running it on a real person's account is Gate D.

## Rejected
- A hidden admin web route inside the app: PLAN says no browser version for users, and it would mix admin code into
  the app.
- Checking the admin role only in the site: anyone can call the API directly.
- A separate admin password: the product has no passwords; TOTP gives the second step without one.
