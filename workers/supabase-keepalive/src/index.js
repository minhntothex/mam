/**
 * Cloudflare Worker Cron keep-alive for Mâm's Supabase Free Tier project.
 *
 * - Runs only via Cloudflare Cron Triggers (`scheduled`).
 * - Exposes no public HTTP endpoint (`fetch` always returns 404).
 * - Requires two Worker secrets: `SUPABASE_URL` and `SUPABASE_ANON_KEY`.
 */

export function normalizeOrigin(rawUrl) {
  const trimmed = String(rawUrl || '').trim();
  if (!trimmed) return '';
  try {
    const parsed = new URL(trimmed);
    return parsed.origin;
  } catch {
    return trimmed.replace(/\/+$/, '');
  }
}

export async function runKeepalivePing(env, fetchImpl = fetch) {
  const origin = normalizeOrigin(env?.SUPABASE_URL);
  const anonKey = String(env?.SUPABASE_ANON_KEY || '').trim();

  if (!origin || !anonKey) {
    throw new Error('Missing SUPABASE_URL or SUPABASE_ANON_KEY secret');
  }

  const endpoint = `${origin}/rest/v1/rpc/keepalive_ping`;
  const response = await fetchImpl(endpoint, {
    method: 'POST',
    headers: {
      apikey: anonKey,
      Authorization: `Bearer ${anonKey}`,
      'Content-Type': 'application/json',
    },
    body: '{}',
  });

  if (!response.ok) {
    const body = await response.text().catch(() => '');
    throw new Error(
      `keepalive_ping failed (${response.status}): ${body.slice(0, 200)}`,
    );
  }

  const timestamp = (await response.text()).trim();
  console.log(`keepalive_ping OK (${response.status}): ${timestamp}`);
  return timestamp;
}

export default {
  async fetch() {
    return new Response('Not Found', { status: 404 });
  },

  async scheduled(_controller, env, ctx) {
    ctx.waitUntil(runKeepalivePing(env));
  },
};
