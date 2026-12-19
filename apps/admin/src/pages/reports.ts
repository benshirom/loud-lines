// Reports page: reported boards, opening a reported board (only through the admin function, logged with a reason),
// blocking the board, and closing the report. Drawings are never drawn here: lines are counted, texts and photos shown.
// Used by pages/index.ts. The report-or-consent rule is checked on the server (admin_open_board).

import { call, edge, type OpenedBoard, type ReportRow } from "../api";
import { t, when } from "../i18n";
import { askReason, field, h, select, statusLine, table } from "../ui";
import type { Page } from "./index";

export const reportsPage: Page = { key: "reports", title: "nav_reports", render };

/** Draws the filter, the list and the panel for the picked report. */
async function render(root: HTMLElement) {
  const status = statusLine();
  const filter = select("status", [["open", t("status_open")], ["dismissed", t("status_dismissed")], ["actioned", t("status_actioned")], ["", t("status_all")]], "open");
  const list = h("div");
  const detail = h("div");
  filter.addEventListener("change", () => void load());
  root.append(h("div", { class: "row" }, field(t("filter"), filter)), status.el, list, detail);

  async function load() {
    status.busy();
    detail.replaceChildren();
    try {
      const rows = await call<ReportRow[]>("admin_list_reports", { p_status: filter.value || null, p_limit: 200 });
      status.clear();
      list.replaceChildren(rows.length === 0 ? h("p", {}, t("none")) : reportsTable(rows, (r) => {
        detail.replaceChildren(reportPanel(r, load));
        detail.scrollIntoView({ block: "start" });
      }));
    } catch (e) {
      status.fail(e);
    }
  }
  await load();
}

/** The status word for a report. */
function statusText(s: string) {
  return s === "open" ? t("status_open") : s === "dismissed" ? t("status_dismissed") : t("status_actioned");
}

/** The list of reports. */
function reportsTable(rows: ReportRow[], onPick: (r: ReportRow) => void) {
  return table<ReportRow>([
    { title: t("col_date"), cell: (r) => when(r.created_at) },
    { title: t("col_board"), cell: (r) => h("span", {}, r.board_name, r.board_blocked ? h("span", { class: "sign red" }, t("blocked")) : null) },
    { title: t("col_page"), cell: (r) => r.page_number ?? "–", className: "num" },
    { title: t("col_reporter"), cell: (r) => r.reporter_name ?? "–" },
    { title: t("col_reported"), cell: (r) => r.reported_name ?? "–" },
    { title: t("col_note"), cell: (r) => r.note ?? "–" },
    { title: t("col_status"), cell: (r) => statusText(r.status) },
  ], rows, onPick);
}

/** One report with its actions; reload redraws the list after a change. */
function reportPanel(r: ReportRow, reload: () => Promise<void>) {
  const status = statusLine();
  const board = h("div");

  /** Runs an action that needs a reason, then reloads the list. */
  async function act(title: string, run: (reason: string) => Promise<unknown>, danger = false) {
    const answer = await askReason(title, [], title, danger);
    if (!answer) return;
    status.busy();
    try {
      await run(answer.reason);
      status.ok();
      await reload();
    } catch (e) {
      status.fail(e);
    }
  }

  /** Opens one page of the board (null = the live page) through the admin function. */
  async function open(pageNumber: number | null) {
    const answer = await askReason(t("open_board"), [h("p", { class: "muted" }, t("open_board_rule"))]);
    if (!answer) return;
    status.busy();
    try {
      const opened = await edge<OpenedBoard>({ action: "open_board", board_id: r.board_id, page_number: pageNumber, reason: answer.reason });
      status.clear();
      board.replaceChildren(openedView(opened, open));
    } catch (e) {
      status.fail(e);
    }
  }

  const actions = h("div", { class: "row" },
    h("button", { type: "button", onclick: () => void open(r.page_number) }, t("open_board")),
    r.board_blocked
      ? h("button", { type: "button", class: "quiet", onclick: () => void act(t("unblock_board"), (reason) => call("admin_unblock_board", { p_board_id: r.board_id, p_reason: reason })) }, t("unblock_board"))
      : h("button", { type: "button", class: "danger", onclick: () => void act(t("block_board"), (reason) => call("admin_block_board", { p_board_id: r.board_id, p_reason: reason }), true) }, t("block_board")),
  );
  if (r.status === "open") {
    actions.append(
      h("button", { type: "button", class: "quiet", onclick: () => void act(t("close_dismissed"), (note) => call("admin_close_report", { p_report_id: r.report_id, p_outcome: "dismissed", p_note: note })) }, t("close_dismissed")),
      h("button", { type: "button", class: "quiet", onclick: () => void act(t("close_actioned"), (note) => call("admin_close_report", { p_report_id: r.report_id, p_outcome: "actioned", p_note: note })) }, t("close_actioned")),
    );
  }

  return h("div", { class: "panel" },
    h("h2", {}, r.board_name),
    h("p", {}, `${t("col_reporter")}: ${r.reporter_name ?? "–"} · ${t("col_reported")}: ${r.reported_name ?? "–"} · ${when(r.created_at)}`),
    r.note ? h("p", { class: "pre" }, r.note) : null,
    r.admin_note ? h("p", { class: "muted" }, `${t("col_note")}: ${r.admin_note}`) : null,
    actions, status.el, board);
}

/** What an opened page shows: the pages, then texts and photos; lines are only counted. */
function openedView(b: OpenedBoard, open: (page: number) => void) {
  const strokes = b.operations.filter((o) => o.kind === "stroke").length;
  const items = b.operations.filter((o) => o.kind === "text" || o.kind === "photo");
  return h("div", {},
    h("h3", {}, `${t("col_page")} ${b.page.number}${b.page.cleared_at ? ` · ${t("cleared")} ${when(b.page.cleared_at)}` : ` · ${t("live_page")}`}`),
    h("p", {}, `${strokes} ${t("lines_count")}`),
    ...items.map((o) => {
      if (o.kind === "text") return h("p", { class: "pre panel" }, String(o.payload.text ?? ""));
      const link = b.photos[String(o.payload.path ?? "")];
      return link ? h("img", { class: "photo", src: link, alt: t("photo_of_page") }) : null;
    }),
    h("h3", {}, t("pages_list")),
    table([
      { title: t("col_page"), cell: (p: OpenedBoard["pages"][number]) => p.number, className: "num" },
      { title: t("col_created"), cell: (p) => when(p.created_at) },
      { title: t("cleared"), cell: (p) => when(p.cleared_at) },
      { title: t("sys_operations"), cell: (p) => p.op_count, className: "num" },
    ], b.pages, (p) => open(p.number)),
  );
}
