import { defineConfig } from 'astro/config';

export default defineConfig({
  site: 'https://keykey.audrqq.com',
  vite: { build: { assetsInlineLimit: 0 } },
  devToolbar: { enabled: false },
});
