// Edge Function "board-image": a device reports a new widget image of a board (decision 0015).
// Owns the push step of the widget update path: store via set_board_image with the caller's own token,
// then push a signed image URL to the devices that show this board in a widget. Called by the app.

import { createClient, type SupabaseClient } from "jsr:@supabase/supabase-js@2";
import { sendPush, serviceAccount } from "./fcm.ts";

const BUCKET = "board-files";
const URL_SECONDS = 6 * 60 * 60;

type Report = { board_id: string; page_id: string; page_seq: number; path: string; device_id?: string | null };
type Decision = { status: "kept" | "same" | "older"; push: boolean; retry_after: number | null };

Deno.serve(async (request) => {
  if (request.method !== "POST") return reply(405, { error: "post_only" });
  const auth = request.headers.get("authorization");
  if (!auth?.startsWith("Bearer ")) return reply(401, { error: "not_signed_in" });
  let report: Report;
  try {
    report = await request.json();
  } catch {
    return reply(400, { error: "bad_json" });
  }
  if (!validReport(report)) return reply(400, { error: "bad_report" });

  const url = Deno.env.get("SUPABASE_URL")!;
  const asCaller = createClient(url, Deno.env.get("SUPABASE_ANON_KEY")!, {
    global: { headers: { authorization: auth } },
    auth: { persistSession: false },
  });
  const asServer = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

  const before = await storedPath(asServer, report.board_id);
  const { data, error } = await asCaller.rpc("set_board_image", {
    p_board_id: report.board_id,
    p_page_id: report.page_id,
    p_page_seq: report.page_seq,
    p_path: report.path,
  });
  if (error) return reply(error.code === "42501" ? 403 : 400, { error: error.message });
  const decision = data as Decision;

  await removeReplaced(asServer, decision, before, report.path);
  if (!decision.push) return reply(200, { ...decision, sent: 0, gone: 0, failed: 0 });
  try {
    return reply(200, { ...decision, ...(await pushToWidgets(asServer, report)) });
  } catch (e) {
    // The database already marked this image pushed: release it, so the app's retry pushes it again (review M1).
    const { data: image } = await asServer.from("board_images").select("page_number, page_seq")
      .eq("board_id", report.board_id).eq("page_id", report.page_id).eq("page_seq", report.page_seq).maybeSingle();
    // Only this report's image: a newer one that arrived meanwhile keeps its own push.
    if (image) {
      await asServer.rpc("release_board_push", {
        p_board_id: report.board_id,
        p_page_number: image.page_number,
        p_page_seq: image.page_seq,
      });
    }
    console.error("push failed", e instanceof Error ? e.message : String(e));
    return reply(502, { error: "push_failed" });
  }
});

/** True when the report has the right shape (the database checks the meaning). */
function validReport(r: Report): boolean {
  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
  return typeof r === "object" && r !== null && uuid.test(r.board_id) && uuid.test(r.page_id) &&
    Number.isInteger(r.page_seq) && r.page_seq >= 0 && typeof r.path === "string" && r.path.length < 200 &&
    (r.device_id == null || uuid.test(r.device_id));
}

/** The image file stored for the board before this report, if any. */
async function storedPath(asServer: SupabaseClient, board: string): Promise<string | null> {
  const { data } = await asServer.from("board_images").select("path").eq("board_id", board).maybeSingle();
  return data?.path ?? null;
}

/** Removes the file this report replaced, or the caller's own file when it came too late (older). */
async function removeReplaced(asServer: SupabaseClient, d: Decision, before: string | null, mine: string) {
  // File names are exact per image (page number and seq), so "before" is never the newest after a "kept".
  let old: string | null = null;
  if (d.status === "kept" && before && before !== mine) old = before;
  if (d.status === "older") old = mine;
  if (!old) return;
  const { error } = await asServer.storage.from(BUCKET).remove([old]);
  if (error) console.error(`remove ${old} failed: ${error.message}`);
}

/** Sends the newest image to every device with a widget for the board, except the caller's own. */
async function pushToWidgets(asServer: SupabaseClient, report: Report) {
  const result = { sent: 0, gone: 0, failed: 0 };
  const account = serviceAccount();
  if (!account) {
    console.error("FCM_SERVICE_ACCOUNT is not set: no widget push");
    return result;
  }
  const { data: targets, error } = await asServer.rpc("widget_push_targets", {
    p_board_id: report.board_id,
    p_skip_device: report.device_id ?? null,
  });
  if (error) throw new Error(`push targets: ${error.message}`);
  const android = (targets as { device_id: string; token: string; platform: string }[])
    .filter((t) => t.platform === "android");
  if (android.length === 0) return result;

  const { data: image } = await asServer.from("board_images")
    .select("page_number, page_seq, path").eq("board_id", report.board_id).single();
  const { data: signed, error: signError } = await asServer.storage.from(BUCKET)
    .createSignedUrl(image!.path, URL_SECONDS);
  if (signError) throw new Error(`signed url: ${signError.message}`);
  const message = {
    board: report.board_id,
    number: String(image!.page_number),
    seq: String(image!.page_seq),
    url: publicUrl(signed.signedUrl),
    sentAt: String(Date.now()),
  };

  for (const target of android) {
    const outcome = await sendPush(account, target.token, message);
    result[outcome]++;
    if (outcome === "gone") await asServer.from("devices").delete().eq("id", target.device_id);
  }
  return result;
}

/** The signed URL on the address phones use (locally the function sees the stack's inside address). */
function publicUrl(signed: string): string {
  const outside = Deno.env.get("PUBLIC_SUPABASE_URL");
  if (!outside) return signed;
  const inside = new URL(signed);
  return new URL(inside.pathname + inside.search, outside).toString();
}

/** A JSON answer. */
function reply(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}
