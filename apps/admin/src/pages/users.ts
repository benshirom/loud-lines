// Users page: search, one user's details (account, plan, boards, devices; never drawings), and the actions
// block / unblock (with the sign-in ban), change plan, and delete on request. Every action asks for a reason.
// Used by pages/index.ts. The server checks and logs everything (decision 0016).

import { call, edge, type UserDetail, type UserRow } from "../api";
import { t, when } from "../i18n";
import { askReason, field, h, select, statusLine, table } from "../ui";
import type { Page } from "./index";

export const usersPage: Page = { key: "users", title: "nav_users", render };

/** Draws the search form and the results; picking a row opens the details below. */
function render(root: HTMLElement) {
  const status = statusLine();
  const query = h("input", { type: "search", name: "q", maxlength: 100 });
  const results = h("div");
  const detail = h("div");

  async function search() {
    status.busy();
    try {
      const rows = await call<UserRow[]>("admin_search_users", { p_query: query.value.trim(), p_limit: 100 });
      status.clear();
      results.replaceChildren(rows.length === 0 ? h("p", {}, t("no_results")) : usersTable(rows, (row) => void openUser(row.user_id)));
    } catch (e) {
      status.fail(e);
    }
  }

  async function openUser(id: string) {
    status.busy();
    try {
      const user = await call<UserDetail>("admin_user_detail", { p_user_id: id });
      status.clear();
      detail.replaceChildren(userPanel(user, () => openUser(id), () => { detail.replaceChildren(); void search(); }));
      detail.scrollIntoView({ block: "start" });
    } catch (e) {
      status.fail(e);
    }
  }

  const form = h("form", { class: "row" }, field(t("users_search"), query), h("button", { type: "submit" }, t("search")));
  form.addEventListener("submit", (e) => { e.preventDefault(); void search(); });
  root.append(form, status.el, results, detail);
  query.focus();
  // "Open user" on the Support page hands over an id.
  const handed = sessionStorage.getItem("ll-admin-open-user");
  if (handed) {
    sessionStorage.removeItem("ll-admin-open-user");
    query.value = handed;
    void openUser(handed);
  }
}

/** The results table. */
function usersTable(rows: UserRow[], onPick: (row: UserRow) => void) {
  return table<UserRow>([
    { title: t("col_name"), cell: (r) => r.display_name ?? "–" },
    { title: t("col_email"), cell: (r) => r.email ?? "–" },
    { title: t("col_kind"), cell: (r) => h("span", {}, r.is_anonymous ? t("guest") : t("account"), r.blocked ? h("span", { class: "sign red" }, t("blocked")) : null) },
    { title: t("col_plan"), cell: (r) => planText(r.plan_id, r.plan_kind, r.plan_ends_at), className: "num" },
    { title: t("col_boards"), cell: (r) => `${r.boards_owned} / ${r.boards_joined}`, className: "num" },
    { title: t("col_created"), cell: (r) => when(r.created_at) },
    { title: t("col_last_seen"), cell: (r) => when(r.last_sign_in_at) },
  ], rows, onPick);
}

/** "2" or "3 · gift until <date>". */
function planText(plan: number, kind: string | null, ends: string | null) {
  if (!kind || kind === "set") return String(plan);
  return `${plan} · ${kind === "gift" ? t("kind_gift") : t("kind_trial")} → ${when(ends)}`;
}

/** One user's details and action buttons. reload draws it again after a change; gone runs after a delete. */
function userPanel(u: UserDetail, reload: () => void, gone: () => void) {
  const status = statusLine();

  /** Runs one action, shows the result, and redraws on success. */
  async function act(run: () => Promise<unknown>) {
    status.busy();
    try {
      await run();
      status.ok();
      reload();
    } catch (e) {
      status.fail(e);
    }
  }

  const blockButton = u.block
    ? h("button", { type: "button", class: "quiet", onclick: async () => {
        const answer = await askReason(t("unblock_user"));
        if (answer) await act(() => edge({ action: "unban_user", user_id: u.user_id, reason: answer.reason }));
      } }, t("unblock_user"))
    : h("button", { type: "button", class: "danger", onclick: async () => {
        const answer = await askReason(t("block_user"), [], t("block_user"), true);
        if (answer) await act(() => edge({ action: "ban_user", user_id: u.user_id, reason: answer.reason }));
      } }, t("block_user"));

  const planButton = h("button", { type: "button", class: "quiet", onclick: async () => {
    const plan = select("plan", [["1", "1"], ["2", "2"], ["3", "3"]], String(u.plan.plan_id));
    const kind = select("kind", [["set", t("kind_set")], ["gift", t("kind_gift")], ["trial", t("kind_trial")]], u.plan.kind ?? "set");
    const ends = h("input", { type: "date", name: "ends" });
    const answer = await askReason(t("set_plan"), [field(t("col_plan"), plan), field(t("plan_kind"), kind), field(t("ends_at"), ends)]);
    if (!answer) return;
    const endsAt = ends.value && kind.value !== "set" ? new Date(`${ends.value}T23:59:00`).toISOString() : null;
    await act(() => call("admin_set_plan", {
      p_user_id: u.user_id, p_plan_id: Number(plan.value), p_kind: kind.value, p_ends_at: endsAt, p_reason: answer.reason,
    }));
  } }, t("set_plan"));

  const deleteButton = h("button", { type: "button", class: "danger", disabled: u.is_anonymous, title: u.is_anonymous ? t("guest_no_delete") : null,
    onclick: async () => {
      const email = h("input", { type: "email", name: "confirm_email", autocomplete: "off" });
      const answer = await askReason(t("delete_user"), [h("p", { class: "sign red" }, t("delete_warning")), field(t("confirm_email"), email)], t("delete_user"), true);
      if (!answer) return;
      status.busy();
      try {
        await call("admin_delete_user", { p_user_id: u.user_id, p_confirm_email: email.value.trim(), p_reason: answer.reason });
        status.ok();
        gone();
      } catch (e) {
        status.fail(e);
      }
    } }, t("delete_user"));

  return h("div", { class: "panel" },
    h("h2", {}, u.display_name ?? "–", " ", u.block ? h("span", { class: "sign red" }, t("blocked")) : null),
    h("p", { class: "mono" }, u.user_id),
    h("p", {}, `${t("col_email")}: ${u.email ?? "–"} · ${u.is_anonymous ? t("guest") : t("account")} · ${t("col_created")}: ${when(u.created_at)} · ${t("col_last_seen")}: ${when(u.last_sign_in_at)}`),
    h("p", {}, `${t("col_plan")}: ${planText(u.plan.plan_id, u.plan.kind, u.plan.ends_at)} · ${t("open_tickets")}: ${u.open_tickets} · ${t("reports_against")}: ${u.reports_against}`),
    u.block ? h("p", {}, `${t("blocked")}: ${when(u.block.blocked_at)} · ${u.block.reason}`) : null,
    h("div", { class: "row" }, blockButton, planButton, deleteButton),
    status.el,
    h("h3", {}, t("user_boards")),
    u.boards.length === 0 ? h("p", {}, t("none")) : table([
      { title: t("col_name"), cell: (b: UserDetail["boards"][number]) => h("span", {}, b.name, b.blocked ? h("span", { class: "sign red" }, t("blocked")) : null, !b.writable || u.block ? h("span", { class: "sign" }, t("view_only")) : null) },
      { title: t("col_kind"), cell: (b) => `${b.kind} · ${b.role === "owner" ? t("owner") : t("member")}` },
      { title: t("members"), cell: (b) => b.members, className: "num" },
      { title: t("col_joined"), cell: (b) => when(b.joined_at) },
    ], u.boards),
    h("h3", {}, t("user_devices")),
    u.devices.length === 0 ? h("p", {}, t("none")) : table([
      { title: t("col_kind"), cell: (d: UserDetail["devices"][number]) => d.platform },
      { title: t("widgets"), cell: (d) => d.widget_boards, className: "num" },
      { title: t("col_last_seen"), cell: (d) => when(d.updated_at) },
    ], u.devices),
  );
}
