// Odaklı kutuya tıklayınca öneri listesinin açılması.
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const F = require('../fields.js');
const { FakeElement, FakeInput, FakeContainer, fakeDocument, view } = require('./fake_dom.js');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'content.js'), 'utf8');

function load(doc, { now = 0 } = {}) {
  const sent = [];
  const listeners = {};
  const windowListeners = {};
  const messageListeners = [];
  const appended = [];
  doc.addEventListener = (type, fn) => {
    (listeners[type] ||= []).push(fn);
  };
  doc.hasFocus = () => true;
  doc.documentElement = doc.html;
  doc.documentElement.appendChild = (el) => {
    appended.push(el);
    return el;
  };
  doc.createElement = (tag) => {
    const el = new FakeElement(tag);
    // Kabın yeri (left, top) gerçek tarayıcıdaki gibi dikdörtgenine yansır.
    el.style.setProperty = (name, value) => {
      if (name === 'left' || name === 'top') el.rect = { ...el.rect, [name]: parseFloat(value) };
    };
    el.setAttribute = (name, value) => {
      el.attributes[name] = value;
    };
    el.showPopover = () => {
      el.popoverOpen = true;
    };
    el.attachShadow = () => ({ appendChild() {} });
    el.remove = () => {};
    return el;
  };
  const win = {
    ...view,
    innerWidth: 1000,
    addEventListener: (type, fn) => {
      (windowListeners[type] ||= []).push(fn);
    },
  };
  win.top = win;
  const clock = { now };
  const sandbox = {
    globalThis: null,
    KeyKeyFields: F,
    document: doc,
    window: win,
    location: { origin: 'https://github.com' },
    crypto: { getRandomValues: (a) => a },
    Date: { now: () => clock.now },
    browser: {
      runtime: {
        sendMessage: (m) => {
          sent.push(JSON.parse(JSON.stringify(m)));
          return Promise.resolve();
        },
        onMessage: {
          addListener: (fn) => messageListeners.push(fn),
        },
        getFrameId: () => 1,
        getURL: (p) => 'moz-extension://x/' + p,
      },
    },
  };
  sandbox.globalThis = sandbox;
  vm.runInNewContext(SOURCE, sandbox);
  const fire = (type, target, init = {}) => {
    const event = {
      type,
      isTrusted: true,
      key: init.key,
      target,
      composedPath: () => [target],
      preventDefault() {},
      stopPropagation() {},
      ...init,
    };
    for (const fn of listeners[type] || []) fn(event);
  };
  const opens = () => sent.filter((m) => m.kind === 'open');
  const scroll = () => {
    for (const fn of windowListeners.scroll || []) fn();
  };
  /** Listedeki tıklama sayılır mı: arka planın `visible` sorusu. */
  const clickCounts = () => {
    const host = appended[appended.length - 1];
    doc.topElement = host;
    return messageListeners[0]({ kind: 'visible', session: opens().at(-1).session });
  };
  return { sent, fire, clock, opens, appended, scroll, clickCounts };
}

function loginPage() {
  const user = new FakeInput({ type: 'email', value: 'furkan' });
  const pass = new FakeInput({ type: 'password', value: 'p1' });
  const form = new FakeContainer('form', [user, pass]);
  return { user, pass, form, doc: fakeDocument([form]) };
}

test('betik yüklenmeden odaklanmış kullanıcı adı kutusuna tıklama listeyi bir kez açar', () => {
  const { user, doc } = loginPage();
  doc.activeElement = user;
  const page = load(doc);
  page.fire('click', user);
  assert.equal(page.opens().length, 1);
  assert.equal(page.appended.length, 1);
});

test('focusin ardından click tek liste açar', () => {
  const { user, doc } = loginPage();
  const page = load(doc);
  page.fire('focusin', user);
  page.fire('click', user);
  assert.equal(page.opens().length, 1);
  assert.equal(page.appended.length, 1);
});

test('Escape sonrası bir saniye geçince aynı kutuya tıklama yeniden açar', () => {
  const { user, doc } = loginPage();
  const page = load(doc);
  doc.activeElement = user;
  page.fire('focusin', user);
  assert.equal(page.opens().length, 1);
  page.fire('keydown', user, { key: 'Escape' });
  assert.equal(page.sent.filter((m) => m.kind === 'close').length, 1);
  page.clock.now += 1000;
  page.fire('click', user);
  assert.equal(page.opens().length, 2);
  assert.equal(page.appended.length, 2);
});

test('gerçek olmayan tıklama listeyi açmaz', () => {
  const { user, doc } = loginPage();
  doc.activeElement = user;
  const page = load(doc);
  page.fire('click', user, { isTrusted: false });
  assert.equal(page.opens().length, 0);
  assert.equal(page.appended.length, 0);
});

test('giriş kutusu olmayan kutuya tıklama listeyi açmaz', () => {
  const doc = fakeDocument([]);
  const search = new FakeInput({ type: 'text', value: '' });
  const searchForm = new FakeContainer('form', [search]);
  doc.body.append(searchForm);
  doc.activeElement = search;
  const page = load(doc);
  page.fire('click', search);
  assert.equal(page.opens().length, 0);
  assert.equal(page.appended.length, 0);
});

test('odaksız kutuya tıklama (sayfa mousedown\'ı engelledi) listeyi açmaz', () => {
  const { user, doc } = loginPage();
  const page = load(doc);
  page.fire('click', user);
  assert.equal(page.opens().length, 0);
  assert.equal(page.appended.length, 0);
});

test('gölge DOM\'daki odaklı kutuya tıklama listeyi açar, odaksızsa açmaz', () => {
  const { user, pass, doc } = loginPage();
  const host = new FakeElement('login-box');
  host.shadowRoot = { activeElement: null };
  doc.activeElement = host;
  const page = load(doc);
  page.fire('click', user);
  assert.equal(page.opens().length, 0);
  host.shadowRoot.activeElement = pass;
  page.fire('click', user);
  assert.equal(page.opens().length, 0);
  host.shadowRoot.activeElement = user;
  page.fire('click', user);
  assert.equal(page.opens().length, 1);
});

/** Odakla açılmış, koruma süresi dolmuş liste; kutu (10, 100) konumunda. */
function openList() {
  const { user, doc } = loginPage();
  user.rect = { left: 10, top: 100, bottom: 130, width: 200, height: 30 };
  const page = load(doc, { now: 10_000 });
  doc.activeElement = user;
  page.fire('focusin', user);
  page.clock.now += 1000;
  const moveField = (dx, dy) => {
    const r = user.rect;
    user.rect = { ...r, left: r.left + dx, top: r.top + dy, bottom: r.bottom + dy };
    page.scroll();
  };
  return { page, user, moveField };
}

test('liste yer değiştirince tıklama koruması yeniden başlar', async () => {
  for (const [dx, dy] of [[0, 120], [-9, 0]]) {
    const { page, moveField } = openList();
    assert.equal(await page.clickCounts(), true);
    moveField(dx, dy);
    assert.equal(await page.clickCounts(), false);
    page.clock.now += 299;
    assert.equal(await page.clickCounts(), false);
    page.clock.now += 1;
    assert.equal(await page.clickCounts(), true);
  }
});

test('yer değiştirmeyen kaydırma ve alt piksel farkı korumayı yenilemez', async () => {
  const { page, moveField } = openList();
  for (let i = 0; i < 50; i++) {
    moveField(0, i % 2 ? -0.5 : 0.5);
    page.scroll();
    page.clock.now += 16;
  }
  assert.equal(await page.clickCounts(), true);
});

test('küçük adımlarla kaydırılan liste korumayı atlayamaz', async () => {
  const { page, moveField } = openList();
  for (let i = 0; i < 3; i++) moveField(0, 3);
  assert.equal(await page.clickCounts(), false);
});

test('sayfa listenin kabını kendisi taşırsa ilk tıklama sayılmaz', async () => {
  const { page } = openList();
  const host = page.appended[0];
  host.rect = { ...host.rect, top: host.rect.top + 200 };
  assert.equal(await page.clickCounts(), false);
  page.clock.now += 300;
  assert.equal(await page.clickCounts(), true);
});
