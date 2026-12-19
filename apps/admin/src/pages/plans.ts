// Plans page: each plan with its total cap, users and per-kind limits, and editing those limits.
// Owns the limits form. Used by pages/index.ts. The server checks values and logs the change.

import { call, type PlanRow } from "../api";
import { t } from "../i18n";
import { askReason, field, h, select, statusLine, table } from "../ui";
import type { Page } from "./index";

export const plansPage: Page = { key: "plans", title: "nav_plans", render };

const KINDS: [string, string][] = [["couple", "couple"], ["group", "group"], ["open", "open"]];

/** Loads the plans and draws one panel per plan. */
async function render(root: HTMLElement) {
  const status = statusLine();
  const list = h("div");
  root.append(h("p", { class: "muted" }, t("limits_note")), status.el, list);

  async function load() {
    status.busy();
    try {
      const plans = await call<PlanRow[]>("admin_list_plans");
      status.clear();
      list.replaceChildren(...plans.map((p) => planPanel(p, status, load)));
    } catch (e) {
      status.fail(e);
    }
  }
  await load();
}

/** One plan: its numbers and an edit button. */
function planPanel(p: PlanRow, status: ReturnType<typeof statusLine>, reload: () => Promise<void>) {
  return h("div", { class: "panel" },
    h("h2", {}, `${p.plan_id} · ${p.name}`),
    h("p", {}, `${t("total_cap")}: ${p.max_boards_total} · ${t("active_users")}: ${p.plan_id === 1 ? t("plan_default") : p.users}`),
    table([
      { title: t("board_kind"), cell: (k: PlanRow["kinds"][number]) => k.kind },
      { title: t("max_boards"), cell: (k) => k.max_boards, className: "num" },
      { title: t("max_members"), cell: (k) => k.max_members, className: "num" },
    ], p.kinds),
    h("button", { type: "button", class: "quiet", onclick: () => void editLimits(p, status, reload) }, t("edit_limits")),
  );
}

/** One editable row: kind, boards and members, with a remove button. */
function kindRow(kind = "couple", boards = 1, members = 2) {
  const row = h("div", { class: "row kind-row" },
    field(t("board_kind"), select("kind", KINDS, kind)),
    field(t("max_boards"), h("input", { type: "number", name: "max_boards", min: 0, max: 100, value: boards })),
    field(t("max_members"), h("input", { type: "number", name: "max_members", min: 2, max: 50, value: members })),
  );
  row.append(h("button", { type: "button", class: "quiet", onclick: () => row.remove() }, t("remove")));
  return row;
}

/** Opens the limits dialog and saves through admin_set_plan_limits. */
async function editLimits(p: PlanRow, status: ReturnType<typeof statusLine>, reload: () => Promise<void>) {
  const total = h("input", { type: "number", name: "total", min: 0, max: 100, value: p.max_boards_total });
  const rows = h("div", {}, ...p.kinds.map((k) => kindRow(k.kind, k.max_boards, k.max_members)));
  const add = h("button", { type: "button", class: "quiet", onclick: () => rows.append(kindRow()) }, t("add_kind"));
  const answer = await askReason(`${t("edit_limits")} · ${p.plan_id}`, [field(t("total_cap"), total), rows, add, h("p", { class: "muted" }, t("limits_note"))]);
  if (!answer) return;
  const kinds = [...rows.querySelectorAll<HTMLElement>(".kind-row")].map((r) => ({
    kind: r.querySelector<HTMLSelectElement>("select[name=kind]")!.value,
    max_boards: Number(r.querySelector<HTMLInputElement>("input[name=max_boards]")!.value),
    max_members: Number(r.querySelector<HTMLInputElement>("input[name=max_members]")!.value),
  }));
  status.busy();
  try {
    await call("admin_set_plan_limits", { p_plan_id: p.plan_id, p_max_boards_total: Number(total.value), p_kinds: kinds, p_reason: answer.reason });
    status.ok();
    await reload();
  } catch (e) {
    status.fail(e);
  }
}
