/** Configuration shape checks only: the Supabase gateway validates real credentials. */
export function classifySupabaseKey(key: string | undefined): 'public' | 'server' | null {
  if (!key || /\s/.test(key)) return null;
  if (/^sb_publishable_[A-Za-z0-9_-]+$/.test(key)) return 'public';
  if (/^sb_secret_[A-Za-z0-9_-]+$/.test(key)) return 'server';
  const parts = key.split('.');
  if (parts.length !== 3 || parts.some((part) => !/^[A-Za-z0-9_-]+$/.test(part))) return null;
  try {
    const payload = JSON.parse(atob(parts[1].replace(/-/g, '+').replace(/_/g, '/')));
    return payload.role === 'anon' ? 'public' : payload.role === 'service_role' ? 'server' : null;
  } catch {
    return null;
  }
}

/** V0.4 supports Supabase hosted projects and the default local CLI endpoint. */
export function supabaseOrigin(value: string | undefined): string | null {
  if (!value || /\s/.test(value)) return null;
  try {
    const url = new URL(value);
    if (url.username || url.password || url.pathname !== '/' || url.search || url.hash) return null;
    if (url.protocol === 'https:' && /^[a-z0-9-]+\.supabase\.co$/.test(url.hostname) && !url.port) return url.origin;
    if (url.protocol === 'http:' && ['localhost', '127.0.0.1'].includes(url.hostname) && url.port === '54321') return url.origin;
  } catch { /* report invalid config to caller without printing the value */ }
  return null;
}

export function getPublicConfig(env: { PUBLIC_SUPABASE_URL?: string; PUBLIC_SUPABASE_ANON_KEY?: string }) {
  const url = supabaseOrigin(env.PUBLIC_SUPABASE_URL);
  const key = env.PUBLIC_SUPABASE_ANON_KEY;
  // Never serialize an elevated key into browser props, even when the .dev.vars entries were swapped.
  return url && key && classifySupabaseKey(key) === 'public' ? { url, key } : null;
}
