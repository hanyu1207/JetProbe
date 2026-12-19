import assert from 'node:assert/strict';
import { test } from 'node:test';
import { classifySupabaseKey, getPublicConfig, supabaseOrigin } from '../src/lib/supabase/config.ts';
import { checkDatabase } from '../scripts/check-dev-db.mjs';

// Synthetic values only. The role inspection classifies keys, never authenticates them.
const jwt = (role) => `e30.${Buffer.from(JSON.stringify({ role })).toString('base64url')}.signature`;
const env = {
  PUBLIC_SUPABASE_URL: 'https://jetprobe-test.supabase.co',
  PUBLIC_SUPABASE_ANON_KEY: 'sb_publishable_synthetic',
  SUPABASE_SERVICE_ROLE_KEY: 'sb_secret_synthetic',
};
test('modern and legacy key classes are separate; user JWTs and placeholders rejected', () => {
  assert.equal(classifySupabaseKey('sb_publishable_synthetic'), 'public');
  assert.equal(classifySupabaseKey('sb_secret_synthetic'), 'server');
  assert.equal(classifySupabaseKey(jwt('anon')), 'public');
  assert.equal(classifySupabaseKey(jwt('service_role')), 'server');
  assert.equal(classifySupabaseKey(jwt('authenticated')), null);
  assert.equal(classifySupabaseKey('YOUR_SERVER_ONLY_SECRET_KEY'), null);
});
test('no elevated key goes into public config, even when variables are swapped', () => {
  assert.equal(getPublicConfig({ ...env, PUBLIC_SUPABASE_ANON_KEY: env.SUPABASE_SERVICE_ROLE_KEY }), null);
  assert.equal(getPublicConfig({ ...env, PUBLIC_SUPABASE_ANON_KEY: jwt('service_role') }), null);
  assert.deepEqual(getPublicConfig(env), { url: env.PUBLIC_SUPABASE_URL, key: env.PUBLIC_SUPABASE_ANON_KEY });
});
test('origin rejects lookalikes, paths, credentials, cleartext cloud and arbitrary hosts', () => {
  for (const url of ['https://fake.supabase.co.evil.test','https://user:pass@test.supabase.co','http://test.supabase.co','https://test.supabase.co/other','https://test.supabase.co?x=1','https://other.test','http://127.0.0.1:1234']) {
    assert.equal(supabaseOrigin(url), null);
  }
  assert.equal(supabaseOrigin('http://127.0.0.1:54321/'), 'http://127.0.0.1:54321');
  assert.equal(supabaseOrigin(env.PUBLIC_SUPABASE_URL), env.PUBLIC_SUPABASE_URL);
});
test('invalid or swapped config causes no network requests', async () => {
  let calls = 0;
  const results = await checkDatabase({ ...env, SUPABASE_SERVICE_ROLE_KEY: env.PUBLIC_SUPABASE_ANON_KEY }, () => { calls++; });
  assert.equal(calls, 0);
  assert.equal(results[0].ok, false);
});
test('all probes use GET, block redirects, send correct key, and accept expected private denial', async () => {
  let calls = 0;
  const results = await checkDatabase(env, async (url, options) => {
    calls++;
    assert.ok(url.startsWith(env.PUBLIC_SUPABASE_URL+'/rest/v1/'));
    assert.equal(options.method, 'GET');
    assert.equal(options.redirect, 'error');
    assert.equal(options.headers.Authorization, undefined);
    const elevated = options.headers.apikey === env.SUPABASE_SERVICE_ROLE_KEY;
    if (url.includes('/admin_users') || url.includes('/inquiries') || url.includes('select=storage_path')) {
      if (!elevated) return new Response('', { status: 403 });
    }
    return Response.json([{ id: 'synthetic' }]);
  });
  assert.equal(calls, 11);
  assert.equal(results.length, 12);
  assert.ok(results.every(row => row.ok));
});
test('a readable private endpoint and absent admin or seeds fail readiness', async () => {
  const results = await checkDatabase(env, async () => Response.json([]));
  assert.equal(results.filter(row => !row.ok).length, 6);
});
test('legacy JWT uses Authorization; network errors never echo secret keys', async () => {
  const legacy = { ...env, PUBLIC_SUPABASE_ANON_KEY: jwt('anon'), SUPABASE_SERVICE_ROLE_KEY: jwt('service_role') };
  const results = await checkDatabase(legacy, async (_url, opts) => {
    assert.equal(opts.headers.Authorization, `Bearer ${opts.headers.apikey}`);
    throw new Error(`synthetic failure with ${legacy.SUPABASE_SERVICE_ROLE_KEY}`);
  });
  assert.equal(results.filter(row => row.ok).length, 1);
  assert.ok(!JSON.stringify(results).includes(legacy.SUPABASE_SERVICE_ROLE_KEY));
});
