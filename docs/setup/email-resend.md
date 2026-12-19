# Email for sign-in codes (Resend)

Replaces the SETUP.md from the cloud session, which never reached this repo.
Sender: `codes@mail.atom-projects.com` through Resend SMTP. Hosted settings: `supabase/hosted/supabase/config.jsonc`.

## Ben (once)
1. resend.com -> Domains: `mail.atom-projects.com` must show **Verified**. If not, check the DNS records in Porkbun.
2. resend.com -> API Keys -> Create API key. Name `loud-lines-smtp`, Permission **Sending access**,
   Domain `mail.atom-projects.com`. Copy the key (shown once).
3. On the PC run `notepad C:\dev\secrets\resend-smtp-key.txt`, paste the key, save, close.
   Never paste it in chat.

## Claude (after the key file exists)
1. `powershell -File evals\email_smtp.ps1` : shows `config diff` for the hosted project, changes nothing.
2. With Ben's OK: `powershell -File evals\email_smtp.ps1 -Push`, then a real sign-in with an email code to Ben's address.

## Rollback
Remove the `smtp` and `template` blocks from the hosted config and push again: the project goes back to the built-in sender.
