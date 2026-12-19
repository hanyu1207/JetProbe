import { createClient } from '@supabase/supabase-js';
import type { RuntimeEnv } from './runtime';
import { getPublicConfig } from './config';

export function createPublicSupabaseClient(env: RuntimeEnv) {
  const config = getPublicConfig(env);
  if (!config) return null;

  return createClient(config.url, config.key, {
    auth: {
      persistSession: false,
      autoRefreshToken: false,
      detectSessionInUrl: false,
    },
  });
}
