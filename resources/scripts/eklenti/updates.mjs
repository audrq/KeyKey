// Zen eklentisinin güncelleme bildirimi (Firefox'un updates.json biçimi).
// Yayın zinciri imzalı .xpi'nin yanına koyar. 1.25.2 ve öncesi eklentiler
// manifest.json'daki update_url ile en son yayındakini okur; 1.26.0'dan
// itibaren listelenen kanalda update_url yoktur, güncellemeler Mozilla'nın
// eklenti sitesinden gelir. Kullanım: node updates.mjs 1.23.0
// Tasarım: resources/docs/sifre-kaydetme.md, "Eklentinin kendini güncellemesi".
import { fileURLToPath } from 'node:url';

const ID = 'keykey@aaudraa.github.io';
const REPOSITORY = 'https://github.com/audrq/KeyKey';

export function updatesJson(version) {
  if (!/^\d+\.\d+\.\d+$/.test(version)) throw new Error(`Sürüm değil: ${version}`);
  return {
    addons: {
      [ID]: {
        updates: [
          {
            version,
            update_link: `${REPOSITORY}/releases/download/v${version}/keykey-zen-${version}.xpi`,
          },
        ],
      },
    },
  };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  process.stdout.write(JSON.stringify(updatesJson(process.argv[2] ?? ''), null, 2) + '\n');
}
