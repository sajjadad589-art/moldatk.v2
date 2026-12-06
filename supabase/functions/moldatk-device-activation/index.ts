// Maram synthetic pilot only. Keep the deployment flag off until the
// instance's rate limit, bound-session policy and two-device flow are verified.
type Obj = Record<string, unknown>;
const uuid = /^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i;
const qrToken = /^[a-f0-9]{64}$/;
const maxBody = 512;

function record(value: unknown): Obj {
  if (typeof value !== "object" || value === null || Array.isArray(value)) {
    throw new Error("Malformed response");
  }
  return value as Obj;
}
function reply(status: number, body: Obj): Response {
  return Response.json(body, {
    status,
    headers: { "cache-control": "no-store", "x-content-type-options": "nosniff" },
  });
}
async function readToken(req: Request): Promise<string> {
  const type = req.headers.get("content-type")?.split(";")[0]?.trim();
  if (type !== "application/json" || !req.body ||
      Number(req.headers.get("content-length") ?? 0) > maxBody) {
    throw new Error("Unsupported body");
  }
  const reader = req.body.getReader();
  const chunks: Uint8Array[] = [];
  let size = 0;
  try {
    for (;;) {
      const part = await reader.read();
      if (part.done) break;
      size += part.value.length;
      if (size > maxBody) {
        await reader.cancel();
        throw new Error("Body too large");
      }
      chunks.push(part.value);
    }
  } finally {
    reader.releaseLock();
  }
  const bytes = new Uint8Array(size);
  let offset = 0;
  for (const chunk of chunks) { bytes.set(chunk, offset); offset += chunk.length; }
  const obj = record(JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(bytes)));
  if (Object.keys(obj).length !== 1 || typeof obj.token !== "string" || !qrToken.test(obj.token)) {
    throw new Error("Invalid code");
  }
  return obj.token;
}
function sessionClaim(jwt: string, userId: string): string {
  // The token is obtained directly from Auth over the isolated Docker network,
  // never supplied by the requester. The DB bind additionally checks auth.sessions.
  const pieces = jwt.split(".");
  if (pieces.length !== 3) throw new Error("Invalid session token");
  const claims = record(JSON.parse(atob(pieces[1].replace(/-/g, "+").replace(/_/g, "/"))));
  if (claims.sub !== userId || claims.role !== "authenticated" ||
      typeof claims.session_id !== "string" || !uuid.test(claims.session_id)) {
    throw new Error("Unexpected session claims");
  }
  return claims.session_id;
}
export async function redeem(req: Request): Promise<Response> {
  if (req.method !== "POST") return reply(405, { ok: false, error: "method_not_allowed" });
  const enabled = Deno.env.get("MOLDATK_DEVICE_ACTIVATION_ENABLED") === "true" ||
    await Deno.readTextFile(new URL("./pilot-enabled", import.meta.url))
      .then((s) => s.trim() === "moldatk-stage-api.codunia.com").catch(() => false);
  if (!enabled) {
    console.warn('moldatk.device-activation phase=disabled');
    return reply(503, { ok: false, error: "activation_unavailable" });
  }
  let token: string;
  try { token = await readToken(req); }
  catch { return reply(400, { ok: false, error: "invalid_activation" }); }

  const api = Deno.env.get("SUPABASE_URL");
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  const anon = Deno.env.get("SUPABASE_ANON_KEY");
  let phase = "config";
  try {
    if (!api || !service || !anon || service === anon) throw new Error("Missing configuration");
    const base = new URL(api);
    if (base.protocol !== "http:" || base.hostname !== "supabase-kong" || base.port !== "8000" ||
        base.username || base.password || base.search || base.hash ||
        base.pathname !== "/") throw new Error("Not the isolated pilot gateway");

    async function upstream(path: string, key: string, body?: Obj): Promise<unknown> {
      const res = await fetch(new URL(path, base), {
        method: body ? "POST" : "GET",
        headers: { apikey: key, Authorization: "Bearer " + key, "content-type": "application/json" },
        body: body ? JSON.stringify(body) : undefined,
        redirect: "error",
        signal: AbortSignal.timeout(8000),
      });
      if (!res.ok) {
        console.warn("moldatk.device-activation phase=" + phase + " http=" + res.status);
        throw new Error("Upstream failure");
      }
      return await res.json();
    }
    phase = "budget";
    const allowed = await upstream("/rest/v1/rpc/moldatk_allow_device_activation_attempt", service, {});
    if (allowed !== true) return reply(429, { ok: false, error: "activation_try_later" });
    phase = "consume";
    const claimed = await upstream("/rest/v1/rpc/moldatk_consume_device_activation", service, { p_token: token });
    if (claimed === null) return reply(401, { ok: false, error: "activation_rejected" });
    const claim = record(claimed);
    if (typeof claim.userId !== "string" || !uuid.test(claim.userId) ||
        typeof claim.activationId !== "string" || !uuid.test(claim.activationId)) {
      throw new Error("Invalid activation claim");
    }
    phase = "get-confirmed-account";
    const raw = record(await upstream("/auth/v1/admin/users/" + claim.userId, service));
    const user = raw.user ? record(raw.user) : raw;
    if (user.id !== claim.userId || typeof user.email !== "string" ||
        !user.email.endsWith("@moldatk-pilot.invalid") || !user.email_confirmed_at) {
      throw new Error("Only confirmed synthetic pilot accounts may activate");
    }
    phase = "generate-link";
    const result = record(await upstream("/auth/v1/admin/generate_link", service, {
      type: "magiclink", email: user.email,
    }));
    const props = result.properties ? record(result.properties) : result;
    if (typeof props.hashed_token !== "string" || !props.hashed_token) {
      throw new Error("Missing internal Auth challenge");
    }
    // The internal Auth challenge is redeemed here; it is not emailed or returned.
    phase = "verify-auth";
    const session = record(await upstream("/auth/v1/verify", anon, {
      type: "magiclink", token_hash: props.hashed_token,
    }));
    if (typeof session.access_token !== "string" || typeof session.refresh_token !== "string" ||
        !session.refresh_token || record(session.user).id !== claim.userId) {
      throw new Error("Unexpected Auth session");
    }
    phase = "bind-session";
    const bound = await upstream("/rest/v1/rpc/moldatk_bind_device_session", service, {
      p_activation: claim.activationId,
      p_session: sessionClaim(session.access_token, claim.userId),
      p_user: claim.userId,
    });
    if (bound !== true) throw new Error("Session binding rejected");
    return reply(200, {
      ok: true, userId: claim.userId,
      accessToken: session.access_token, refreshToken: session.refresh_token,
    });
  } catch {
    // A fixed phase label contains no code, token, email, or upstream body.
    console.warn("moldatk.device-activation phase=" + phase + " result=rejected");
    return reply(503, { ok: false, error: "activation_unavailable" });
  }
}
Deno.serve(redeem);
