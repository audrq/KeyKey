import sharp from 'sharp';
import { fileURLToPath } from 'node:url';

const satirlarTr = '8f3a  kasa  9c2e  parola  4d7b  2FA  a1e6  kart  7b0c  passkey  f5d9  not  3e8a  anahtar  ';
const satirlarEn = '8f3a  vault  9c2e  password  4d7b  2FA  a1e6  card  7b0c  passkey  f5d9  note  3e8a  key  ';

function duvar(satir) {
  return Array.from({ length: 30 }, (_, i) =>
    `<text x="${-((i * 137) % 600)}" y="${i * 22 + 9}">${satir.repeat(3)}</text>`
  ).join('');
}

function svgUret({ satir, baslik, alt }) {
  return `<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="630">
  <rect width="1200" height="630" fill="#131313"/>
  <defs>
    <g id="alan" font-family="Consolas, Menlo, monospace" font-size="13">${duvar(satir)}</g>
    <radialGradient id="isik" gradientUnits="userSpaceOnUse" cx="950" cy="315" r="360">
      <stop stop-color="#ff7a3a"/>
      <stop offset="1" stop-color="#252322"/>
    </radialGradient>
    <radialGradient id="parilti" gradientUnits="userSpaceOnUse" cx="960" cy="315" r="240">
      <stop stop-color="#ff7a3a" stop-opacity="0.22"/>
      <stop offset="0.55" stop-color="#ff7a3a" stop-opacity="0.06"/>
      <stop offset="1" stop-color="#131313" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="golge" cx="38%" cy="50%" r="55%">
      <stop stop-color="#131313"/>
      <stop offset="0.65" stop-color="#131313" stop-opacity="0.92"/>
      <stop offset="1" stop-color="#131313" stop-opacity="0"/>
    </radialGradient>
  </defs>
  <use href="#alan" fill="url(#isik)"/>
  <rect width="1200" height="630" fill="url(#golge)"/>
  <rect width="1200" height="630" fill="url(#parilti)"/>

  <!-- Sağda doğrudan koyu zeminde KeyKey simgesi -->
  <g transform="translate(866 221) scale(1.88)">
    <path fill="#ff7a3a" d="M24 14h16v30l28-30h20L57 47l33 39H69L46 58l-6 6v22H24z"/>
  </g>

  <!-- Solda marka + vaat -->
  <g transform="translate(88 150)">
    <g transform="translate(0 0) scale(0.46)">
      <path fill="#ff7a3a" d="M24 14h16v30l28-30h20L57 47l33 39H69L46 58l-6 6v22H24z"/>
    </g>
    <text x="58" y="38" fill="#efe9e2" font-family="Segoe UI, system-ui, sans-serif" font-size="42" font-weight="600" letter-spacing="-1.2">KeyKey</text>
    <rect x="206" y="4" width="4" height="38" fill="#ff5a1f"/>

    <text x="0" y="148" fill="#efe9e2" font-family="Segoe UI, system-ui, sans-serif" font-size="56" font-weight="600" letter-spacing="-1.8">${baslik}</text>
    <text x="0" y="212" fill="#c5bfb8" font-family="Segoe UI, system-ui, sans-serif" font-size="25">${alt}</text>
    <text x="0" y="318" fill="#aaa49d" font-family="Consolas, Menlo, monospace" font-size="20">audrqq.com/keykey</text>
  </g>
</svg>`;
}

const hedefler = [
  {
    dosya: '../public/paylasim-tr.png',
    satir: satirlarTr,
    baslik: 'Kasan sende. Anahtarı da.',
    alt: 'Hesap yok · Sunucu yok · Reklam yok · Ücretsiz',
  },
  {
    dosya: '../public/paylasim-en.png',
    satir: satirlarEn,
    baslik: 'Your vault. Your key.',
    alt: 'No account · No server · No ads · Free',
  },
];

for (const h of hedefler) {
  const yol = fileURLToPath(new URL(h.dosya, import.meta.url));
  await sharp(Buffer.from(svgUret(h))).png().toFile(yol);
  console.log(`[og] Üretildi: ${h.dosya}`);
}
