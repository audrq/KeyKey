// Mağaza meta verisi ve manifest bildirimleri (1.26.0, listelenen kanal).
// Ayrıntılar: resources/docs/tarayici-eklentisi.md, "Paketleme ve imza".
import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const manifest = JSON.parse(
  readFileSync(new URL('../../../extension/manifest.json', import.meta.url), 'utf8'),
);
const magaza = JSON.parse(
  readFileSync(new URL('../../firefox-eklenti/magaza.json', import.meta.url), 'utf8'),
);

const DILLER = ['tr', 'en-US'];

test('manifest: listelenen kanal, update_url yok, veri bildirimi iki tür', () => {
  const gecko = manifest.browser_specific_settings.gecko;
  assert.equal(manifest.homepage_url, 'https://audrqq.com/keykey/');
  assert.equal(gecko.id, 'keykey@aaudraa.github.io');
  assert.equal('update_url' in gecko, false);
  assert.equal(JSON.stringify(manifest).includes('update_url'), false);
  assert.deepEqual(gecko.data_collection_permissions.required, [
    'authenticationInfo',
    'browsingActivity',
  ]);
});

test('magaza.json: zorunlu alanlar, slug, kategori, dil ve lisans', () => {
  assert.equal(magaza.slug, 'keykey-password-manager');
  assert.ok(Array.isArray(magaza.categories));
  assert.deepEqual(magaza.categories, ['privacy-security']);
  assert.equal(magaza.default_locale, manifest.default_locale);
  assert.equal(magaza.default_locale, 'tr');
  assert.equal(magaza.version.license, 'GPL-3.0-only');
  assert.equal(typeof magaza.version.approval_notes, 'string');
  assert.ok(magaza.version.approval_notes.trim().length > 0);
});

test('magaza.json: ad, özet, açıklama ve sayfa adresi iki dilde', () => {
  for (const alan of ['name', 'summary', 'description', 'homepage']) {
    assert.equal(typeof magaza[alan], 'object', `${alan} nesne olmalı`);
    assert.deepEqual(Object.keys(magaza[alan]).sort(), [...DILLER].sort(), alan);
    for (const dil of DILLER) {
      assert.equal(typeof magaza[alan][dil], 'string', `${alan}.${dil}`);
      assert.ok(magaza[alan][dil].trim().length > 0, `${alan}.${dil} boş`);
    }
  }
  assert.equal(magaza.name.tr, 'KeyKey Parola Yöneticisi');
  assert.equal(magaza.name['en-US'], 'KeyKey Password Manager');
  assert.ok(
    magaza.description.tr.includes(
      '[audrqq.com/keykey/gizlilik/](https://audrqq.com/keykey/gizlilik/)',
    ),
  );
  assert.ok(
    magaza.description['en-US'].includes(
      '[audrqq.com/keykey/privacy/](https://audrqq.com/keykey/privacy/)',
    ),
  );
  for (const locale of DILLER) {
    assert.ok(magaza.description[locale].includes(magaza.homepage[locale] + '#indir'));
    for (const field of ['name', 'summary', 'description', 'homepage']) {
      assert.doesNotMatch(magaza[field][locale], /github\.(com|io)/i);
    }
  }
  assert.ok(magaza.version.approval_notes.includes('https://audrqq.com/keykey/en/#indir'));
  assert.doesNotMatch(magaza.version.approval_notes, /github\.com\/.*\/releases/);
  assert.equal(magaza.homepage.tr, 'https://audrqq.com/keykey/');
  assert.equal(magaza.homepage['en-US'], 'https://audrqq.com/keykey/en/');
  assert.match(magaza.support_email.tr, /^[^@\s]+@[^@\s]+$/);
});

test('magaza.json: özetler 250 karakteri geçmiyor', () => {
  for (const dil of DILLER) {
    assert.ok(
      magaza.summary[dil].length <= 250,
      `summary.${dil} ${magaza.summary[dil].length} karakter`,
    );
  }
});

test('magaza.json: approval_notes 3000 karakteri geçmiyor', () => {
  assert.ok(
    magaza.version.approval_notes.length <= 3000,
    `approval_notes ${magaza.version.approval_notes.length} karakter`,
  );
});
