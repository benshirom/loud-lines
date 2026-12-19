// Sends data-only Firebase Cloud Messaging pushes (HTTP v1) for the board-image function (decision 0015).
// Owns the Google OAuth token (signed with the service account key from the FCM_SERVICE_ACCOUNT secret).
// Used only by index.ts. FCM_OAUTH_URL and FCM_SEND_BASE exist so the local eval can use a fake FCM.

type ServiceAccount = { client_email: string; private_key: string; project_id: string; token_uri?: string };

/** What happened to one push. "gone" means FCM says the token no longer exists. */
export type PushResult = "sent" | "gone" | "failed";

let cachedToken: { value: string; until: number } | null = null;

/** Reads the service account from the secret, or null when push is not set up. */
export function serviceAccount(): ServiceAccount | null {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return null;
  const parsed = JSON.parse(raw) as ServiceAccount;
  if (!parsed.client_email || !parsed.private_key || !parsed.project_id) return null;
  return parsed;
}

/** Sends one data-only, normal-priority push to a device token. */
export async function sendPush(
  account: ServiceAccount,
  token: string,
  data: Record<string, string>,
): Promise<PushResult> {
  const base = Deno.env.get("FCM_SEND_BASE") ?? "https://fcm.googleapis.com";
  const response = await fetch(`${base}/v1/projects/${account.project_id}/messages:send`, {
    method: "POST",
    headers: {
      authorization: `Bearer ${await accessToken(account)}`,
      "content-type": "application/json",
    },
    body: JSON.stringify({ message: { token, data, android: { priority: "normal" } } }),
  });
  if (response.ok) return "sent";
  const text = await response.text();
  // 404 UNREGISTERED: the app was removed or the token rotated. 400 with an invalid token: never valid.
  // 403 SENDER_ID_MISMATCH: the token belongs to another Firebase project, so it never works here.
  if (response.status === 404 || (response.status === 400 && /registration token/i.test(text)) ||
    (response.status === 403 && /SENDER_ID_MISMATCH/.test(text))) return "gone";
  console.error(`fcm send failed: ${response.status} ${text.slice(0, 200)}`);
  return "failed";
}

/** Returns a Google OAuth access token for FCM, reused until a minute before it ends. */
async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.until > now + 60) return cachedToken.value;
  const tokenUrl = Deno.env.get("FCM_OAUTH_URL") ?? account.token_uri ?? "https://oauth2.googleapis.com/token";
  const assertion = await signedJwt(account, tokenUrl, now);
  const response = await fetch(tokenUrl, {
    method: "POST",
    headers: { "content-type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  if (!response.ok) throw new Error(`oauth token failed: ${response.status}`);
  const body = await response.json() as { access_token: string; expires_in: number };
  cachedToken = { value: body.access_token, until: now + body.expires_in };
  return body.access_token;
}

/** Makes the RS256 JWT that Google exchanges for an access token. */
async function signedJwt(account: ServiceAccount, audience: string, now: number): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: audience,
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(claims))}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  return `${unsigned}.${base64url(new Uint8Array(signature))}`;
}

/** The bytes inside a "-----BEGIN PRIVATE KEY-----" block. */
function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const bytes = Uint8Array.from(atob(body), (c) => c.charCodeAt(0));
  return bytes.buffer;
}

/** Base64url without padding, from text or bytes. */
function base64url(input: string | Uint8Array): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
