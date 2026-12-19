import { createServerClient, parseCookieHeader } from '@supabase/ssr';
import { createClient } from '@supabase/supabase-js';
import type { APIContext } from 'astro';
import { getRuntimeEnv, type RuntimeEnv } from './runtime';

import { classifySupabaseKey, getPublicConfig, supabaseOrigin } from './config';

export function createUserServerClient(context: Pick<APIContext, 'cookies' | 'request'>) {
  const env = getRuntimeEnv();
  const config = getPublicConfig(env);
  if (!config) throw new Error('Supabase public environment variables are invalid or missing.');

  return createServerClient(config.url, config.key, {
    cookies: {
      getAll() {
        // Astro exposes individual cookies, not a getAll() method.
        return parseCookieHeader(context.request.headers.get('Cookie') ?? '')
          .filter((cookie): cookie is { name: string; value: string } => typeof cookie.value === 'string');
      },
      setAll(cookiesToSet) {
        cookiesToSet.forEach(({ name, value, options }) => {
          context.cookies.set(name, value, options);
        });
      },
    },
  });
}

export function createServiceSupabaseClient(env: RuntimeEnv) {
  const url = supabaseOrigin(env.PUBLIC_SUPABASE_URL);
  const key = env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key || classifySupabaseKey(key) !== 'server') {
    throw new Error('Supabase server-only environment variables are not configured.');
  }

  return createClient(url, key, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}
