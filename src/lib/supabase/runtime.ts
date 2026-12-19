import { env } from 'cloudflare:workers';
import { getPublicConfig } from './config';

export type RuntimeEnv = {
  PUBLIC_SUPABASE_URL?: string;
  PUBLIC_SUPABASE_ANON_KEY?: string;
  SUPABASE_SERVICE_ROLE_KEY?: string;
  TURNSTILE_SECRET_KEY?: string;
  PUBLIC_TURNSTILE_SITE_KEY?: string;
};

export function getRuntimeEnv(): RuntimeEnv {
  return env as RuntimeEnv;
}

export function hasPublicSupabaseConfig(runtimeEnv: RuntimeEnv): boolean {
  return Boolean(getPublicConfig(runtimeEnv));
}
