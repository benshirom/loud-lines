// Log page: the audit log, newest first, 50 at a time. Read only: the log cannot be changed by anyone.
// Owns nothing but the view. Used by pages/index.ts.

import { call, type AuditRow } from "../api";
import { t, when } from "../i18n";
import { h, statusLine, table } from "../ui";
import type { Page } from "./index";

export const auditPage: Page = { key: "audit", title: "nav_audit", render };

/** Draws the first page of the log and an "older" button that adds the next one. */
async function render(root: HTMLElement) {
  const status = statusLine();
  const list = h("div");
  let oldest: number | null = null;
  const more = h("button", { type: "button", class: "quiet", onclick: () => void load() }, t("older"));
  root.append(status.el, list, more);

  async function load() {
    status.busy();
    try {
      const rows = await call<AuditRow[]>("admin_list_audit", { p_before_id: oldest, p_limit: 50 });
      status.clear();
      if (rows.length > 0) oldest = rows[rows.length - 1].id;
      more.hidden = rows.length < 50;
      list.append(rows.length === 0 && oldest === null ? h("p", {}, t("none")) : auditTable(rows));
    } catch (e) {
      status.fail(e);
    }
  }
  await load();
}

/** One page of audit rows. */
function auditTable(rows: AuditRow[]) {
  return table<AuditRow>([
    { title: t("col_date"), cell: (r) => when(r.at) },
    { title: t("col_admin"), cell: (r) => r.admin_id.slice(0, 8), className: "mono" },
    { title: t("col_action"), cell: (r) => r.action },
    { title: t("col_target"), cell: (r) => (r.target_kind ? `${r.target_kind} ${r.target_id ?? ""}` : "–"), className: "mono" },
    { title: t("col_reason"), cell: (r) => r.reason ?? "–" },
    { title: t("col_details"), cell: (r) => (Object.keys(r.details ?? {}).length ? JSON.stringify(r.details) : "–"), className: "mono" },
  ], rows);
}
