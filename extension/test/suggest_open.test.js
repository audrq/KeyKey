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
    el.style.setProperty = () => {};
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
  const win = { ...view, innerWidth: 1000, addEventListener() {} };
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
        onMessage: { addListener() {} },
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
  return { sent, fire, clock, opens, appended };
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
