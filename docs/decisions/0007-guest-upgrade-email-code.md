# 0007: Guests are Supabase anonymous users; linking an email keeps the same user id

Date: 2026-12-18. Status: accepted for the spike; confirm at Gate A.

## Decision
- "Enter as a guest with a name only" = Supabase **anonymous sign-in**. The name goes in user metadata.
- "Link an account later with an email code" = add an email to the same user (`PUT /auth/v1/user`) and
  confirm it with the 6-digit code from the email (`verify`, type `email_change`). Sign-in on another
  device = email code (`otp` with `create_user: false`, then `verify`, type `email`). No passwords, no links:
  the email templates show only the code.
- All data points at `auth.users.id`, which does not change on linking, so boards, membership and drawings stay.
- **"Confirm email" must be on** in every environment. With it off, linking an email sent no code at all (0 of 3 runs), so the email was not proven to belong to the guest. That the email was then set at once was not checked in this spike (see ATTEMPTS.md).
  so a guest could claim an address that is not theirs (found in this spike, see ATTEMPTS.md).

## Measured (spike S6, 2026-12-18, separate local stack in `spikes/s6`, Mailpit for the emails)
`evals/guest1_s6.mjs`, 5 runs:

| Check | Result |
|---|---|
| Wrong code refused | 5 of 5 |
| Same user id after linking the email | 5 of 5 |
| No longer a guest (`is_anonymous` false) | 5 of 5 |
| Guest's board still readable after linking (RLS by `auth.uid()`) | 5 of 5 |
| Sign out, sign in again with only the email code: same id, board there | 5 of 5 |
| Another guest cannot see the board (ACCESS) | 5 of 5 |
| A second guest tries to link the same email | Refused with `email_exists`; first account keeps its board (5 of 5) |

**GUEST-1 passes for the email-code method.** Google and Apple linking were not tested (Apple needs the paid account).
Evidence: `docs/evidence/phase-1/s6-guest1-*.json`. The first file (0 of 3) is the run before the fix.

## Open points for Phase 3
- **GUEST-2 is not solved, only safe.** A guest who uses an email that already has an account gets `email_exists`.
  Nothing is lost, but that guest's own boards stay on the guest id. Phase 3 needs a clear path: sign in to the
  existing account, then move the guest's boards to it with a server function (inside one transaction).
- Abandoned guests: anonymous users pile up. Decide a clean-up rule (for example, no boards and unused for 30 days).
- Rate limits for anonymous sign-ins and code emails are set on the server (`config.jsonc`); tune them in Phase 3.
- Code guessing: codes live 3600 s and verify is limited per IP, but no per-code attempt limit was seen. Shorten `otp_expiry` (for example 600 s) and check attempt limits in Phase 3.
- Only the `magic_link` and `email_change` templates were made code-only. Make every email template code-only (signup, recovery, reauthentication) in Phase 3.
- Real email sending needs an SMTP provider before Gate C (the built-in one is for tests only).
- On the hosted project, anonymous sign-ins are still off. Turning them on is a project setting change for Phase 3.
