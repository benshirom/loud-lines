// Admin site entry: sign-in first, then the header, the tabs and the page named in the address (#/users ...).
// Owns the layout and the page switch. Pages live in src/pages and are listed in src/pages/index.ts.

import { supabase } from "./api";
import { ensureAdmin } from "./auth";
import { currentLang, setLang, t } from "./i18n";
import { pages, type Page } from "./pages";
import { h } from "./ui";

const root = document.getElementById("app")!;

/** Draws the header and the page for the current address. */
async function show() {
  const key = location.hash.replace(/^#\//, "") || pages[0].key;
  const page: Page = pages.find((p) => p.key === key) ?? pages[0];
  const content = h("section", { "aria-labelledby": "page-title" });
  const header = h("header", { class: "top" },
    h("div", { class: "name" }, "Loud Lines ", h("span", {}, "·"), " admin"),
    h("nav", { "aria-label": "admin" },
      ...pages.map((p) => h("a", { href: `#/${p.key}`, "aria-current": p.key === page.key ? "page" : null }, t(p.title)))),
    h("div", {},
      h("button", { class: "quiet lang", type: "button", onclick: () => { setLang(currentLang() === "he" ? "en" : "he"); void show(); } }, t("switch_lang")),
      h("button", { class: "quiet", type: "button", onclick: async () => { await supabase.auth.signOut(); location.hash = ""; location.reload(); } }, t("sign_out"))),
  );
  root.replaceChildren(header, content);
  content.append(h("h1", { id: "page-title" }, t(page.title)));
  await page.render(content);
}

async function start() {
  await ensureAdmin(root);
  window.addEventListener("hashchange", () => void show());
  await show();
}

void start();
