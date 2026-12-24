// Mozilla (AMO) tarafından imzalanmış Zen eklentisini AMO v5 API'sinden
// bekleyip indirir, SHA-256 özetini doğrular ve çıktıya atomik yazar.
//
// Kullanım:
//   AMO_JWT_ISSUER=... AMO_JWT_SECRET=... node imzali-al.mjs <sürüm> <çıktı.xpi> [dakika]
// [dakika]: en çok bekleme süresi (pozitif tam sayı); verilmezse 20.
// Çıkış kodu: 0 alındı; 44 sürüm Mozilla'da yok (404); 1 diğer hatalar.
//
// Yayın zinciri sürümü `web-ext sign --approval-timeout 0` ile yalnızca
// gönderir; onayı bekleyip imzalı dosyayı bu betik AMO v5 sürüm ayrıntısı uç
// noktasından alır. Sürüm Mozilla'ya daha önce gitmişse (iş yeniden
// çalıştırıldı; Mozilla aynı sürümü ikinci kez kabul etmez) yine buradan alınır.
// Listelenen ve listelenmeyen kanalda dosya durumu beklemede `unreviewed`,
// onaylanınca `public`, reddedilince ya da devre dışı kalınca `disabled`
// olur; yalnızca public olunca indirilir.
// Yalnızca Node yerleşik modüllerini kullanır (bağımlılıksız).

import { createHash, createHmac, randomBytes } from 'node:crypto';
import { mkdir, open, rename, rm } from 'node:fs/promises';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

export const AMO_ORIGIN = 'https://addons.mozilla.org';
export const ADDON_GUID = 'keykey@aaudraa.github.io';

const DEFAULT_TIMEOUT_MS = 20 * 60 * 1000;
const DEFAULT_POLL_INTERVAL_MS = 5_000;
const DEFAULT_INITIAL_BACKOFF_MS = 2_000;
const DEFAULT_MAX_BACKOFF_MS = 60_000;
const DEFAULT_JWT_EXPIRES_IN_SEC = 300;
const DEFAULT_REQUEST_TIMEOUT_MS = 30_000;
const MAX_REDIRECTS = 5;

const VERSION_PATTERN = /^\d+\.\d+\.\d+$/;
const SHA256_PATTERN = /^sha256:([0-9a-f]{64})$/i;
const REDIRECT_STATUSES = new Set([301, 302, 303, 307, 308]);
const REJECTED_FILE_STATUSES = new Set(['disabled', 'rejected', 'deleted']);
const WAITING_FILE_STATUSES = new Set(['unreviewed']);

class FatalError extends Error {}

// Sürüm Mozilla'da hiç yok: gönderim reddedildi ya da tamamlanmadı.
export class VersionNotFoundError extends Error {}
const VERSION_NOT_FOUND_EXIT_CODE = 44;

// Komut satırındaki isteğe bağlı bekleme süresi (dakika) → milisaniye.
export function parseTimeoutMinutes(value) {
  if (value === undefined) return DEFAULT_TIMEOUT_MS;
  if (!/^[1-9]\d*$/.test(value)) {
    throw new Error(`Geçersiz bekleme süresi (pozitif tam sayı dakika beklenir): '${value}'`);
  }
  return Number(value) * 60 * 1000;
}

async function discardBody(response) {
  try {
    await response?.body?.cancel?.();
  } catch {
    // Gövde zaten tüketilmiş veya kapanmış olabilir.
  }
}

function toBase64Url(value) {
  return Buffer.from(value, 'utf8').toString('base64url');
}

// AMO API v5 için kısa ömürlü (en çok 5 dakika) HS256 JWT üretir.
// Her istekte yeni bir rastgele jti ve güncel iat/exp kullanılır.
export function createJwt(issuer, secret, options = {}) {
  if (typeof issuer !== 'string' || issuer.length === 0) {
    throw new Error('AMO_JWT_ISSUER boş olamaz.');
  }
  if (typeof secret !== 'string' || secret.length === 0) {
    throw new Error('AMO_JWT_SECRET boş olamaz.');
  }

  const nowMs = options.nowMs ?? Date.now();
  const expiresInSec = options.expiresInSec ?? DEFAULT_JWT_EXPIRES_IN_SEC;
  if (!Number.isInteger(expiresInSec) || expiresInSec <= 0 || expiresInSec > 300) {
    throw new Error('JWT geçerlilik süresi 1 ile 300 saniye arasında tam sayı olmalıdır.');
  }

  const issuedAt = Math.floor(nowMs / 1000);
  const jti = options.jti ?? randomBytes(16).toString('hex');

  const header = toBase64Url(JSON.stringify({ alg: 'HS256', typ: 'JWT' }));
  const payload = toBase64Url(
    JSON.stringify({
      iss: issuer,
      jti,
      iat: issuedAt,
      exp: issuedAt + expiresInSec,
    }),
  );

  const signingInput = `${header}.${payload}`;
  const signature = createHmac('sha256', secret).update(signingInput).digest('base64url');
  return `${signingInput}.${signature}`;
}

export function parseSha256Hash(hashValue) {
  if (typeof hashValue !== 'string') {
    throw new Error('Mozilla geçerli bir SHA-256 özeti döndürmedi.');
  }
  const match = SHA256_PATTERN.exec(hashValue.trim());
  if (!match) {
    throw new FatalError('Mozilla desteklenmeyen veya geçersiz bir dosya özeti döndürdü.');
  }
  return match[1].toLowerCase();
}

function parseRetryAfterMs(headers) {
  const raw = headers?.get?.('retry-after');
  if (!raw) return 0;
  const seconds = Number(raw);
  if (Number.isFinite(seconds) && seconds > 0) {
    return Math.ceil(seconds * 1000);
  }
  return 0;
}

function isRetryableStatus(status) {
  return status === 429 || (status >= 500 && status <= 599);
}

function describeFatalHttpStatus(status, version, context) {
  if (status === 401) {
    return 'Mozilla kimlik doğrulaması reddedildi (HTTP 401); AMO_JWT_ISSUER ve AMO_JWT_SECRET değerlerini denetle.';
  }
  if (status === 403) {
    return 'Mozilla erişim izni vermedi (HTTP 403); API anahtarının bu eklentiye yetkili olduğundan emin ol.';
  }
  if (status === 404) {
    return context === 'download'
      ? `İmzalı eklenti dosyası bulunamadı (HTTP 404, sürüm ${version}).`
      : `Mozilla'da ${version} sürümü bulunamadı (HTTP 404).`;
  }
  return context === 'download'
    ? `İmzalı eklenti indirilemedi (HTTP ${status}).`
    : `Mozilla API isteği reddedildi (HTTP ${status}).`;
}

// Yetki başlığını yalnızca https://addons.mozilla.org kökenine gönderir.
// Yönlendirmeler elle izlenir; başka kökene geçilirse Authorization taşınmaz.
async function fetchWithSafeAuth(initialUrl, options) {
  const {
    issuer,
    secret,
    accept,
    fetchImpl,
    now,
    jwtExpiresInSec,
    requestTimeoutMs,
  } = options;

  let currentUrl;
  try {
    currentUrl = new URL(initialUrl);
  } catch {
    throw new FatalError('Geçersiz indirme adresi.');
  }
  if (currentUrl.protocol !== 'https:') {
    throw new FatalError(`Güvensiz indirme adresi reddedildi: ${currentUrl.protocol}`);
  }

  for (let hop = 0; hop <= MAX_REDIRECTS; hop += 1) {
    const headers = {
      'User-Agent': 'KeyKey-imzali-al/1',
    };
    if (accept) {
      headers.Accept = accept;
    }
    if (currentUrl.origin === AMO_ORIGIN) {
      const token = createJwt(issuer, secret, {
        nowMs: now(),
        expiresInSec: jwtExpiresInSec,
      });
      headers.Authorization = `JWT ${token}`;
    }

    let controller;
    let timerId;
    if (requestTimeoutMs > 0) {
      controller = new AbortController();
      timerId = setTimeout(() => controller.abort(), requestTimeoutMs);
    }

    let response;
    try {
      response = await fetchImpl(currentUrl.href, {
        method: 'GET',
        headers,
        redirect: 'manual',
        signal: controller?.signal,
      });
    } finally {
      if (timerId !== undefined) {
        clearTimeout(timerId);
      }
    }

    if (!REDIRECT_STATUSES.has(response.status)) {
      return response;
    }

    await discardBody(response);

    if (hop === MAX_REDIRECTS) {
      throw new FatalError('İndirme sırasında çok fazla yönlendirme oluştu.');
    }

    const location = response.headers?.get?.('location');
    if (!location) {
      throw new FatalError(`Yönlendirme yanıtında Location başlığı yok (HTTP ${response.status}).`);
    }

    let nextUrl;
    try {
      nextUrl = new URL(location, currentUrl);
    } catch {
      throw new FatalError('Geçersiz yönlendirme adresi.');
    }
    if (nextUrl.protocol !== 'https:') {
      throw new FatalError(`Güvensiz yönlendirme adresi reddedildi: ${nextUrl.protocol}`);
    }
    currentUrl = nextUrl;
  }

  throw new FatalError('İndirme sırasında çok fazla yönlendirme oluştu.');
}

async function waitBeforeRetry(waitMs, deadline, now, sleep, timeoutErrorMessage) {
  const remainingMs = deadline - now();
  if (remainingMs <= 0) {
    throw new Error(timeoutErrorMessage);
  }
  const actualSleepMs = Math.min(waitMs, remainingMs);
  await sleep(actualSleepMs);
  if (now() >= deadline) {
    throw new Error(timeoutErrorMessage);
  }
}

async function writeFileAtomically(outputPath, data) {
  const targetDir = path.dirname(outputPath);
  const targetName = path.basename(outputPath);
  await mkdir(targetDir, { recursive: true });

  const tempPath = path.join(
    targetDir,
    `.${targetName}.${process.pid}.${randomBytes(6).toString('hex')}.tmp`,
  );

  let handle;
  try {
    handle = await open(tempPath, 'wx');
    await handle.writeFile(data);
    await handle.sync();
    await handle.close();
    handle = undefined;
    await rename(tempPath, outputPath);
  } catch (err) {
    if (handle !== undefined) {
      await handle.close().catch(() => {});
    }
    await rm(tempPath, { force: true }).catch(() => {});
    throw err;
  }
}

function nextBackoffDelay(errorAttempt, initialBackoffMs, maxBackoffMs, retryAfterMs = 0) {
  const exponential = Math.min(
    maxBackoffMs,
    initialBackoffMs * 2 ** Math.max(0, errorAttempt - 1),
  );
  return Math.max(exponential, retryAfterMs);
}

async function waitForPublicFile(version, deadline, ctx) {
  const versionUrl = `${AMO_ORIGIN}/api/v5/addons/addon/${ADDON_GUID}/versions/v${version}/`;
  const timeoutMessage = `Süre doldu: ${version} sürümü belirlenen sürede Mozilla tarafından onaylanmadı.`;
  let consecutiveErrors = 0;

  while (true) {
    if (ctx.now() >= deadline) {
      throw new Error(timeoutMessage);
    }

    let response;
    try {
      response = await fetchWithSafeAuth(versionUrl, {
        ...ctx,
        accept: 'application/json',
      });
    } catch (err) {
      if (err instanceof FatalError) throw err;
      consecutiveErrors += 1;
      const delayMs = nextBackoffDelay(
        consecutiveErrors,
        ctx.initialBackoffMs,
        ctx.maxBackoffMs,
      );
      ctx.log(
        `Mozilla API isteği ağ hatasıyla düştü (${err?.name || 'Hata'}); ${Math.ceil(delayMs / 1000)} sn sonra yeniden denenecek.`,
      );
      await waitBeforeRetry(delayMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
      continue;
    }

    if (response.status === 200) {
      consecutiveErrors = 0;
      let data;
      try {
        data = await response.json();
      } catch {
        throw new Error('Mozilla API geçerli bir JSON yanıtı döndürmedi.');
      }

      if (data?.is_disabled === true) {
        throw new Error(`Mozilla'daki ${version} sürümü devre dışı bırakılmış.`);
      }

      const file = data?.file;
      if (file && typeof file === 'object') {
        const status = file.status;
        if (status === 'public') {
          if (typeof file.url !== 'string' || file.url.length === 0) {
            throw new Error('Mozilla onaylı sürüm için indirme adresi (file.url) döndürmedi.');
          }
          const expectedSha256 = parseSha256Hash(file.hash);
          return {
            url: file.url,
            expectedSha256,
          };
        }

        if (REJECTED_FILE_STATUSES.has(status)) {
          throw new Error(
            `Mozilla ${version} sürümünü reddetti veya devre dışı bıraktı (durum: ${status}).`,
          );
        }

        if (status && !WAITING_FILE_STATUSES.has(status)) {
          throw new Error(`Mozilla ${version} sürümü için beklenmeyen durum döndürdü: ${status}.`);
        }
      }

      ctx.log(
        `${version} sürümü henüz onay bekliyor (durum: ${file?.status ?? 'bilinmiyor'}); yeniden denetlenecek.`,
      );
      await waitBeforeRetry(ctx.pollIntervalMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
      continue;
    }

    if (isRetryableStatus(response.status)) {
      const retryAfterMs = parseRetryAfterMs(response.headers);
      await discardBody(response);
      consecutiveErrors += 1;
      const delayMs = nextBackoffDelay(
        consecutiveErrors,
        ctx.initialBackoffMs,
        ctx.maxBackoffMs,
        retryAfterMs,
      );
      ctx.log(
        `Mozilla API geçici hata döndürdü (HTTP ${response.status}); ${Math.ceil(delayMs / 1000)} sn sonra yeniden denenecek.`,
      );
      await waitBeforeRetry(delayMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
      continue;
    }

    await discardBody(response);
    const message = describeFatalHttpStatus(response.status, version, 'status');
    if (response.status === 404) throw new VersionNotFoundError(message);
    throw new Error(message);
  }
}

async function downloadAndVerify(fileInfo, version, deadline, ctx) {
  const timeoutMessage = `Süre doldu: ${version} sürümünün imzalı dosyası belirlenen sürede indirilemedi.`;
  let consecutiveErrors = 0;

  while (true) {
    if (ctx.now() >= deadline) {
      throw new Error(timeoutMessage);
    }

    let response;
    try {
      response = await fetchWithSafeAuth(fileInfo.url, {
        ...ctx,
        accept: 'application/x-xpinstall, application/octet-stream;q=0.9, */*;q=0.8',
      });
    } catch (err) {
      if (err instanceof FatalError) throw err;
      consecutiveErrors += 1;
      const delayMs = nextBackoffDelay(
        consecutiveErrors,
        ctx.initialBackoffMs,
        ctx.maxBackoffMs,
      );
      ctx.log(
        `İmzalı eklenti indirme ağ hatasıyla düştü (${err?.name || 'Hata'}); ${Math.ceil(delayMs / 1000)} sn sonra yeniden denenecek.`,
      );
      await waitBeforeRetry(delayMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
      continue;
    }

    if (response.status === 200) {
      let buffer;
      try {
        buffer = Buffer.from(await response.arrayBuffer());
      } catch (err) {
        consecutiveErrors += 1;
        const delayMs = nextBackoffDelay(
          consecutiveErrors,
          ctx.initialBackoffMs,
          ctx.maxBackoffMs,
        );
        ctx.log(
          `İmzalı eklenti okunurken ağ hatası oluştu (${err?.name || 'Hata'}); ${Math.ceil(delayMs / 1000)} sn sonra yeniden denenecek.`,
        );
        await waitBeforeRetry(delayMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
        continue;
      }

      if (buffer.length === 0) {
        throw new Error('İndirilen imzalı eklenti dosyası boş.');
      }

      const actualSha256 = createHash('sha256').update(buffer).digest('hex');
      if (actualSha256 !== fileInfo.expectedSha256) {
        throw new Error(
          `İndirilen dosyanın SHA-256 özeti uyuşmuyor (beklenen ${fileInfo.expectedSha256}, hesaplanan ${actualSha256}).`,
        );
      }

      return buffer;
    }

    if (isRetryableStatus(response.status)) {
      const retryAfterMs = parseRetryAfterMs(response.headers);
      await discardBody(response);
      consecutiveErrors += 1;
      const delayMs = nextBackoffDelay(
        consecutiveErrors,
        ctx.initialBackoffMs,
        ctx.maxBackoffMs,
        retryAfterMs,
      );
      ctx.log(
        `İmzalı eklenti indirme geçici hata döndürdü (HTTP ${response.status}); ${Math.ceil(delayMs / 1000)} sn sonra yeniden denenecek.`,
      );
      await waitBeforeRetry(delayMs, deadline, ctx.now, ctx.sleep, timeoutMessage);
      continue;
    }

    await discardBody(response);
    throw new Error(describeFatalHttpStatus(response.status, version, 'download'));
  }
}

export async function fetchSignedAddon({
  version,
  outputPath,
  issuer,
  secret,
  fetchImpl = fetch,
  now = () => Date.now(),
  sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
  log = (msg) => process.stderr.write(`${msg}\n`),
  timeoutMs = DEFAULT_TIMEOUT_MS,
  pollIntervalMs = DEFAULT_POLL_INTERVAL_MS,
  initialBackoffMs = DEFAULT_INITIAL_BACKOFF_MS,
  maxBackoffMs = DEFAULT_MAX_BACKOFF_MS,
  jwtExpiresInSec = DEFAULT_JWT_EXPIRES_IN_SEC,
  requestTimeoutMs = DEFAULT_REQUEST_TIMEOUT_MS,
}) {
  if (typeof version !== 'string' || !VERSION_PATTERN.test(version)) {
    throw new Error(`Geçersiz sürüm biçimi (beklenen X.Y.Z): ${version}`);
  }
  if (typeof outputPath !== 'string' || outputPath.trim().length === 0) {
    throw new Error('Çıktı dosya yolu boş olamaz.');
  }
  if (typeof issuer !== 'string' || issuer.length === 0) {
    throw new Error('AMO_JWT_ISSUER ortam değişkeni tanımlı değil.');
  }
  if (typeof secret !== 'string' || secret.length === 0) {
    throw new Error('AMO_JWT_SECRET ortam değişkeni tanımlı değil.');
  }
  if (!Number.isFinite(timeoutMs) || timeoutMs <= 0) {
    throw new Error('Bekleme süresi pozitif bir sayı olmalıdır.');
  }

  const ctx = {
    issuer,
    secret,
    fetchImpl,
    now,
    sleep,
    log,
    pollIntervalMs,
    initialBackoffMs,
    maxBackoffMs,
    jwtExpiresInSec,
    requestTimeoutMs,
  };

  const deadline = now() + timeoutMs;
  const fileInfo = await waitForPublicFile(version, deadline, ctx);
  const xpiBuffer = await downloadAndVerify(fileInfo, version, deadline, ctx);
  await writeFileAtomically(outputPath, xpiBuffer);
  log(`İmzalı eklenti doğrulandı ve yazıldı: ${outputPath} (${xpiBuffer.length} bayt).`);

  return {
    outputPath,
    sha256: fileInfo.expectedSha256,
    bytes: xpiBuffer.length,
  };
}

async function main() {
  const [version, outputPath, minutes] = process.argv.slice(2);
  if (!version || !outputPath) {
    process.stderr.write('Kullanım: node imzali-al.mjs <sürüm> <çıktı.xpi> [dakika]\n');
    process.exitCode = 1;
    return;
  }

  try {
    await fetchSignedAddon({
      version,
      outputPath,
      issuer: process.env.AMO_JWT_ISSUER ?? '',
      secret: process.env.AMO_JWT_SECRET ?? '',
      timeoutMs: parseTimeoutMinutes(minutes),
    });
  } catch (err) {
    process.stderr.write(`HATA: ${err instanceof Error ? err.message : String(err)}\n`);
    process.exitCode = err instanceof VersionNotFoundError ? VERSION_NOT_FOUND_EXIT_CODE : 1;
  }
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  await main();
}
