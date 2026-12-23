// imzali-al.mjs birim testleri (sahte fetch ve sahte saat; ağa çıkmaz).
import test from 'node:test';
import assert from 'node:assert/strict';
import { createHash, createHmac } from 'node:crypto';
import { mkdtemp, readdir, readFile, rm } from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { spawnSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import {
  ADDON_GUID,
  AMO_ORIGIN,
  createJwt,
  fetchSignedAddon,
  parseTimeoutMinutes,
  VersionNotFoundError,
} from './imzali-al.mjs';

const TEST_ISSUER = 'user:123456:789';
const TEST_SECRET = 'deneme-gizli-anahtar-0123456789abcdef';
const VERSION_URL = `${AMO_ORIGIN}/api/v5/addons/addon/${ADDON_GUID}/versions/v1.24.2/`;

function createFakeClock(startMs = 1_700_000_000_000) {
  let currentMs = startMs;
  const sleeps = [];
  return {
    now: () => currentMs,
    sleep: async (ms) => {
      sleeps.push(ms);
      currentMs += ms;
    },
    sleeps,
  };
}

function sha256Hex(buffer) {
  return createHash('sha256').update(buffer).digest('hex');
}

function jsonResponse(status, body, headers = {}) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json', ...headers },
  });
}

function binaryResponse(status, buffer, headers = {}) {
  return new Response(buffer, { status, headers });
}

function redirectResponse(status, location) {
  return new Response(null, {
    status,
    headers: { location },
  });
}

async function withTempDir(fn) {
  const dir = await mkdtemp(path.join(os.tmpdir(), 'keykey-imzali-al-'));
  try {
    await fn(dir);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
}

test('JWT HS256 imzası, alanları ve <= 5 dk geçerlilik süresi', () => {
  const nowMs = 1_700_000_123_456;
  const token1 = createJwt(TEST_ISSUER, TEST_SECRET, { nowMs });
  const token2 = createJwt(TEST_ISSUER, TEST_SECRET, { nowMs });

  const parts = token1.split('.');
  assert.equal(parts.length, 3);
  const [headerB64, payloadB64, sigB64] = parts;

  const header = JSON.parse(Buffer.from(headerB64, 'base64url').toString('utf8'));
  const payload = JSON.parse(Buffer.from(payloadB64, 'base64url').toString('utf8'));

  assert.deepEqual(header, { alg: 'HS256', typ: 'JWT' });
  assert.equal(payload.iss, TEST_ISSUER);
  assert.equal(typeof payload.jti, 'string');
  assert.ok(payload.jti.length >= 16);
  assert.equal(payload.iat, Math.floor(nowMs / 1000));
  assert.ok(payload.exp > payload.iat);
  assert.ok(payload.exp - payload.iat <= 300);

  const expectedSig = createHmac('sha256', TEST_SECRET)
    .update(`${headerB64}.${payloadB64}`)
    .digest('base64url');
  assert.equal(sigB64, expectedSig);

  // Her çağrıda farklı rastgele jti üretilir.
  const payload2 = JSON.parse(Buffer.from(token2.split('.')[1], 'base64url').toString('utf8'));
  assert.notEqual(payload.jti, payload2.jti);

  // 5 dakikadan uzun süre reddedilir.
  assert.throws(() => createJwt(TEST_ISSUER, TEST_SECRET, { expiresInSec: 301 }));
  assert.throws(() => createJwt(TEST_ISSUER, TEST_SECRET, { expiresInSec: 0 }));
});

test('onay bekleyip public olunca indirir, doğrular ve atomik yazar', async () => {
  await withTempDir(async (dir) => {
    const outputPath = path.join(dir, 'alt', 'keykey-zen-1.24.2.xpi');
    const xpiBytes = Buffer.from('PK\x03\x04sahte-imzali-eklenti-icerigi');
    const expectedHash = sha256Hex(xpiBytes);
    const fileUrl = `${AMO_ORIGIN}/firefox/downloads/file/999/keykey-1.24.2.xpi`;

    const clock = createFakeClock();
    const seenRequests = [];
    const seenJtis = new Set();
    const logs = [];
    let statusCalls = 0;

    const fetchImpl = async (url, init) => {
      seenRequests.push({ url, headers: init.headers, redirect: init.redirect });
      const auth = init.headers.Authorization;
      assert.ok(auth && auth.startsWith('JWT '));
      const jwt = auth.slice(4);
      const payload = JSON.parse(Buffer.from(jwt.split('.')[1], 'base64url').toString('utf8'));
      seenJtis.add(payload.jti);

      if (url === VERSION_URL) {
        statusCalls += 1;
        if (statusCalls < 3) {
          return jsonResponse(200, {
            version: '1.24.2',
            file: { status: 'unreviewed', url: fileUrl, hash: `sha256:${expectedHash}` },
          });
        }
        return jsonResponse(200, {
          version: '1.24.2',
          file: { status: 'public', url: fileUrl, hash: `sha256:${expectedHash}` },
        });
      }

      if (url === fileUrl) {
        return binaryResponse(200, xpiBytes);
      }

      throw new Error(`Beklenmeyen URL: ${url}`);
    };

    const result = await fetchSignedAddon({
      version: '1.24.2',
      outputPath,
      issuer: TEST_ISSUER,
      secret: TEST_SECRET,
      fetchImpl,
      now: clock.now,
      sleep: clock.sleep,
      log: (m) => logs.push(m),
      pollIntervalMs: 5_000,
      requestTimeoutMs: 0,
    });

    assert.equal(statusCalls, 3);
    assert.equal(seenRequests.length, 4);
    assert.equal(seenJtis.size, 4); // Her istekte yeni JWT.
    assert.deepEqual(clock.sleeps, [5_000, 5_000]);
    assert.equal(result.sha256, expectedHash);
    assert.equal(result.bytes, xpiBytes.length);

    const written = await readFile(outputPath);
    assert.deepEqual(written, xpiBytes);

    // Geçici dosya bırakılmaz.
    const filesInDir = await readdir(path.dirname(outputPath));
    assert.deepEqual(filesInDir, ['keykey-zen-1.24.2.xpi']);

    // Çıktılarda sır veya JWT geçmez.
    const allLogs = logs.join('\n');
    assert.ok(!allLogs.includes(TEST_SECRET));
    assert.ok(!allLogs.includes(TEST_ISSUER));
  });
});

test('ağ hatası, 5xx ve 429 durumlarında artan bekleme ile yeniden dener', async () => {
  await withTempDir(async (dir) => {
    const outputPath = path.join(dir, 'keykey-zen-1.24.2.xpi');
    const xpiBytes = Buffer.from('imzali-veri');
    const expectedHash = sha256Hex(xpiBytes);
    const fileUrl = `${AMO_ORIGIN}/firefox/downloads/file/1000/keykey.xpi`;

    const clock = createFakeClock();
    let step = 0;

    const fetchImpl = async (url) => {
      step += 1;
      if (url === VERSION_URL) {
        if (step === 1) throw new TypeError('fetch failed');
        if (step === 2) return jsonResponse(503, { detail: 'geçici' });
        if (step === 3) return jsonResponse(429, { detail: 'hız sınırı' }, { 'retry-after': '10' });
        return jsonResponse(200, {
          file: { status: 'public', url: fileUrl, hash: `sha256:${expectedHash}` },
        });
      }
      if (url === fileUrl) {
        if (step === 5) throw new TypeError('fetch failed');
        return binaryResponse(200, xpiBytes);
      }
      throw new Error(`Beklenmeyen URL: ${url}`);
    };

    await fetchSignedAddon({
      version: '1.24.2',
      outputPath,
      issuer: TEST_ISSUER,
      secret: TEST_SECRET,
      fetchImpl,
      now: clock.now,
      sleep: clock.sleep,
      log: () => {},
      initialBackoffMs: 2_000,
      maxBackoffMs: 60_000,
      requestTimeoutMs: 0,
    });

    // 1. hata: 2 sn, 2. hata: 4 sn, 3. hata (429 Retry-After: 10): 10 sn,
    // indirme 1. hata: 2 sn.
    assert.deepEqual(clock.sleeps, [2_000, 4_000, 10_000, 2_000]);
    assert.deepEqual(await readFile(outputPath), xpiBytes);
  });
});

test('SHA-256 uyuşmazlığında hata verir ve çıktı dosyasını yazmaz', async () => {
  await withTempDir(async (dir) => {
    const outputPath = path.join(dir, 'keykey-zen-1.24.2.xpi');
    const fileUrl = `${AMO_ORIGIN}/firefox/downloads/file/1001/keykey.xpi`;
    const wrongHash = '0'.repeat(64);

    const fetchImpl = async (url) => {
      if (url === VERSION_URL) {
        return jsonResponse(200, {
          file: { status: 'public', url: fileUrl, hash: `sha256:${wrongHash}` },
        });
      }
      return binaryResponse(200, Buffer.from('bozuk-veri'));
    };

    await assert.rejects(
      () =>
        fetchSignedAddon({
          version: '1.24.2',
          outputPath,
          issuer: TEST_ISSUER,
          secret: TEST_SECRET,
          fetchImpl,
          now: () => 1_700_000_000_000,
          sleep: async () => {},
          log: () => {},
          requestTimeoutMs: 0,
        }),
      /SHA-256 özeti uyuşmuyor/,
    );

    const files = await readdir(dir);
    assert.deepEqual(files, []);
  });
});

test('401, 403, 404 ve reddedilmiş durumda yeniden denemeden hemen çıkar', async () => {
  const cases = [
    { status: 401, pattern: /401/ },
    { status: 403, pattern: /403/ },
    { status: 404, pattern: /404/ },
  ];

  for (const { status, pattern } of cases) {
    let calls = 0;
    const clock = createFakeClock();
    await assert.rejects(
      () =>
        fetchSignedAddon({
          version: '1.24.2',
          outputPath: path.join(os.tmpdir(), 'yazilmayacak.xpi'),
          issuer: TEST_ISSUER,
          secret: TEST_SECRET,
          fetchImpl: async () => {
            calls += 1;
            return jsonResponse(status, { detail: 'reddedildi' });
          },
          now: clock.now,
          sleep: clock.sleep,
          log: () => {},
          requestTimeoutMs: 0,
        }),
      pattern,
    );
    assert.equal(calls, 1);
    assert.deepEqual(clock.sleeps, []);
  }

  // Reddedilmiş / devre dışı sürüm (file.status === 'disabled') hemen çıkar.
  let disabledCalls = 0;
  await assert.rejects(
    () =>
      fetchSignedAddon({
        version: '1.24.2',
        outputPath: path.join(os.tmpdir(), 'yazilmayacak.xpi'),
        issuer: TEST_ISSUER,
        secret: TEST_SECRET,
        fetchImpl: async () => {
          disabledCalls += 1;
          return jsonResponse(200, {
            file: { status: 'disabled', url: `${AMO_ORIGIN}/x.xpi`, hash: `sha256:${'a'.repeat(64)}` },
          });
        },
        now: () => 1_700_000_000_000,
        sleep: async () => {
          throw new Error('uyumamalıydı');
        },
        log: () => {},
        requestTimeoutMs: 0,
      }),
    /reddetti veya devre dışı/,
  );
  assert.equal(disabledCalls, 1);
});

test('bekleme süresi dolduğunda anlaşılır hatayla çıkar', async () => {
  const clock = createFakeClock();
  let calls = 0;

  await assert.rejects(
    () =>
      fetchSignedAddon({
        version: '1.24.2',
        outputPath: path.join(os.tmpdir(), 'yazilmayacak.xpi'),
        issuer: TEST_ISSUER,
        secret: TEST_SECRET,
        fetchImpl: async () => {
          calls += 1;
          return jsonResponse(200, {
            file: { status: 'unreviewed' },
          });
        },
        now: clock.now,
        sleep: clock.sleep,
        log: () => {},
        timeoutMs: 12_000,
        pollIntervalMs: 5_000,
        requestTimeoutMs: 0,
      }),
    /Süre doldu/,
  );

  assert.equal(calls, 3);
  assert.deepEqual(clock.sleeps, [5_000, 5_000, 2_000]);
});

test('Authorization başlığı başka kökene ne doğrudan ne de yönlendirmede gider', async () => {
  await withTempDir(async (dir) => {
    const xpiBytes = Buffer.from('cdn-imzali-dosya');
    const expectedHash = sha256Hex(xpiBytes);

    // 1) AMO'dan başka kökene 302 yönlendirmesi.
    const amoFileUrl = `${AMO_ORIGIN}/firefox/downloads/file/2000/keykey.xpi`;
    const cdnFileUrl = 'https://cdn.addons.mozilla.net/files/2000/keykey.xpi';
    const recorded = [];

    await fetchSignedAddon({
      version: '1.24.2',
      outputPath: path.join(dir, 'yonlendirmeli.xpi'),
      issuer: TEST_ISSUER,
      secret: TEST_SECRET,
      fetchImpl: async (url, init) => {
        recorded.push({ url, authorization: init.headers.Authorization });
        if (url === VERSION_URL) {
          return jsonResponse(200, {
            file: { status: 'public', url: amoFileUrl, hash: `sha256:${expectedHash}` },
          });
        }
        if (url === amoFileUrl) {
          return redirectResponse(302, cdnFileUrl);
        }
        if (url === cdnFileUrl) {
          return binaryResponse(200, xpiBytes);
        }
        throw new Error(`Beklenmeyen URL: ${url}`);
      },
      now: () => 1_700_000_000_000,
      sleep: async () => {},
      log: () => {},
      requestTimeoutMs: 0,
    });

    assert.equal(recorded.length, 3);
    assert.ok(recorded[0].authorization?.startsWith('JWT '));
    assert.ok(recorded[1].authorization?.startsWith('JWT '));
    assert.equal(recorded[2].url, cdnFileUrl);
    assert.equal(recorded[2].authorization, undefined);

    // 2) file.url doğrudan başka kökense ilk istekte bile Authorization gitmez.
    const directRecorded = [];
    await fetchSignedAddon({
      version: '1.24.2',
      outputPath: path.join(dir, 'dogrudan-cdn.xpi'),
      issuer: TEST_ISSUER,
      secret: TEST_SECRET,
      fetchImpl: async (url, init) => {
        directRecorded.push({ url, authorization: init.headers.Authorization });
        if (url === VERSION_URL) {
          return jsonResponse(200, {
            file: { status: 'public', url: cdnFileUrl, hash: `sha256:${expectedHash}` },
          });
        }
        if (url === cdnFileUrl) {
          return binaryResponse(200, xpiBytes);
        }
        throw new Error(`Beklenmeyen URL: ${url}`);
      },
      now: () => 1_700_000_000_000,
      sleep: async () => {},
      log: () => {},
      requestTimeoutMs: 0,
    });

    assert.equal(directRecorded.length, 2);
    assert.ok(directRecorded[0].authorization?.startsWith('JWT '));
    assert.equal(directRecorded[1].url, cdnFileUrl);
    assert.equal(directRecorded[1].authorization, undefined);

    // 3) http:// yönlendirmesi reddedilir (yeniden denemeden hemen hata).
    let httpRedirectCalls = 0;
    await assert.rejects(
      () =>
        fetchSignedAddon({
          version: '1.24.2',
          outputPath: path.join(dir, 'http-red.xpi'),
          issuer: TEST_ISSUER,
          secret: TEST_SECRET,
          fetchImpl: async (url) => {
            httpRedirectCalls += 1;
            if (url === VERSION_URL) {
              return jsonResponse(200, {
                file: { status: 'public', url: amoFileUrl, hash: `sha256:${expectedHash}` },
              });
            }
            return redirectResponse(302, 'http://cdn.addons.mozilla.net/files/keykey.xpi');
          },
          now: () => 1_700_000_000_000,
          sleep: async () => {
            throw new Error('uyumamalıydı');
          },
          log: () => {},
          requestTimeoutMs: 0,
        }),
      /Güvensiz yönlendirme/,
    );
    assert.equal(httpRedirectCalls, 2);
  });
});

test('geçersiz sürüm biçimi reddedilir', async () => {
  await assert.rejects(
    () =>
      fetchSignedAddon({
        version: '1.24.2-rc.1',
        outputPath: 'out.xpi',
        issuer: TEST_ISSUER,
        secret: TEST_SECRET,
        fetchImpl: async () => {
          throw new Error('çağrılmamalıydı');
        },
      }),
    /Geçersiz sürüm biçimi/,
  );
});

test('bekleme süresi argümanı: verilmezse 20 dk, pozitif tam sayı dakika', () => {
  assert.equal(parseTimeoutMinutes(undefined), 20 * 60 * 1000);
  assert.equal(parseTimeoutMinutes('10'), 10 * 60 * 1000);
  assert.equal(parseTimeoutMinutes('1'), 60 * 1000);
  for (const value of ['', '0', '-1', '1.5', 'on', '10dk', ' 10', '1e3', '010']) {
    assert.throws(() => parseTimeoutMinutes(value), /Geçersiz bekleme süresi/, `'${value}'`);
  }
});

test('komut satırı geçersiz bekleme süresini ağa çıkmadan reddeder', () => {
  const script = fileURLToPath(new URL('./imzali-al.mjs', import.meta.url));
  const result = spawnSync(process.execPath, [script, '1.24.2', 'yazilmayacak.xpi', '0'], {
    encoding: 'utf8',
    env: { ...process.env, AMO_JWT_ISSUER: '', AMO_JWT_SECRET: '' },
  });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Geçersiz bekleme süresi/);
});

test('sürüm Mozilla\'da yoksa (404) ayrı hata türü verir', async () => {
  const options = {
    version: '1.24.2',
    outputPath: path.join(os.tmpdir(), 'yazilmayacak.xpi'),
    issuer: TEST_ISSUER,
    secret: TEST_SECRET,
    sleep: async () => {},
    log: () => {},
    requestTimeoutMs: 0,
  };
  await assert.rejects(
    () => fetchSignedAddon({ ...options, fetchImpl: async () => jsonResponse(404, {}) }),
    VersionNotFoundError,
  );
  // İmzalı dosyanın 404'ü "sürüm hiç oluşmadı" demek değildir.
  await assert.rejects(
    () =>
      fetchSignedAddon({
        ...options,
        fetchImpl: async (url) =>
          url === VERSION_URL
            ? jsonResponse(200, {
                file: {
                  status: 'public',
                  url: `${AMO_ORIGIN}/x.xpi`,
                  hash: `sha256:${'a'.repeat(64)}`,
                },
              })
            : jsonResponse(404, {}),
      }),
    (err) => !(err instanceof VersionNotFoundError) && /404/.test(err.message),
  );
});
