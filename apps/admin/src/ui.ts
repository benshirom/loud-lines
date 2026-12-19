// Small DOM helpers for the admin site: element builder, tables, a status line and dialogs.
// Owns how screens are put together; text always goes in as text (never as HTML), so names cannot inject markup.
// Used by every page.

import { AdminError, codeOf } from "./api";
import { errorText, t } from "./i18n";

type Child = Node | string | number | null | undefined | false;
type Attrs = Record<string, string | number | boolean | EventListener | null | undefined>;

/** Makes an element: attributes starting with "on" become listeners; children may be text or nodes. */
export function h<K extends keyof HTMLElementTagNameMap>(tag: K, attrs: Attrs = {}, ...children: Child[]): HTMLElementTagNameMap[K] {
  const el = document.createElement(tag);
  for (const [name, value] of Object.entries(attrs)) {
    if (value === null || value === undefined || value === false) continue;
    if (name.startsWith("on") && typeof value === "function") {
      el.addEventListener(name.slice(2), value as EventListener);
    } else if (value === true) {
      el.setAttribute(name, "");
    } else {
      el.setAttribute(name, String(value));
    }
  }
  for (const child of children) {
    if (child === null || child === undefined || child === false) continue;
    el.append(child instanceof Node ? child : document.createTextNode(String(child)));
  }
  return el;
}

export type Column<T> = { title: string; cell: (row: T) => Child; className?: string };

/** A table of rows; onPick makes rows clickable and reachable by keyboard (Enter). */
export function table<T>(columns: Column<T>[], rows: T[], onPick?: (row: T) => void): HTMLTableElement {
  const head = h("thead", {}, h("tr", {}, ...columns.map((c) => h("th", { scope: "col" }, c.title))));
  const body = h("tbody");
  for (const row of rows) {
    const tr = h("tr", onPick ? { class: "pick", tabindex: 0 } : {}, ...columns.map((c) => h("td", { class: c.className }, c.cell(row))));
    if (onPick) {
      tr.addEventListener("click", () => onPick(row));
      tr.addEventListener("keydown", (e) => { if (e.key === "Enter") onPick(row); });
    }
    body.append(tr);
  }
  return h("table", {}, head, body);
}

/** A status line that shows progress, success or an error in words. */
export function statusLine() {
  const el = h("p", { class: "status", role: "status" });
  return {
    el,
    busy() { el.className = "status"; el.textContent = t("loading"); },
    ok(text = t("saved")) { el.className = "status"; el.textContent = text; },
    clear() { el.className = "status"; el.textContent = ""; },
    fail(error: unknown) {
      el.className = "status error";
      el.textContent = errorText(error instanceof AdminError ? error.code : codeOf(String((error as Error)?.message ?? error)));
    },
  };
}

/**
 * Opens a dialog with the given fields and a required reason. Resolves with the field values and reason,
 * or null when cancelled. extra may add fields; their values come back by name.
 */
export function askReason(title: string, extra: HTMLElement[] = [], confirmText = t("confirm"), danger = false): Promise<
  { reason: string; form: FormData } | null
> {
  return new Promise((resolve) => {
    const reason = h("textarea", { name: "reason", required: true, maxlength: 500, id: "dlg-reason" });
    const form = h("form", { method: "dialog" },
      h("h3", {}, title),
      ...extra,
      h("label", { for: "dlg-reason" }, t("reason")),
      reason,
      h("div", { class: "actions" },
        h("button", { type: "button", class: "quiet", value: "cancel" }, t("cancel")),
        h("button", { type: "submit", class: danger ? "danger" : "", value: "ok" }, confirmText)),
    );
    const dialog = h("dialog", {}, form);
    const done = (result: { reason: string; form: FormData } | null) => { dialog.close(); dialog.remove(); resolve(result); };
    form.querySelector("button[value=cancel]")!.addEventListener("click", () => done(null));
    form.addEventListener("submit", (e) => {
      e.preventDefault();
      const text = reason.value.trim();
      if (!text) { reason.focus(); return; }
      done({ reason: text, form: new FormData(form) });
    });
    dialog.addEventListener("cancel", () => done(null));
    document.body.append(dialog);
    dialog.showModal();
  });
}

/** A labelled field for a dialog or form. */
export function field(label: string, input: HTMLInputElement | HTMLSelectElement | HTMLTextAreaElement): HTMLElement {
  const id = input.id || `f-${Math.random().toString(36).slice(2, 9)}`;
  input.id = id;
  return h("div", {}, h("label", { for: id }, label), input);
}

/** A select with value/label options. */
export function select(name: string, options: [string, string][], value?: string): HTMLSelectElement {
  const el = h("select", { name });
  for (const [v, label] of options) el.append(h("option", { value: v, selected: v === value }, label));
  return el;
}
