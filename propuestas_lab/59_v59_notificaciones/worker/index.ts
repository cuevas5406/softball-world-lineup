// Supabase Edge Function candidate. Deploy and schedule only after authorization.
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

Deno.serve(async (request) => {
  const expected = Deno.env.get("SWL_NOTICE_WORKER_SECRET");
  if (request.method !== "POST" || !expected ||
      !await sameSecret(request.headers.get("x-swl-worker-secret") ?? "", expected)) {
    return new Response(null, {status: 403});
  }
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const url = Deno.env.get("SUPABASE_URL");
  const configuration = Deno.env.get("SWL_FIREBASE_SERVICE_ACCOUNT_JSON");
  const cutover = Deno.env.get("SWL_NOTICE_CUTOVER_UTC");
  // A cutover fence excludes inbox rows created while the legacy sender still owned delivery.
  if (!key || !url || !configuration || !cutover || !Number.isFinite(Date.parse(cutover)) ||
      Date.parse(cutover) > Date.now() ||
      new URL(url).hostname !== "wgeziptdoabyicufnrfk.supabase.co") return new Response(null, {status: 503});

  async function rpc(name: string, params: Record<string, unknown> = {}) {
    const response = await fetch(`${url}/rest/v1/rpc/${name}`, {
      method: "POST", signal: AbortSignal.timeout(8000),
      headers: {apikey: key!, Authorization: `Bearer ${key}`, "Content-Type": "application/json"},
      body: JSON.stringify(params),
    });
    if (!response.ok) throw new Error("database");
    return response.status === 204 ? null : await response.json();
  }
  try {
    await rpc("swl_v59_notice_tick");
    const account = JSON.parse(configuration);
    const bearer = await accessToken(account);
    const attempts = await rpc("swl_v59_notice_claim", {p_not_before: cutover}) as Array<{notice: string; token: string; session_id: string; account: string}>;
    for (let offset = 0; offset < attempts.length; offset += 5) {
      await Promise.all(attempts.slice(offset, offset + 5).map(async (attempt) => {
        let state = "UNKNOWN";
        let invalid = false;
        try {
          const allowed = await rpc("swl_v59_notice_authorize", {
            p_notice: attempt.notice, p_token: attempt.token, p_session: attempt.session_id,
          });
          if (allowed !== true) {
            await rpc("swl_v59_notice_ack", {
              p_notice: attempt.notice, p_token: attempt.token, p_state: "REJECTED",
            });
            return;
          }
          const response = await fetch(
            `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(account.project_id)}/messages:send`, {
              method: "POST", signal: AbortSignal.timeout(6000),
              headers: {Authorization: `Bearer ${bearer}`, "Content-Type": "application/json"},
              body: JSON.stringify({message: {
                token: attempt.token,
                data: {screen: "notifications", session: attempt.session_id, account: attempt.account},
                android: {ttl: "0s", priority: "HIGH"},
              }}),
            });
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
    return Response.json({processed: attempts.length});
  } catch (_) {
    return new Response(null, {status: 503});
  }
});
