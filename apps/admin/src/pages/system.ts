// System page: people, boards, drawing per day, the realtime upper estimate against the quota, devices, open work,
// feature switches, minimum app versions and the comparison settings. Every change asks for a reason and is logged.
// Used by pages/index.ts. Numbers come from admin_system_stats (no personal data).

import { call } from "../api";
import { t } from "../i18n";
import { askReason, field, h, statusLine, table } from "../ui";
import type { Page } from "./index";

export const systemPage: Page = { key: "system", title: "nav_system", render };

type Stats = {
  users: { total: number; guests: number; new_7d: number; signed_in_7d: number; blocked: number };
  boards: { total: number; blocked: number; drawn_on_7d: number };
  drawing_by_day: { day: string; operations: number; people: number }[];
  realtime: { drawing_minutes_30d: number; messages_30d_upper: number; quota_month: number; share_of_quota: number | null; usd_above_quota_upper: number };
  devices: { android: number; ios: number; widget_boards: number };
  open: { reports: number; tickets: number };
  settings: Record<string, number>;
  feature_flags: { key: string; enabled: boolean; note: string | null }[];
  min_versions: Record<string, string>;
};

/** Loads the numbers and draws every block; changes reload the page. */
async function render(root: HTMLElement) {
  const status = statusLine();
  const body = h("div");
  root.append(status.el, body);

  async function load() {
    status.busy();
    try {
      const s = await call<Stats>("admin_system_stats");
      status.clear();
      body.replaceChildren(...blocks(s, status, load));
    } catch (e) {
      status.fail(e);
    }
  }
  await load();
}

/** A red bar for a share from 0 to 1. The width is set as a property, which the site's CSP allows (a style attribute is blocked). */
function bar(share: number) {
  const el = h("span", { class: "bar" });
  el.style.inlineSize = `${Math.round(share * 100)}%`;
  return el;
}

/** A row of big numbers with labels. */
function numbers(pairs: [string, number | string][]) {
  return h("div", { class: "numbers" }, ...pairs.map(([label, value]) => h("div", {}, h("strong", { class: "big" }, String(value)), h("span", {}, label))));
}

/** Runs a change that needs a reason, then reloads. */
async function change(title: string, extra: HTMLElement[], run: (reason: string) => Promise<unknown>, status: ReturnType<typeof statusLine>, reload: () => Promise<void>) {
  const answer = await askReason(title, extra);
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

/** All blocks of the page. */
function blocks(s: Stats, status: ReturnType<typeof statusLine>, reload: () => Promise<void>) {
  const fmt = (n: number) => n.toLocaleString();
  const top = Math.max(1, ...s.drawing_by_day.map((d) => d.operations));
  return [
    h("h2", {}, t("sys_people")),
    numbers([[t("sys_people"), fmt(s.users.total)], [t("sys_guests"), fmt(s.users.guests)], [t("sys_new_7d"), fmt(s.users.new_7d)],
      [t("sys_signed_in_7d"), fmt(s.users.signed_in_7d)], [t("blocked"), fmt(s.users.blocked)]]),
    h("h2", {}, t("sys_boards")),
    numbers([[t("sys_boards"), fmt(s.boards.total)], [t("sys_drawn_7d"), fmt(s.boards.drawn_on_7d)], [t("blocked"), fmt(s.boards.blocked)],
      [t("nav_reports"), fmt(s.open.reports)], [t("open_tickets"), fmt(s.open.tickets)]]),

    h("h2", {}, t("sys_drawing_by_day")),
    table([
      { title: t("col_date"), cell: (d: Stats["drawing_by_day"][number]) => d.day },
      { title: t("sys_operations"), cell: (d) => h("span", { class: "bar-cell" },
          bar(d.operations / top), h("span", { class: "num" }, fmt(d.operations))) },
      { title: t("sys_people_drawing"), cell: (d) => d.people, className: "num" },
    ], s.drawing_by_day),

    h("h2", {}, t("sys_realtime")),
    numbers([[t("sys_minutes"), fmt(s.realtime.drawing_minutes_30d)], [t("sys_messages_upper"), fmt(s.realtime.messages_30d_upper)],
      [t("sys_quota"), fmt(s.realtime.quota_month)],
      [t("sys_share"), s.realtime.share_of_quota === null ? "–" : `${Math.round(s.realtime.share_of_quota * 100)}%`],
      [t("sys_cost_upper"), `$${s.realtime.usd_above_quota_upper}`]]),
    h("p", { class: "muted" }, t("sys_estimate_note")),

    h("h2", {}, t("sys_devices")),
    numbers([["Android", s.devices.android], ["iOS", s.devices.ios], [t("widgets"), s.devices.widget_boards]]),

    h("h2", {}, t("sys_flags")),
    table([
      { title: t("col_name"), cell: (f: Stats["feature_flags"][number]) => h("span", {}, f.key, " ", h("span", { class: f.enabled ? "sign blue" : "sign" }, f.enabled ? t("sys_on") : t("sys_off"))) },
      { title: t("col_note"), cell: (f) => f.note ?? "–" },
      { title: "", cell: (f) => h("button", { type: "button", class: "quiet", onclick: () => void change(`${f.enabled ? t("sys_turn_off") : t("sys_turn_on")}: ${f.key}`, [],
          (reason) => call("admin_set_feature_flag", { p_key: f.key, p_enabled: !f.enabled, p_reason: reason }), status, reload) },
          f.enabled ? t("sys_turn_off") : t("sys_turn_on")) },
    ], s.feature_flags),

    h("h2", {}, t("sys_min_versions")),
    table([
      { title: t("col_kind"), cell: (p: [string, string]) => p[0] },
      { title: t("sys_min_versions"), cell: (p) => p[1], className: "num" },
      { title: "", cell: (p) => h("button", { type: "button", class: "quiet", onclick: () => {
          const input = h("input", { name: "version", value: p[1], pattern: "\\d{1,4}\\.\\d{1,4}\\.\\d{1,4}" });
          void change(`${t("sys_min_versions")}: ${p[0]}`, [field(t("version"), input)],
            (reason) => call("admin_set_min_version", { p_platform: p[0], p_version: input.value.trim(), p_reason: reason }), status, reload);
        } }, t("change")) },
    ], Object.entries(s.min_versions).sort()),

    h("h2", {}, t("sys_settings")),
    table([
      { title: t("col_name"), cell: (p: [string, number]) => p[0], className: "mono" },
      { title: t("new_value"), cell: (p) => fmt(p[1]), className: "num" },
      { title: "", cell: (p) => h("button", { type: "button", class: "quiet", onclick: () => {
          const input = h("input", { type: "number", name: "value", min: 0, step: "any", value: p[1] });
          void change(p[0], [field(t("new_value"), input)],
            (reason) => call("admin_set_setting", { p_key: p[0], p_value: Number(input.value), p_reason: reason }), status, reload);
        } }, t("change")) },
    ], Object.entries(s.settings).sort()),

    h("h2", {}, t("sys_errors")),
    h("p", {}, t("sys_errors_note")),
  ];
}
