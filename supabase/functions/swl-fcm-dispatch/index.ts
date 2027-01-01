// SWL V5.9 Oficial. Dispatch remains disabled until explicitly configured with production-only secrets.
const encoder = new TextEncoder();
const base64url = (bytes: Uint8Array) =>
  btoa(String.fromCharCode(...bytes)).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
const encodeJson = (value: unknown) => base64url(encoder.encode(JSON.stringify(value)));

async function accessToken(account: {project_id: string; client_email: string; private_key: string}) {
  const endpoint = "https://oauth2.googleapis.com/token";
  const now = Math.floor(Date.now() / 1000);
  const assertion = [
    encodeJson({alg: "RS256", typ: "JWT"}),
    encodeJson({iss: account.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: endpoint, iat: now, exp: now + 900}),
  ].join(".");
  const pkcs8 = Uint8Array.from(atob(account.private_key.replace(/-----[^-]+-----|\s/g, "")),
    (character) => character.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", pkcs8,
    {name: "RSASSA-PKCS1-v1_5", hash: "SHA-256"}, false, ["sign"]);
  const signature = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, encoder.encode(assertion)));
  const response = await fetch(endpoint, {
    method: "POST", signal: AbortSignal.timeout(8000),
    body: new URLSearchParams({assertion: assertion + "." + base64url(signature),
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer"}),
  });
  if (!response.ok) throw new Error("oauth");
  return (await response.json()).access_token as string;
}

async function sameSecret(a: string, b: string) {
  const [left, right] = await Promise.all([a, b].map((value) =>
    crypto.subtle.digest("SHA-256", encoder.encode(value))));
  const bytes = new Uint8Array(left);
  let diff = 0;
  new Uint8Array(right).forEach((value, index) => diff |= value ^ bytes[index]);
  return diff === 0;
}

const uuid = /^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/;
const nowSeconds = () => Math.ceil(Date.now() / 1000);
const hex = (bytes: ArrayBuffer) => Array.from(new Uint8Array(bytes),
  (byte) => byte.toString(16).padStart(2, "0")).join("");

async function signReceipt(secret: string, claims: string) {
  const key = await crypto.subtle.importKey("raw", encoder.encode(secret),
    {name: "HMAC", hash: "SHA-256"}, false, ["sign"]);
  return hex(await crypto.subtle.sign("HMAC", key, encoder.encode("swl-oficial-notice-receipt-v1:" + claims)));
}

Deno.serve(async (request) => {
  if (Deno.env.get("SWL_OFICIAL_PUSH_ENABLED") !== "true") return new Response(null, {status: 503});
  const expected = Deno.env.get("SWL_OFICIAL_PUSH_DISPATCH_SECRET");
  const bearerHeader = /^Bearer ([^\s,]+)$/i.exec(request.headers.get("Authorization") ?? "")?.[1];
  const search = new URL(request.url).searchParams;
  const receipt = search.get("receipt") === "1";
  const wake = search.get("wake") === "1";
  if (request.method !== "POST" || !expected || !bearerHeader ||
      (receipt && wake) || (wake && !uuid.test(bearerHeader)) ||
      (!receipt && !wake && !await sameSecret(bearerHeader, expected))) {
    return new Response(null, {status: 403});
  }
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const url = Deno.env.get("SUPABASE_URL");
  const configuration = Deno.env.get("SWL_OFICIAL_FCM_SERVICE_ACCOUNT_JSON");
  const cutover = Deno.env.get("SWL_OFICIAL_NOTICE_CUTOVER_UTC");
  // A cutover fence excludes inbox rows created while the legacy sender still owned delivery.
  if (!key || url !== "https://epqyabaegmyjtwqezvbc.supabase.co") return new Response(null, {status: 503});

  async function rpc(name: string, params: Record<string, unknown> = {}) {
    const response = await fetch(`${url}/rest/v1/rpc/${name}`, {
      method: "POST", signal: AbortSignal.timeout(8000),
      headers: {apikey: key!, Authorization: `Bearer ${key}`, "Content-Type": "application/json"},
      body: JSON.stringify(params),
    });
    if (!response.ok) throw new Error("database");
    return response.status === 204 ? null : await response.json();
  }
  if (receipt) {
    const parts = bearerHeader.split(".");
    const [notice, account, session, device, expiry, signature] = parts;
    if (parts.length !== 6 || ![notice, account, session].every((id) => uuid.test(id)) ||
        !/^[0-9a-f]{64}$/.test(device) || !/^\d{10}$/.test(expiry) ||
        !/^[0-9a-f]{64}$/.test(signature) || Number(expiry) <= nowSeconds()) {
      return new Response(null, {status: 403});
    }
    try {
      if (!await sameSecret(signature, await signReceipt(expected, parts.slice(0, 5).join(".")))) {
        return new Response(null, {status: 403});
      }
      const until = await rpc("swl_v59_notice_window", {
        p_notice: notice, p_account: account, p_session: session,
        p_device_hash: device, p_receipt: true,
      });
      return new Response(null, {status: typeof until === "number" &&
        Math.min(until, Number(expiry)) > nowSeconds() ? 204 : 403});
    } catch (_) {
      return new Response(null, {status: 503});
    }
  }

  if (!configuration || !cutover || !Number.isFinite(Date.parse(cutover)) ||
      Date.parse(cutover) > Date.now()) return new Response(null, {status: 503});
  const started = performance.now();
  const timings: Record<string, {count: number; totalMs: number; maxMs: number}> = {};
  async function measure<T>(phase: string, work: () => Promise<T>): Promise<T> {
    const begin = performance.now();
    try {
      return await work();
    } finally {
      const ms = Math.max(0, Math.round(performance.now() - begin));
      const item = timings[phase] ??= {count: 0, totalMs: 0, maxMs: 0};
      item.count++;
      item.totalMs += ms;
      item.maxMs = Math.max(item.maxMs, ms);
    }
  }
  let processed = 0;
  let completed = false;
  try {
    const account = JSON.parse(configuration);
    const expectedFirebase = Deno.env.get("SWL_OFICIAL_FIREBASE_PROJECT_ID");
    if (!expectedFirebase || account.project_id !== expectedFirebase) return new Response(null, {status: 503});
    if (wake) {
      const redeemed = await measure("wake", () =>
        rpc("swl_v59_notice_redeem_wake", {p_wake: bearerHeader}));
      if (redeemed !== true) return new Response(null, {status: 403});
    } else {
      await measure("tick", () => rpc("swl_v59_notice_tick"));
    }
    const bearer = await measure("oauth", () => accessToken(account));
    const attempts = await measure("claim", () => rpc("swl_v59_notice_claim", {p_not_before: cutover})) as Array<{notice: string; token: string; session_id: string; account: string}>;
    processed = attempts.length;
    for (let offset = 0; offset < attempts.length; offset += 5) {
      await Promise.all(attempts.slice(offset, offset + 5).map(async (attempt) => {
        let state = "UNKNOWN";
        let invalid = false;
        try {
          const device = hex(await crypto.subtle.digest("SHA-256", encoder.encode(attempt.token)));
          const until = await measure("window", () => rpc("swl_v59_notice_window", {
            p_notice: attempt.notice, p_account: attempt.account, p_session: attempt.session_id,
            p_device_hash: device, p_receipt: false,
          }));
          if (typeof until !== "number" || until <= nowSeconds()) {
            await rpc("swl_v59_notice_ack", {
              p_notice: attempt.notice, p_token: attempt.token, p_state: "REJECTED",
            });
            return;
          }
          const claims = [attempt.notice, attempt.account, attempt.session_id, device, until].join(".");
          const proof = claims + "." + await signReceipt(expected, claims);
          const ttl = until - nowSeconds();
          if (ttl <= 0) {
            await rpc("swl_v59_notice_ack", {
              p_notice: attempt.notice, p_token: attempt.token, p_state: "REJECTED",
            });
            return;
          }
          const response = await measure("fcm", () => fetch(
            `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.project_id)}/messages:send`, {
              method: "POST", signal: AbortSignal.timeout(6000),
              headers: {Authorization: `Bearer ${bearer}`, "Content-Type": "application/json"},
              body: JSON.stringify({message: {
                token: attempt.token,
                data: {screen: "notifications", receipt: proof},
                android: {ttl: `${ttl}s`, priority: "HIGH"},
              }}),
            }));
          state = response.ok ? "SENT" : response.status < 500 ? "REJECTED" : "UNKNOWN";
          if (!response.ok) {
            const error = await response.json().catch(() => ({}));
            invalid = error.error?.details?.some((entry: {errorCode?: string}) =>
              entry.errorCode === "UNREGISTERED") ?? false;
          }
        } catch (_) {
          // An unknown outcome is not retried: FCM may already have delivered it.
        }
        await rpc("swl_v59_notice_ack", {
          p_notice: attempt.notice, p_token: attempt.token, p_state: state, p_invalid: invalid,
        });
      }));
    }
    completed = true;
    return Response.json({processed: attempts.length});
  } catch (_) {
    return new Response(null, {status: 503});
  } finally {
    // Aggregate durations only: never log tokens, receipts, identities or payloads.
    console.info(JSON.stringify({event: "swl_dispatch_timing", processed, completed,
      totalMs: Math.max(0, Math.round(performance.now() - started)), phases: timings}));
  }
});
