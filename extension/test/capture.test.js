// Form gönderiminin yakalanması (Faz 9): content.js taklit bir sayfada
// yüklenir, arka plana giden mesajlar toplanır.
// Tasarım: resources/docs/sifre-kaydetme.md, "Gönderimi yakalamak".
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const F = require('../fields.js');
const { FakeElement, FakeInput, FakeContainer, fakeDocument, view } = require('./fake_dom.js');

const SOURCE = fs.readFileSync(path.join(__dirname, '..', 'content.js'), 'utf8');

/** content.js'i [doc] belgesinde yükler; [top]: en üst çerçeve mi. */
function load(doc, { top = true, now = 0, origin } = {}) {
  const sent = [];
  const listeners = {};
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
  const win = {
    ...view,
    innerWidth: 1000,
    addEventListener() {},
  };
  if (origin !== undefined) win.origin = origin;
  win.top = top ? win : {};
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
          addListener(fn) {
            messageListeners.push(fn);
          },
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
  const deliver = async (message) => {
    for (const fn of messageListeners) {
      const reply = fn(message);
      if (reply !== undefined) {
        const value = await reply;
        return value === undefined ? undefined : JSON.parse(JSON.stringify(value));
      }
    }
    return undefined;
  };
  const captured = () => sent.filter((m) => m.kind === 'captured');
  return { sent, fire, clock, captured, deliver, appended };
}

function loginPage() {
  const user = new FakeInput({ type: 'email', value: 'furkan' });
  const pass = new FakeInput({ type: 'password', value: 'p1' });
  const button = new FakeElement('button', { type: 'submit' });
  const form = new FakeContainer('form', [user, pass]);
  form.append(button);
  return { user, pass, button, form, doc: fakeDocument([form]) };
}

test('submit olayı captured gönderir', () => {
  const { form, doc } = loginPage();
  const page = load(doc);
  page.fire('submit', form);
  assert.deepEqual(page.captured(), [{ kind: 'captured', username: 'furkan', password: 'p1' }]);
});

test('gerçek olmayan tıklama ve submit sayılmaz', () => {
  const { form, button, doc } = loginPage();
  const page = load(doc);
  page.fire('click', button, { isTrusted: false });
  page.fire('submit', form, { isTrusted: false });
  assert.deepEqual(page.captured(), []);
});

test('gönder düğmesine tıklama captured gönderir', () => {
  const { button, doc } = loginPage();
  const page = load(doc);
  page.fire('click', button);
  assert.equal(page.captured().length, 1);
});

test('parola kutusunda Enter captured gönderir, başka tuş göndermez', () => {
  const { pass, doc } = loginPage();
  const page = load(doc);
  page.fire('keydown', pass, { key: 'a' });
  assert.equal(page.captured().length, 0);
  page.fire('keydown', pass, { key: 'Enter' });
  assert.equal(page.captured().length, 1);
});

test('1 saniyede ikinci tetik sayılmaz', () => {
  const { form, button, doc } = loginPage();
  const page = load(doc, { now: 10_000 });
  page.fire('click', button);
  page.clock.now += 500;
  page.fire('submit', form);
  assert.equal(page.captured().length, 1);
  page.clock.now += 1000;
  page.fire('submit', form);
  assert.equal(page.captured().length, 2);
});

test('parola yoksa gönderilmez', () => {
  const { form, pass, doc } = loginPage();
  pass.value = '';
  const page = load(doc);
  page.fire('submit', form);
  assert.deepEqual(page.captured(), []);
});

test('en üst çerçeve pageReady gönderir, alt çerçeve göndermez', () => {
  const top = load(loginPage().doc, { top: true });
  const sub = load(loginPage().doc, { top: false });
  assert.deepEqual(top.sent.filter((m) => m.kind === 'pageReady'), [{ kind: 'pageReady' }]);
  assert.deepEqual(sub.sent.filter((m) => m.kind === 'pageReady'), []);
});

test('kademeli giriş: şifresiz e-posta adımı username gönderir', () => {
  const email = new FakeInput({ type: 'email', value: 'furkan@example.com' });
  const form = new FakeContainer('form', [email]);
  const page = load(fakeDocument([form]));
  page.fire('submit', form);
  assert.deepEqual(page.captured(), []);
  assert.deepEqual(page.sent.filter((m) => m.kind === 'username'), [
    { kind: 'username', username: 'furkan@example.com' },
  ]);
});

test('şifre değiştirme formu eski şifreyi de gönderir', () => {
  const old = new FakeInput({ type: 'password', value: 'eski' });
  const a = new FakeInput({ type: 'password', value: 'yeni' });
  const b = new FakeInput({ type: 'password', value: 'yeni' });
  const form = new FakeContainer('form', [old, a, b]);
  const page = load(fakeDocument([form]));
  page.fire('submit', form);
  assert.deepEqual(page.captured(), [
    { kind: 'captured', username: '', password: 'yeni', oldPassword: 'eski' },
  ]);
});

test('yalıtılmış (sandbox) çerçevede öneri, doldurma, yakalama ve odak yanıtı yok', async () => {
  const { user, pass, button, form, doc } = loginPage();
  doc.activeElement = pass;
  const page = load(doc, { top: true, origin: 'null' });

  // pageReady bile gönderilmez.
  assert.deepEqual(page.sent, []);

  // Öneri açılmaz.
  page.fire('focusin', pass);
  assert.deepEqual(page.sent, []);
  assert.equal(page.appended.length, 0);

  // Kullanıcı adı / parola yakalanmaz.
  page.fire('submit', form);
  page.fire('click', button);
  page.fire('keydown', pass, { key: 'Enter' });
  assert.deepEqual(page.sent, []);

  // Odak sorusuna yanıt yok (arka plan bulunamadı sayar).
  assert.equal(await page.deliver({ kind: 'context' }), undefined);

  // Doldurma isteğine yanıt yok ve kutular değişmez.
  assert.equal(
    await page.deliver({
      kind: 'fill',
      origin: 'https://github.com',
      username: 'yeni',
      password: 'p2',
    }),
    undefined,
  );
  assert.equal(user.value, 'furkan');
  assert.equal(pass.value, 'p1');
});

test('sahte pencerede origin tanımlı değilse normal davranış sürer', async () => {
  const { pass, doc } = loginPage();
  doc.activeElement = pass;
  const page = load(doc, { now: 10_000 });

  page.fire('focusin', pass);
  assert.equal(page.sent.some((m) => m.kind === 'open'), true);
  assert.equal(page.appended.length, 1);

  assert.deepEqual(await page.deliver({ kind: 'context' }), {
    origin: 'https://github.com',
    frameId: 1,
    field: 'password',
  });

  assert.equal(
    await page.deliver({
      kind: 'fill',
      origin: 'https://github.com',
      username: 'yeni',
      password: 'p2',
    }),
    'ok',
  );
  assert.equal(pass.value, 'p2');
});
