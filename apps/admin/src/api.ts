// The site's only way to the server: the Supabase client, admin database functions and the admin Edge Function.
// Owns the client (public URL and public key only), error codes and the typed call helpers. Used by every page.
// All checks happen on the server (decision 0016); nothing here grants anything.

import { createClient } from "@supabase/supabase-js";

const url = import.meta.env.VITE_SUPABASE_URL as string | undefined;
const key = import.meta.env.VITE_SUPABASE_KEY as string | undefined;
if (!url || !key) throw new Error("VITE_SUPABASE_URL and VITE_SUPABASE_KEY must be set (see .env.example)");

export const supabase = createClient(url, key, {
  auth: { persistSession: true, storageKey: "ll-admin-session", detectSessionInUrl: false },
});

/** A refusal or failure from the server, with its short code (for example "not_admin"). */
export class AdminError extends Error {
  constructor(public code: string) {
    super(code);
  }
}

/** The short code of a database or function error message: the message itself when it is one word. */
export function codeOf(message: string | undefined | null): string {
  const text = (message ?? "").trim();
  if (/^[a-z_]{2,60}$/.test(text)) return text;
  if (/fetch|network|Failed to send/i.test(text)) return "network";
  return text || "unknown";
}

/** Calls an admin (or any) database function and returns its data, or throws AdminError. */
export async function call<T>(name: string, args: Record<string, unknown> = {}): Promise<T> {
  const { data, error } = await supabase.rpc(name, args);
  if (error) throw new AdminError(codeOf(error.message));
  return data as T;
}

/** Calls the admin Edge Function (ban, unban, open board) and returns its answer, or throws AdminError. */
export async function edge<T>(body: Record<string, unknown>): Promise<T> {
  const { data, error } = await supabase.functions.invoke("admin", { body });
  if (error) {
    // The function answers {error: code}; read it from the response when there is one.
    const response = (error as { context?: Response }).context;
    let code = codeOf(error.message);
    if (response && typeof response.json === "function") {
      try {
        const parsed = await response.json();
        if (parsed?.error) code = codeOf(parsed.error);
      } catch {
        // Not JSON: keep the general code.
      }
    }
    throw new AdminError(code);
  }
  return data as T;
}

// Shapes of what the admin functions return (see supabase/migrations/20261220110000_admin_actions.sql).

export type UserRow = {
  user_id: string;
  display_name: string | null;
  email: string | null;
  is_anonymous: boolean;
  created_at: string;
  last_sign_in_at: string | null;
  plan_id: number;
  plan_kind: string | null;
  plan_ends_at: string | null;
  blocked: boolean;
  boards_owned: number;
  boards_joined: number;
};

export type UserDetail = {
  user_id: string;
  display_name: string | null;
  email: string | null;
  is_anonymous: boolean;
  created_at: string;
  last_sign_in_at: string | null;
  plan: { plan_id: number; kind: string | null; ends_at: string | null; stored_plan_id: number | null };
  block: { blocked_at: string; blocked_by: string; reason: string } | null;
  boards: {
    board_id: string; name: string; kind: string; role: string; joined_at: string;
    members: number; writable: boolean; blocked: boolean;
  }[];
  devices: { platform: string; updated_at: string; widget_boards: number }[];
  open_tickets: number;
  reports_against: number;
};

export type PlanRow = {
  plan_id: number;
  name: string;
  max_boards_total: number;
  users: number;
  kinds: { kind: string; max_boards: number; max_members: number }[];
};

export type ReportRow = {
  report_id: string; created_at: string; status: string; note: string | null; admin_note: string | null;
  board_id: string; board_name: string; board_blocked: boolean; page_number: number | null;
  reporter_id: string | null; reporter_name: string | null; reported_user_id: string | null; reported_name: string | null;
};

export type TicketRow = {
  ticket_id: string; created_at: string; status: string; body: string; device_info: Record<string, unknown>;
  admin_note: string | null; user_id: string | null; display_name: string | null; email: string | null;
};

export type AuditRow = {
  id: number; at: string; admin_id: string; action: string; target_kind: string | null; target_id: string | null;
  reason: string | null; details: Record<string, unknown>;
};

export type OpenedBoard = {
  board: { board_id: string; name: string; kind: string };
  pages: { number: number; created_at: string; cleared_at: string | null; op_count: number }[];
  page: { number: number; created_at: string; cleared_at: string | null };
  operations: { id: string; page_seq: number; kind: string; author_id: string | null; payload: Record<string, unknown>; created_at: string }[];
  photos: Record<string, string>;
};
