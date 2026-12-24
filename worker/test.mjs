// Run:  node test.mjs
// Live Gemini check (optional):  GEMINI_API_KEY=... node test.mjs     (the key is read from the environment, never from a file)
import assert from "node:assert/strict";
import { handle, sanitize, parseSuggestions, verifyFirebaseToken, resetJwksCache } from "./src/index.js";

const env = { FIREBASE_PROJECT_ID: "paintplan-3ad98", GEMINI_API_KEY: "test-key" };
const okDeps = (extra = {}) => ({ verifyToken: async () => ({ uid: "u1" }), fetch: async () => { throw new Error("no network"); }, ...extra });
const req = (body, headers = {}, method = "POST", path = "/suggest") =>
  new Request(`https://x.test${path}`, { method, headers: { authorization: "Bearer t", ...headers }, body: method === "POST" ? (typeof body === "string" ? body : JSON.stringify(body)) : undefined });
const valid = { room: "bedroom", light: "dim", moods: ["calm", "cozy"], notes: "north facing" };

let passed = 0;
const test = async (name, fn) => { await fn(); passed++; console.log("ok  -", name); };

// --- routing and auth
await test("rejects wrong path and method", async () => {
  assert.equal((await handle(req(valid, {}, "POST", "/other"), env, okDeps())).status, 404);
  assert.equal((await handle(req(valid, {}, "GET"), env, okDeps())).status, 405);
});
await test("rejects missing token", async () => {
  const r = new Request("https://x.test/suggest", { method: "POST", body: JSON.stringify(valid) });
  assert.equal((await handle(r, env, okDeps())).status, 401);
});
await test("rejects an invalid token", async () => {
  const deps = okDeps({ verifyToken: async () => { throw new Error("bad"); } });
  assert.equal((await handle(req(valid), env, deps)).status, 401);
});

// --- input
await test("whitelists and caps input", () => {
  const s = sanitize(JSON.stringify({ ...valid, moods: ["calm", "evil", "bold", "fresh", "cozy"], notes: "x".repeat(500), currentHex: "#a3b18a", room: "hall" }));
  assert.deepEqual(s.moods, ["calm", "bold", "fresh"]);
  assert.equal(s.notes.length, 200);
  assert.equal(s.currentHex, "#A3B18A");
  assert.equal(sanitize(JSON.stringify({ room: "attic", light: "dim" })), null);
  assert.equal(sanitize("not json"), null);
});
await test("rejects oversized bodies", async () => {
  const r = await handle(req(JSON.stringify({ ...valid, notes: "y".repeat(5000) })), env, okDeps());
  assert.equal(r.status, 413);
});

// --- output
await test("parseSuggestions drops invalid entries and caps at 4", () => {
  const text = JSON.stringify({ suggestions: [
    { name: "Good", hex: "#aabbcc", reason: "Fine." },
    { name: "Bad hex", hex: "red", reason: "no" },
    { name: "", hex: "#112233", reason: "no name" },
    ...Array.from({ length: 6 }, (_, i) => ({ name: `N${i}`, hex: "#112233", reason: "ok" })),
  ] });
  const out = parseSuggestions(text);
  assert.equal(out.length, 4);
  assert.equal(out[0].hex, "#AABBCC");
  assert.deepEqual(parseSuggestions("garbage"), []);
});

// --- upstream behaviour (mocked)
await test("never leaks the key or upstream errors", async () => {
  const deps = okDeps({ fetch: async () => new Response(JSON.stringify({ error: { message: "key test-key invalid" } }), { status: 403 }) });
  const r = await handle(req(valid), env, deps);
  const body = await r.text();
  assert.equal(r.status, 502);
  assert.ok(!body.includes("test-key"));
});
await test("sends key in header only, returns suggestions", async () => {
  let seen;
  const deps = okDeps({ fetch: async (url, init) => {
    seen = { url, init };
    return new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify({ suggestions: [{ name: "Soft Sage", hex: "#A3B18A", reason: "Calm in dim light." }] }) }] } }] }));
  } });
  const r = await handle(req(valid), env, deps);
  assert.equal(r.status, 200);
  assert.equal((await r.json()).suggestions[0].name, "Soft Sage");
  assert.ok(!seen.url.includes("test-key"), "key must not be in the URL");
  assert.equal(seen.init.headers["x-goog-api-key"], "test-key");
});
await test("daily limit returns 429", async () => {
  const store = new Map();
  const kv = { get: async (k) => store.get(k) ?? null, put: async (k, v) => store.set(k, v) };
  const deps = okDeps({ fetch: async () => new Response(JSON.stringify({ candidates: [{ content: { parts: [{ text: JSON.stringify({ suggestions: [{ name: "A", hex: "#112233", reason: "r" }] }) }] } }] })) });
  let last;
  for (let i = 0; i < 31; i++) last = await handle(req(valid), { ...env, RATE_KV: kv }, deps);
  assert.equal(last.status, 429);
});
await test("503 when the secret is not configured", async () => {
  assert.equal((await handle(req(valid), { FIREBASE_PROJECT_ID: "p" }, okDeps())).status, 503);
});

// --- Firebase token verification with a locally generated key pair
const b64u = (buf) => Buffer.from(buf).toString("base64url");
const { publicKey, privateKey } = await crypto.subtle.generateKey({ name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" }, true, ["sign", "verify"]);
const jwk = { ...(await crypto.subtle.exportKey("jwk", publicKey)), kid: "k1", alg: "RS256", use: "sig" };
const jwksFetch = async () => new Response(JSON.stringify({ keys: [jwk] }));
const now = Math.floor(Date.now() / 1000);
async function makeToken(claims, kid = "k1") {
  const h = b64u(JSON.stringify({ alg: "RS256", kid, typ: "JWT" }));
  const p = b64u(JSON.stringify({ aud: "paintplan-3ad98", iss: "https://securetoken.google.com/paintplan-3ad98", sub: "user-9", iat: now, exp: now + 3600, ...claims }));
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", privateKey, new TextEncoder().encode(`${h}.${p}`));
  return `${h}.${p}.${b64u(sig)}`;
}
await test("accepts a valid Firebase token", async () => {
  resetJwksCache();
  assert.equal((await verifyFirebaseToken(await makeToken({}), env, jwksFetch)).uid, "user-9");
});
await test("rejects tampered, wrong-audience, expired and unknown-key tokens", async () => {
  resetJwksCache();
  const good = await makeToken({});
  const [h, p, s] = good.split(".");
  const forged = `${h}.${b64u(JSON.stringify({ ...JSON.parse(Buffer.from(p, "base64url")), sub: "attacker" }))}.${s}`;
  for (const t of [forged, await makeToken({ aud: "other-project" }), await makeToken({ exp: now - 10 }), await makeToken({ iss: "https://evil.test" }), await makeToken({}, "unknown"), "a.b", "garbage"]) {
    await assert.rejects(() => verifyFirebaseToken(t, env, jwksFetch));
  }
});

// --- optional live call to Gemini (only when GEMINI_API_KEY is set in the environment)
if (process.env.GEMINI_API_KEY) {
  await test("LIVE: Gemini returns usable suggestions through the Worker logic", async () => {
    const r = await handle(req(valid), { ...env, GEMINI_API_KEY: process.env.GEMINI_API_KEY }, okDeps({ fetch: (...a) => fetch(...a) }));
    const body = await r.json();
    console.log("     status", r.status, JSON.stringify(body).slice(0, 500));
    assert.equal(r.status, 200);
    assert.ok(body.suggestions.length >= 3);
  });
}
console.log(`\n${passed} tests passed`);
