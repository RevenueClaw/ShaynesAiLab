/**
 * Cloudflare Pages Function: proxy /api/download?token=... -> api.shaynesailab.com tunnel -> :8091 contact server.
 *
 * AgentKit receipt download links are signed tokens (HMAC-SHA256) carrying
 * exp (=72h) and max_downloads (=5). The backend validates signature + expiry +
 * download count and streams the zip; this function only proxies it so the raw
 * /downloads/*.zip assets are never used as the fulfillment path.
 * Directive 2026-12-07: Stripe unification + receipt-token hardening (Batch A).
 */
const BACKEND = "https://api.shaynesailab.com/api/v1/download";

export async function onRequest(context) {
  const url = new URL(context.request.url);
  if (context.request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "GET, OPTIONS" } });
  }
  if (context.request.method !== "GET") {
    return new Response(JSON.stringify({ ok: false, error: "method not allowed" }), { status: 405, headers: { "Content-Type": "application/json" } });
  }
  try {
    const r = await fetch(BACKEND + url.search, { method: "GET" });
    const headers = new Headers();
    for (const h of ["content-type", "content-length", "content-disposition"]) {
      const v = r.headers.get(h);
      if (v) headers.set(h, v);
    }
    headers.set("Cache-Control", "no-store");
    return new Response(r.body, { status: r.status, headers });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: "backend unreachable", detail: String((e && e.message) || e) }), { status: 502, headers: { "Content-Type": "application/json" } });
  }
}
