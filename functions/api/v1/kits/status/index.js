/**
 * Cloudflare Pages Function: proxy /api/v1/kits/status -> api.shaynesailab.com tunnel -> :8091 contact server.
 * Directive 2026-12-01: programmatic AgentKit checkout API.
 */
const BACKEND = "https://api.shaynesailab.com/api/v1/kits/status";
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "Content-Type", "Content-Type": "application/json" };

export async function onRequest(context) {
  if (context.request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Methods": "GET, POST, OPTIONS", "Access-Control-Allow-Headers": "Content-Type" } });
  }
  const url = new URL(context.request.url);
  const qs = url.search;
  try {
    const init = { method: context.request.method, headers: { "Content-Type": "application/json" } };
    if (init.method === "POST") init.body = await context.request.text();
    const r = await fetch(BACKEND + qs, init);
    const t = await r.text();
    return new Response(t, { status: r.status, headers: CORS });
  } catch (e) {
    return new Response(JSON.stringify({ ok: false, error: "backend unreachable", detail: String(e && e.message || e) }), { status: 502, headers: CORS });
  }
}
