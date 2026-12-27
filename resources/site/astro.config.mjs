import { copyFile, rm, unlink } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { defineConfig } from 'astro/config';

const distKok = fileURLToPath(new URL('./dist', import.meta.url));
const distKeykey = path.join(distKok, 'keykey');

const cloudflareKokDosyalari = {
  name: 'cloudflare-kok-dosyalari',
  hooks: {
    'astro:build:start': async () => {
      await rm(distKok, { recursive: true, force: true });
    },
    'astro:build:done': async () => {
      for (const ad of ['_headers', '_redirects']) {
        const kaynak = path.join(distKeykey, ad);
        const hedef = path.join(distKok, ad);
        await copyFile(kaynak, hedef);
        await unlink(kaynak);
      }
    },
  },
};

export default defineConfig({
  site: 'https://audrqq.com',
  base: '/keykey',
  trailingSlash: 'always',
  outDir: './dist/keykey',
  integrations: [cloudflareKokDosyalari],
  vite: { build: { assetsInlineLimit: 0 } },
  devToolbar: { enabled: false },
});
