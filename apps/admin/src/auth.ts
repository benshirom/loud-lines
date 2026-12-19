// Admin sign-in: an email code first, then an authenticator code (TOTP), so the session is two-step (aal2).
// Owns the sign-in screens and the first-time authenticator setup. Used by main.ts before any page is shown.
// The server refuses every admin action without both steps (private.is_admin); this screen only guides the way.

import { call, supabase } from "./api";
import { t } from "./i18n";
import { field, h, statusLine } from "./ui";

/** Resolves when the browser holds a two-step admin session; shows the needed sign-in screens until then. */
export async function ensureAdmin(root: HTMLElement): Promise<void> {
  for (;;) {
    const { data } = await supabase.auth.getSession();
    if (!data.session) {
      await emailStep(root);
      continue;
    }
    const who = await call<{ is_admin_user: boolean; aal: string }>("admin_whoami").catch(() => null);
    if (!who?.is_admin_user) {
      await supabase.auth.signOut();
      await emailStep(root, t("not_admin"));
      continue;
    }
    const level = await supabase.auth.mfa.getAuthenticatorAssuranceLevel();
    if (level.data?.currentLevel === "aal2") return;
    await secondStep(root);
  }
}

/** Email, then the emailed code. Resolves when signed in with the first step. */
function emailStep(root: HTMLElement, notice?: string): Promise<void> {
  return new Promise((resolve) => {
    const status = statusLine();
    if (notice) status.fail(new Error(notice));
    const email = h("input", { type: "email", name: "email", autocomplete: "username", required: true });
    const code = h("input", { inputmode: "numeric", autocomplete: "one-time-code", maxlength: 10, required: true });
    const codeBox = h("div", { hidden: true }, field(t("email_code"), code), h("button", { type: "submit" }, t("next")));
    const sendButton = h("button", { type: "submit" }, t("send_code"));
    let sent = false;

    const form = h("form", { class: "narrow", novalidate: true }, h("h2", {}, t("signin_title")), field(t("email"), email), sendButton, codeBox, status.el);
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      status.busy();
      if (!sent) {
        // Only existing accounts get a code: admins are made by Ben's script, never signed up here.
        const { error } = await supabase.auth.signInWithOtp({ email: email.value.trim(), options: { shouldCreateUser: false } });
        if (error) return status.fail(error);
        sent = true;
        sendButton.hidden = true;
        email.readOnly = true;
        codeBox.hidden = false;
        status.ok(t("code_sent"));
        code.focus();
        return;
      }
      const { error } = await supabase.auth.verifyOtp({ email: email.value.trim(), token: code.value.trim(), type: "email" });
      if (error) return status.fail(error);
      resolve();
    });
    root.replaceChildren(form);
    email.focus();
  });
}

/** The authenticator step: set up an authenticator the first time, then verify a code. */
async function secondStep(root: HTMLElement): Promise<void> {
  const factors = await supabase.auth.mfa.listFactors();
  const all = factors.data?.all ?? [];
  // Half-finished setups from earlier visits would block a new one.
  for (const f of all.filter((f) => f.factor_type === "totp" && f.status === "unverified")) {
    await supabase.auth.mfa.unenroll({ factorId: f.id });
  }
  const verified = all.find((f) => f.factor_type === "totp" && f.status === "verified");
  if (verified) return codeStep(root, verified.id, null);

  const enrolled = await supabase.auth.mfa.enroll({ factorType: "totp", friendlyName: `admin-${new Date().toISOString().slice(0, 10)}` });
  if (enrolled.error) throw enrolled.error;
  return codeStep(root, enrolled.data.id, { qr: enrolled.data.totp.qr_code, secret: enrolled.data.totp.secret });
}

/** Asks for a 6-digit authenticator code; with setup, shows the QR code and the key first. */
function codeStep(root: HTMLElement, factorId: string, setup: { qr: string; secret: string } | null): Promise<void> {
  return new Promise((resolve) => {
    const status = statusLine();
    const code = h("input", { inputmode: "numeric", autocomplete: "one-time-code", maxlength: 6, required: true });
    const parts: HTMLElement[] = [h("h2", {}, setup ? t("enroll_title") : t("step_two_title"))];
    if (setup) {
      parts.push(h("p", {}, t("enroll_help")));
      // The QR code comes from Supabase Auth as an SVG data URL.
      parts.push(h("img", { class: "qr", src: setup.qr, alt: t("enroll_title") }));
      parts.push(h("p", {}, t("enroll_secret"), " ", h("span", { class: "mono" }, setup.secret)));
    }
    const form = h("form", { class: "narrow", novalidate: true }, ...parts, field(t("app_code"), code),
      h("div", { class: "row" },
        h("button", { type: "submit" }, t("next")),
        h("button", { type: "button", class: "quiet", onclick: async () => { await supabase.auth.signOut(); location.reload(); } }, t("sign_out"))),
      status.el);
    form.addEventListener("submit", async (e) => {
      e.preventDefault();
      status.busy();
      const { error } = await supabase.auth.mfa.challengeAndVerify({ factorId, code: code.value.trim() });
      if (error) return status.fail(error);
      resolve();
    });
    root.replaceChildren(form);
    code.focus();
  });
}
