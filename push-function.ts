// Supabase Edge Function "push". Turn "Verify JWT" off for it.
// The database calls it when messages are waiting. It takes no input and sends only
// what the database hands over, so a stranger who opens its address cannot send anything.

const url = Deno.env.get("SUPABASE_URL")!;
const secret = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || JSON.parse(Deno.env.get("SUPABASE_SECRET_KEYS")!).default;
const contact = "mailto:nahiarabir@gmail.com";

const text = new TextEncoder();
const b64 = (x: ArrayBuffer | Uint8Array) =>
  btoa(String.fromCharCode(...new Uint8Array(x))).replace(/\+/g, "-").replace(/\//g, "_").replace(/=/g, "");
const bytes = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), c => c.charCodeAt(0));
const join = (...parts: Uint8Array[]) => {
  const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0));
  let at = 0;
  for (const p of parts) { out.set(p, at); at += p.length; }
  return out;
};

async function call(name: string, args: unknown = {}) {
  const headers: Record<string, string> = { apikey: secret, "content-type": "application/json" };
  if (secret.startsWith("ey")) headers.authorization = "Bearer " + secret;
  const r = await fetch(url + "/rest/v1/rpc/" + name, { method: "POST", headers, body: JSON.stringify(args) });
  if (!r.ok) throw new Error(name + " " + r.status + " " + await r.text());
  const body = await r.text();
  return body ? JSON.parse(body) : null;
}

async function hkdf(salt: Uint8Array, input: Uint8Array, info: Uint8Array, size: number) {
  const key = await crypto.subtle.importKey("raw", input, "HKDF", false, ["deriveBits"]);
  return new Uint8Array(await crypto.subtle.deriveBits({ name: "HKDF", hash: "SHA-256", salt, info }, key, size * 8));
}

// Locks a message so only that phone can read it (RFC 8291)
async function lock(phone: { p256dh: string; auth: string }, message: string) {
  const theirs = bytes(phone.p256dh);
  const pair = await crypto.subtle.generateKey({ name: "ECDH", namedCurve: "P-256" }, true, ["deriveBits"]) as CryptoKeyPair;
  const ours = new Uint8Array(await crypto.subtle.exportKey("raw", pair.publicKey));
  const their = await crypto.subtle.importKey("raw", theirs, { name: "ECDH", namedCurve: "P-256" }, false, []);
  const shared = new Uint8Array(await crypto.subtle.deriveBits({ name: "ECDH", public: their }, pair.privateKey, 256));
  const input = await hkdf(bytes(phone.auth), shared, join(text.encode("WebPush: info\0"), theirs, ours), 32);
  const salt = crypto.getRandomValues(new Uint8Array(16));
  const key = await crypto.subtle.importKey("raw", await hkdf(salt, input, text.encode("Content-Encoding: aes128gcm\0"), 16), "AES-GCM", false, ["encrypt"]);
  const iv = await hkdf(salt, input, text.encode("Content-Encoding: nonce\0"), 12);
  const locked = await crypto.subtle.encrypt({ name: "AES-GCM", iv }, key, join(text.encode(message), new Uint8Array([2])));
  return join(salt, new Uint8Array([0, 0, 16, 0, ours.length]), ours, new Uint8Array(locked));
}

// Proves to Google, Apple or Mozilla that the message comes from this site (RFC 8292)
async function pass(origin: string, key: { public: string; private: JsonWebKey }) {
  const sign = await crypto.subtle.importKey("jwk", key.private, { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const body = b64(text.encode(JSON.stringify({ typ: "JWT", alg: "ES256" }))) + "." +
    b64(text.encode(JSON.stringify({ aud: origin, exp: Math.floor(Date.now() / 1000) + 12 * 3600, sub: contact })));
  const signature = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, sign, text.encode(body));
  return "vapid t=" + body + "." + b64(signature) + ", k=" + key.public;
}

async function makeKey() {
  const pair = await crypto.subtle.generateKey({ name: "ECDSA", namedCurve: "P-256" }, true, ["sign", "verify"]) as CryptoKeyPair;
  await call("push_set_key", {
    p_public: b64(await crypto.subtle.exportKey("raw", pair.publicKey)),
    p_private: await crypto.subtle.exportKey("jwk", pair.privateKey)
  });
}

Deno.serve(async () => {
  try {
    let work = await call("push_take");
    if (!work.key) {
      await makeKey();
      const again = await call("push_take");
      work = { ...again, messages: [...work.messages, ...again.messages], phones: work.phones.length ? work.phones : again.phones };
    }
    const passes: Record<string, string> = {};
    const gone = new Set<string>();
    let sent = 0, failed = 0;

    const jobs = work.messages.flatMap((m: any) => work.phones
      .filter((p: any) => !m.only || m.only === p.endpoint)
      .map((p: any) => ({ p, m, message: JSON.stringify({ title: m.title, body: m.body }) })));

    for (const m of work.messages) { m.phones = 0; m.delivered = 0; }
    async function send({ p, m, message }: any) {
      m.phones++;
      try {
        const origin = new URL(p.endpoint).origin;
        passes[origin] ||= await pass(origin, work.key);
        const body = await lock(p, message);
        const headers = { authorization: passes[origin], "content-encoding": "aes128gcm", "content-type": "application/octet-stream", ttl: "43200", urgency: "high" };
        let r = await fetch(p.endpoint, { method: "POST", headers, body });
        if (r.status === 429 || r.status >= 500) {
          await new Promise(ok => setTimeout(ok, 2000));
          r = await fetch(p.endpoint, { method: "POST", headers, body });
        }
        if (r.ok) { sent++; m.delivered++; }
        else {
          failed++;
          if (r.status === 404 || r.status === 410) gone.add(p.endpoint);
          else console.error("push", origin, r.status, (await r.text()).slice(0, 200));
        }
      } catch (e) {
        failed++;
        console.error("push", String(e));
      }
    }
    for (let i = 0; i < jobs.length; i += 40) await Promise.all(jobs.slice(i, i + 40).map(send));
    for (const m of work.messages) await call("push_done", { p_ids: m.ids, p_phones: m.phones, p_delivered: m.delivered });
    if (gone.size) await call("push_gone", { p_endpoints: [...gone] });
    if (jobs.length) console.log("sent", sent, "failed", failed);
    return new Response("ok");
  } catch (e) {
    console.error(String(e));
    return new Response("error", { status: 500 });
  }
});
