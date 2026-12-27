import { createHash } from 'node:crypto';
import { createWriteStream } from 'node:fs';
import { access, mkdir, readdir, rename, stat, unlink, writeFile } from 'node:fs/promises';
import { createReadStream } from 'node:fs';
import { pipeline } from 'node:stream/promises';
import { fileURLToPath } from 'node:url';
import path from 'node:path';

const API_URL = 'https://api.github.com/repos/audrq/KeyKey/releases/latest';
const SITE_DIR = path.resolve(fileURLToPath(new URL('..', import.meta.url)));
const INDIR_DIR = path.join(SITE_DIR, 'public', 'indir');
const PUBLIC_SURUM_PATH = path.join(INDIR_DIR, 'surum.json');
const REDIRECTS_PATH = path.join(SITE_DIR, 'public', '_redirects');
const SURUM_PATH = path.join(SITE_DIR, 'src', 'veri', 'surum.json');

async function sha256Dosya(dosyaYolu) {
  const hash = createHash('sha256');
  await pipeline(createReadStream(dosyaYolu), hash);
  return hash.digest('hex').toLowerCase();
}

function boyutBicimle(bayt, dil) {
  const mb = bayt / (1024 * 1024);
  const sayi = mb.toFixed(1);
  return dil === 'tr' ? `${sayi.replace('.', ',')} MB` : `${sayi} MB`;
}

async function main() {
  if (process.env.KURUCU_ATLA === '1') {
    await Promise.all([
      access(SURUM_PATH),
      access(PUBLIC_SURUM_PATH),
      access(REDIRECTS_PATH),
    ]);
    console.log('[kurucu] KURUCU_ATLA=1; üretilen dosyalar doğrulandı.');
    return;
  }

  const headers = {
    Accept: 'application/vnd.github+json',
    'User-Agent': 'keykey-site-build',
  };
  if (process.env.GITHUB_TOKEN) {
    headers.Authorization = `Bearer ${process.env.GITHUB_TOKEN}`;
  }

  const res = await fetch(API_URL, { headers });
  if (!res.ok) {
    throw new Error(`GitHub API isteği başarısız oldu: HTTP ${res.status} ${res.statusText}`);
  }
  const yayin = await res.json();
  const etiket = String(yayin.tag_name || '').trim();
  const surum = etiket.replace(/^v/i, '');
  if (!/^\d+\.\d+\.\d+$/.test(surum)) {
    throw new Error(`Beklenmeyen sürüm etiketi: "${etiket}"`);
  }

  const beklenenAd = `KeyKey-${surum}-windows-x64-kurulum.exe`;
  const varlik = (yayin.assets || []).find((a) => a.name === beklenenAd);
  if (!varlik) {
    throw new Error(`Son yayında (${etiket}) "${beklenenAd}" bulunamadı.`);
  }

  const digest = String(varlik.digest || '');
  const eslesme = /^sha256:([a-f0-9]{64})$/i.exec(digest);
  if (!eslesme) {
    throw new Error(`"${beklenenAd}" için geçerli sha256 digest bulunamadı: "${digest}"`);
  }
  const beklenenSha = eslesme[1].toLowerCase();

  await mkdir(INDIR_DIR, { recursive: true });
  await mkdir(path.dirname(SURUM_PATH), { recursive: true });

  const hedefYol = path.join(INDIR_DIR, beklenenAd);
  let hazir = false;

  try {
    const bilgi = await stat(hedefYol);
    if (bilgi.isFile() && bilgi.size === varlik.size) {
      const mevcutSha = await sha256Dosya(hedefYol);
      if (mevcutSha === beklenenSha) {
        hazir = true;
        console.log(`[kurucu] ${beklenenAd} zaten güncel ve doğrulandı.`);
      }
    }
  } catch {
    // Dosya yok; aşağıda indirilecek.
  }

  if (!hazir) {
    console.log(`[kurucu] İndiriliyor: ${beklenenAd} (${boyutBicimle(varlik.size, 'en')})...`);
    const indirme = await fetch(varlik.browser_download_url, {
      headers: { 'User-Agent': 'keykey-site-build' },
      redirect: 'follow',
    });
    if (!indirme.ok || !indirme.body) {
      throw new Error(`Kurucu indirilemedi: HTTP ${indirme.status} ${indirme.statusText}`);
    }

    const geciciYol = `${hedefYol}.tmp`;
    await pipeline(indirme.body, createWriteStream(geciciYol));

    const gercekSha = await sha256Dosya(geciciYol);
    if (gercekSha !== beklenenSha) {
      await unlink(geciciYol).catch(() => {});
      throw new Error(
        `SHA-256 uyuşmuyor!\nBeklenen: ${beklenenSha}\nAlınan:   ${gercekSha}`,
      );
    }
    await rename(geciciYol, hedefYol);
    console.log(`[kurucu] Doğrulandı: sha256:${gercekSha}`);
  }

  // Eski sürüm kurucularını temizle
  const dosyalar = await readdir(INDIR_DIR);
  for (const ad of dosyalar) {
    if (ad !== beklenenAd && ad.endsWith('.exe')) {
      await unlink(path.join(INDIR_DIR, ad)).catch(() => {});
    }
  }

  const veri = {
    surum,
    dosya: beklenenAd,
    boyut: varlik.size,
    boyutTr: boyutBicimle(varlik.size, 'tr'),
    boyutEn: boyutBicimle(varlik.size, 'en'),
    sha256: beklenenSha,
    tarih: String(yayin.published_at || '').slice(0, 10),
  };

  // Windows uygulamasının okuduğu sürüm bilgisi: yalnızca 4 alan.
  const istemciVeri = {
    surum,
    dosya: beklenenAd,
    boyut: varlik.size,
    sha256: beklenenSha,
  };

  const yonlendirmeler = [
    '/keykey /keykey/ 301',
    `/keykey/indir/windows /keykey/indir/${beklenenAd} 302`,
  ].join('\n') + '\n';

  await writeFile(SURUM_PATH, `${JSON.stringify(veri, null, 2)}\n`, 'utf8');
  await writeFile(PUBLIC_SURUM_PATH, `${JSON.stringify(istemciVeri, null, 2)}\n`, 'utf8');
  await writeFile(REDIRECTS_PATH, yonlendirmeler, 'utf8');
  console.log(`[kurucu] Yazıldı: src/veri/surum.json, public/indir/surum.json ve public/_redirects (v${surum}).`);
}

main().catch((hata) => {
  console.error('[kurucu] Hata:', hata.message);
  process.exit(1);
});
