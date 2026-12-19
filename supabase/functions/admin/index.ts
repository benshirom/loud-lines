// Edge Function "admin": the admin actions that need the service role (decision 0016).
// Owns: banning and unbanning sign-in together with the account block, and short-lived photo links for a board
// opened under the report-or-consent rule. Every action first runs an admin_* database function with the
// caller's own token, so the admin check (two-step admin) and the audit row happen in the database. Used by the admin site.

import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";

const BUCKET = "board-files";
const PHOTO_URL_SECONDS = 10 * 60;
// Auth has no "forever"; 100 years is the same for us. "none" lifts a ban.
const BAN_FOREVER = "876000h";
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

type Request = {
  action?: string;
  user_id?: string;
  board_id?: string;
  page_number?: number | null;
  reason?: string;
};

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return reply(204, null);
  if (request.method !== "POST") return reply(405, { error: "post_only" });
  const auth = request.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return reply(401, { error: "not_signed_in" });
  let body: Request;
  try {
    body = await request.json();
  } catch {
    return reply(400, { error: "bad_json" });
  }
  if (typeof body !== "object" || body === null) return reply(400, { error: "bad_request" });
  const reason = typeof body.reason === "string" ? body.reason.trim().slice(0, 500) : "";
  if (!reason) return reply(400, { error: "reason_needed" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { authorization: auth } },
    auth: { persistSession: false },
  });
  const asServer = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

  switch (body.action) {
    case "ban_user":
      if (!UUID.test(body.user_id ?? "")) return reply(400, { error: "bad_user_id" });
      return await setBan(asCaller, asServer, body.user_id!, reason, true);
    case "unban_user":
      if (!UUID.test(body.user_id ?? "")) return reply(400, { error: "bad_user_id" });
      return await setBan(asCaller, asServer, body.user_id!, reason, false);
    case "open_board":
      if (!UUID.test(body.board_id ?? "")) return reply(400, { error: "bad_board_id" });
      if (body.page_number != null && !Number.isInteger(body.page_number)) return reply(400, { error: "bad_page" });
      return await openBoard(asCaller, asServer, body.board_id!, body.page_number ?? null, reason);
    default:
      return reply(400, { error: "unknown_action" });
  }
});

/**
 * Blocks (or unblocks) the account in the database as the caller, then bans (or lifts the ban on) sign-in.
 * "already_blocked" / "not_blocked" repair the sign-in ban after admin_record_ban_sync checks and logs it.
 */
async function setBan(asCaller: SupabaseClient, asServer: SupabaseClient, user: string, reason: string, ban: boolean) {
  const fn = ban ? "admin_block_user" : "admin_unblock_user";
  const repeat = ban ? "already_blocked" : "not_blocked";
  const { error } = await asCaller.rpc(fn, { p_user_id: user, p_reason: reason });
  if (error && error.message !== repeat) return dbError(error);
  if (error) {
    // A repeat only repairs the sign-in ban: checked and logged in the database first (review m1).
    const { error: syncError } = await asCaller.rpc("admin_record_ban_sync", { p_user_id: user, p_ban: ban, p_reason: reason });
    if (syncError) return dbError(syncError);
  }

  const { error: authError } = await asServer.auth.admin.updateUserById(user, {
    ban_duration: ban ? BAN_FOREVER : "none",
  });
  if (authError) {
    console.error(`${fn}: sign-in ban not changed: ${authError.message}`);
    return reply(502, { error: "sign_in_not_changed", blocked_in_database: ban });
  }
  return reply(200, { blocked: ban, repeated: error !== null });
}

/** Opens the board as the caller (rule and audit in the database), then signs links for the page's photos. */
async function openBoard(
  asCaller: SupabaseClient,
  asServer: SupabaseClient,
  board: string,
  pageNumber: number | null,
  reason: string,
) {
  const { data, error } = await asCaller.rpc("admin_open_board", {
    p_board_id: board,
    p_page_number: pageNumber,
    p_reason: reason,
  });
  if (error) return dbError(error);

  const operations = (data?.operations ?? []) as { kind: string; payload: { path?: unknown } }[];
  // Only files inside this board's folder; the database refuses others, this is a second check.
  const paths = [...new Set(operations
    .filter((o) => o.kind === "photo" && typeof o.payload?.path === "string")
    .map((o) => o.payload.path as string)
    .filter((p) => p.startsWith(`${board}/`) && !p.includes("..")))];

  const photos: Record<string, string> = {};
  if (paths.length > 0) {
    const { data: signed, error: signError } = await asServer.storage.from(BUCKET)
      .createSignedUrls(paths, PHOTO_URL_SECONDS);
    if (signError) {
      console.error(`photo links failed: ${signError.message}`);
    } else {
      for (const s of signed ?? []) if (s.path && s.signedUrl) photos[s.path] = publicUrl(s.signedUrl);
    }
  }
  return reply(200, { ...data, photos });
}

/**
 * The signed link as the site must call it. Locally the function sees the stack by its inside name (kong), so the
 * eval sets PUBLIC_SUPABASE_URL to the outside address (same helper as board-image). On hosted it is not set.
 */
function publicUrl(signed: string): string {
  const outside = Deno.env.get("PUBLIC_SUPABASE_URL");
  if (!outside) return signed;
  const inside = new URL(signed);
  return new URL(inside.pathname + inside.search, outside).toString();
}

/** Turns a database error into an answer: not an admin is 403, unknown things 404, the rest 400. */
function dbError(error: { code?: string; message: string }) {
  const status = error.code === "42501" ? 403 : error.code === "P0002" ? 404 : 400;
  return reply(status, { error: error.message });
}

/** A JSON answer. The site runs on its own origin, so it gets CORS headers. */
function reply(status: number, body: unknown) {
  return new Response(body === null ? null : JSON.stringify(body), {
    status,
    headers: {
      "content-type": "application/json",
      "access-control-allow-origin": "*",
      "access-control-allow-headers": "authorization, apikey, content-type, x-client-info",
      "access-control-allow-methods": "POST, OPTIONS",
    },
  });
}
