import { defineConfig } from 'cf/config';

export default defineConfig({
  worker: {
    name: 'test-fixture-website',
    compatibilityDate: '2026-12-16',
  },
});
