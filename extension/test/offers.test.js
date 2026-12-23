// Arka planda bekleyen kaydetme önerisi (Faz 9).
// Tasarım: resources/docs/sifre-kaydetme.md, "Şeridi ne zaman göstermek".
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const { createOffers, OFFER_LIFETIME_MS, USERNAME_LIFETIME_MS } = require('../offers.js');

const GH = 'https://github.com';

test('http köken atlanır, localhost atlanmaz', () => {
  const offers = createOffers();
  assert.equal(offers.capture(1, 'http://example.com', { username: 'a', password: 'p' }, 0), null);
  assert.notEqual(offers.capture(1, 'http://localhost:8080', { username: 'a', password: 'p' }, 0), null);
});

test('sekme başına tek öneri, yenisi eskisinin tokenını döndürür', () => {
  const offers = createOffers();
  const first = offers.capture(1, GH, { username: 'a', password: 'p1' }, 0);
  offers.accept(1, first.entry, { state: 'new', token: 't1', site: 'github.com' });
  const second = offers.capture(1, GH, { username: 'a', password: 'p2' }, 10);
  assert.equal(second.replaced, 't1');
  assert.equal(second.request.password, 'p2');
});

test('accept sonrası şifre öneride tutulmaz', () => {
  const offers = createOffers();
  const got = offers.capture(1, GH, { username: 'a', password: 'p1' }, 0);
  const entry = offers.accept(1, got.entry, { state: 'new', token: 't1', site: 'github.com' });
  assert.equal(entry.password, undefined);
  assert.equal(offers.get(1).token, 't1');
});

test('skip ya da yanıtsız: öneri düşer', () => {
  const offers = createOffers();
  const first = offers.capture(1, GH, { username: 'a', password: 'p1' }, 0);
  assert.equal(offers.accept(1, first.entry, { state: 'skip' }), null);
  assert.equal(offers.get(1), null);
  const second = offers.capture(1, GH, { username: 'a', password: 'p1' }, 0);
  assert.equal(offers.accept(1, second.entry, null), null);
});

test('kullanıcı adsız parola, 5 dakika içindeki aynı köken kullanıcı adını alır', () => {
  const offers = createOffers();
  offers.rememberUsername(1, GH, 'furkan', 0);
  const got = offers.capture(1, GH, { username: '', password: 'p' }, USERNAME_LIFETIME_MS - 1);
  assert.equal(got.request.username, 'furkan');
});

test('5 dakikadan eski ya da başka kökenin kullanıcı adı alınmaz', () => {
  const offers = createOffers();
  offers.rememberUsername(1, GH, 'furkan', 0);
  assert.equal(offers.capture(1, GH, { username: '', password: 'p' }, USERNAME_LIFETIME_MS + 1).request.username, '');
  offers.rememberUsername(2, 'https://gitlab.com', 'furkan', 0);
  assert.equal(offers.capture(2, GH, { username: '', password: 'p' }, 1).request.username, '');
});

test('iki farklı alan adı geçişinde düşer, aynı sitenin alt alan adı sayılmaz', () => {
  const offers = createOffers();
  const got = offers.capture(1, GH, { username: 'a', password: 'p' }, 0);
  offers.accept(1, got.entry, { state: 'new', token: 't1', site: 'github.com' });
  assert.equal(offers.pageReady(1, 'https://gist.github.com'), 'keep');
  assert.equal(offers.pageReady(1, 'https://sso.example.com'), 'away');
  assert.equal(offers.pageReady(1, 'https://other.example.com'), 'drop');
  assert.equal(offers.get(1), null);
});

test('2 dakikada düşer; expire düşen tokenları verir', () => {
  const offers = createOffers();
  const got = offers.capture(1, GH, { username: 'a', password: 'p' }, 0);
  offers.accept(1, got.entry, { state: 'new', token: 't1', site: 'github.com' });
  assert.deepEqual(offers.expire(OFFER_LIFETIME_MS - 1), []);
  assert.deepEqual(offers.expire(OFFER_LIFETIME_MS + 1), ['t1']);
  assert.equal(offers.get(1), null);
});

test('sekme kapanınca tokenı verir', () => {
  const offers = createOffers();
  const got = offers.capture(1, GH, { username: 'a', password: 'p' }, 0);
  offers.accept(1, got.entry, { state: 'new', token: 't1', site: 'github.com' });
  assert.equal(offers.remove(1), 't1');
  assert.equal(offers.remove(1), null);
});

test("şifre değiştirmede eski şifre KeyKey'e gider (hangi kayıt güncellenecek)", () => {
  const offers = createOffers();
  const got = offers.capture(1, GH, { username: '', password: 'yeni', oldPassword: 'eski' }, 0);
  assert.equal(got.request.oldPassword, 'eski');
  const plain = offers.capture(2, GH, { username: 'a', password: 'p' }, 0);
  assert.equal('oldPassword' in plain.request, false);
});

test('yerini yenisi alan kaydın yanıtı yeni kayda yazılmaz', () => {
  const offers = createOffers();
  const a = offers.capture(1, GH, { username: 'a', password: 'p1' }, 0);
  const b = offers.capture(1, GH, { username: 'b', password: 'p2' }, 1);
  for (const reply of [{ state: 'new', token: 'tA', site: 'github.com' }, { state: 'skip' }, null]) {
    assert.equal(offers.accept(1, a.entry, reply), null);
    assert.equal(offers.get(1), b.entry);
    assert.equal(b.entry.password, 'p2');
    assert.equal(b.entry.token, undefined);
  }
  assert.equal(offers.accept(1, b.entry, { state: 'new', token: 'tB', site: 'github.com' }).token, 'tB');
});
