// Support page: tickets from "contact support" in the app, with the device and app status, and closing them.
// Owns the ticket view. Used by pages/index.ts. "Open user" hands the user id to the Users page.

import { call, type TicketRow } from "../api";
import { t, when } from "../i18n";
import { askReason, field, h, select, statusLine, table } from "../ui";
import type { Page } from "./index";

export const supportPage: Page = { key: "support", title: "nav_support", render };

/** Draws the filter, the list and the picked ticket. */
async function render(root: HTMLElement) {
  const status = statusLine();
  const filter = select("status", [["open", t("status_open")], ["closed", t("status_closed")], ["", t("status_all")]], "open");
  const list = h("div");
  const detail = h("div");
  filter.addEventListener("change", () => void load());
  root.append(h("div", { class: "row" }, field(t("filter"), filter)), status.el, list, detail);

  async function load() {
    status.busy();
    detail.replaceChildren();
    try {
      const rows = await call<TicketRow[]>("admin_list_tickets", { p_status: filter.value || null, p_limit: 200 });
      status.clear();
      list.replaceChildren(rows.length === 0 ? h("p", {}, t("none")) : table<TicketRow>([
        { title: t("col_date"), cell: (r) => when(r.created_at) },
        { title: t("col_name"), cell: (r) => r.display_name ?? "–" },
        { title: t("col_email"), cell: (r) => r.email ?? "–" },
        { title: t("ticket_body"), cell: (r) => (r.body.length > 80 ? `${r.body.slice(0, 80)}…` : r.body) },
        { title: t("col_status"), cell: (r) => (r.status === "open" ? t("status_open") : t("status_closed")) },
      ], rows, (r) => { detail.replaceChildren(ticketPanel(r, load)); detail.scrollIntoView({ block: "start" }); }));
    } catch (e) {
      status.fail(e);
    }
  }
  await load();
}

/** One ticket: the message, the device lines, and the actions. */
function ticketPanel(r: TicketRow, reload: () => Promise<void>) {
  const status = statusLine();
  const device = Object.entries(r.device_info ?? {}).map(([k, v]) => h("li", {}, `${k}: ${typeof v === "string" ? v : JSON.stringify(v)}`));
  const actions = h("div", { class: "row" });
  if (r.user_id) {
    actions.append(h("button", { type: "button", class: "quiet", onclick: () => {
      sessionStorage.setItem("ll-admin-open-user", r.user_id!);
      location.hash = "#/users";
    } }, t("show_user")));
  }
  if (r.status === "open") {
    actions.append(h("button", { type: "button", onclick: async () => {
      const answer = await askReason(t("close_ticket"));
      if (!answer) return;
      status.busy();
      try {
        await call("admin_close_ticket", { p_ticket_id: r.ticket_id, p_note: answer.reason });
        status.ok();
        await reload();
      } catch (e) {
        status.fail(e);
      }
    } }, t("close_ticket")));
  }
  return h("div", { class: "panel" },
    h("h2", {}, r.display_name ?? "–"),
    h("p", {}, `${r.email ?? "–"} · ${when(r.created_at)}`),
    h("h3", {}, t("ticket_body")),
    h("p", { class: "pre" }, r.body),
    h("h3", {}, t("device")),
    device.length ? h("ul", {}, ...device) : h("p", {}, t("none")),
    r.admin_note ? h("p", { class: "muted" }, `${t("col_note")}: ${r.admin_note}`) : null,
    actions, status.el);
}
