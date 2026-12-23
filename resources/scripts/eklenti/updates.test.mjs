// Eski kurulumların (1.25.2 ve öncesi, update_url) güncellemesini bulduğu
// updates.json (Faz 9).
// Tasarım: resources/docs/sifre-kaydetme.md, "Eklentinin kendini güncellemesi".
import test from 'node:test';
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { fileURLToPath } from 'node:url';
import { updatesJson } from './updates.mjs';

test('sürüm ve o sürümün imzalı eklentisi', () => {
  assert.deepEqual(updatesJson('1.23.0'), {
    addons: {
      'keykey@aaudraa.github.io': {
        updates: [
          {
            version: '1.23.0',
            update_link:
              'https://github.com/audrq/KeyKey/releases/download/v1.23.0/keykey-zen-1.23.0.xpi',
          },
        ],
      },
    },
  });
});

test('sürüm değilse hata', () => {
  assert.throws(() => updatesJson('1.23'));
  assert.throws(() => updatesJson('1.23.0-rc.1'));
  assert.throws(() => updatesJson('../x'));
});

test('komut satırından JSON yazar', () => {
  const script = fileURLToPath(new URL('./updates.mjs', import.meta.url));
  const out = execFileSync(process.execPath, [script, '1.23.0'], { encoding: 'utf8' });
  assert.equal(JSON.parse(out).addons['keykey@aaudraa.github.io'].updates[0].version, '1.23.0');
});
