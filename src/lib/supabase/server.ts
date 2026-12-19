import { createServerClient, parseCookieHeader } from '@supabase/ssr';
import { createClient } from '@supabase/supabase-js';
import type { APIContext } from 'astro';
import { getRuntimeEnv, type RuntimeEnv } from './runtime';

function requirePublicConfig(env: RuntimeEnv) {
  if (!env.PUBLIC_SUPABASE_URL || !env.PUBLIC_SUPABASE_ANON_KEY) {
    throw new Error('Supabase public environment variables are not configured.');
  }
}

export function createUserServerClient(context: Pick<APIContext, 'cookies' | 'request'>) {
  const env = getRuntimeEnv();
  requirePublicConfig(env);

  return createServerClient(env.PUBLIC_SUPABASE_URL!, env.PUBLIC_SUPABASE_ANON_KEY!, {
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
  if (!env.PUBLIC_SUPABASE_URL || !env.SUPABASE_SERVICE_ROLE_KEY) {
    throw new Error('Supabase server-only environment variables are not configured.');
  }

  return createClient(env.PUBLIC_SUPABASE_URL, env.SUPABASE_SERVICE_ROLE_KEY, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}
