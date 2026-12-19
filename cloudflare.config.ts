import { bindings, defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'test-fixture-website',
    compatibilityDate: '2026-12-16',
    // cf loads the declared bindings from .dev.vars in local development.
    // Store values only in the ignored local file or deployed Worker secrets.
    env: {
      PUBLIC_SUPABASE_URL: bindings.secret(),
      PUBLIC_SUPABASE_ANON_KEY: bindings.secret(),
      SUPABASE_SERVICE_ROLE_KEY: bindings.secret(),
      TURNSTILE_SECRET_KEY: bindings.secret(),
      PUBLIC_TURNSTILE_SITE_KEY: bindings.secret(),
    },
  },
});
