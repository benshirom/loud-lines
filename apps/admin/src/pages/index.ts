// The list of admin pages, in tab order. Each page renders itself into the given section.
// Owns the Page type. Used by main.ts. Add a new page here and give it a nav_* text in i18n.ts.

import type { TextKey } from "../i18n";
import { auditPage } from "./audit";
import { plansPage } from "./plans";
import { reportsPage } from "./reports";
import { supportPage } from "./support";
import { systemPage } from "./system";
import { usersPage } from "./users";

export type Page = {
  key: string;
  title: TextKey;
  render: (root: HTMLElement) => void | Promise<void>;
};

export const pages: Page[] = [usersPage, plansPage, reportsPage, supportPage, systemPage, auditPage];
