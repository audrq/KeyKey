// Arka plan betiği (Faz 9): şeridin KeyKey'le konuşması. offers.js ve
// background.js taklit bir tarayıcıda yüklenir; KeyKey'in yanıtları elle
// verilir. Tasarım: resources/docs/sifre-kaydetme.md.
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const DIR = path.join(__dirname, '..');
const SOURCES = ['offers.js', 'background.js'].map((f) => fs.readFileSync(path.join(DIR, f), 'utf8'));

function load() {
  const posted = [];
  const nativeListeners = [];
  const runtimeListeners = [];
  const tabMessages = [];
  const timers = [];
  let now = 0;
  const port = {
    postMessage: (m) => posted.push(JSON.parse(JSON.stringify(m))),
    onMessage: { addListener: (fn) => nativeListeners.push(fn) },
    onDisconnect: { addListener() {} },
  };
  const sandbox = {
    console,
    URL,
    Promise,
    Map,
    Set,
    Date: { now: () => now },
    setTimeout: (fn, ms) => {
      timers.push({ at: now + ms, fn });
      return timers.length;
    },
    setInterval: () => 0,
    browser: {
      runtime: {
        getURL: (p) => 'moz-extension://x/' + p,
        getManifest: () => ({ version: '1.23.0' }),
        connectNative: () => port,
        sendMessage: () => Promise.resolve(),
        onMessage: { addListener: (fn) => runtimeListeners.push(fn) },
      },
      tabs: {
        sendMessage: (tabId, message, options) => {
          tabMessages.push({ tabId, message, frameId: options && options.frameId });
          if (message.kind === 'openBar') return Promise.resolve(true);
          if (message.kind === 'barVisible') return Promise.resolve(true);
          return Promise.resolve(undefined);
        },
        onRemoved: { addListener() {} },
      },
    },
  };
  sandbox.globalThis = sandbox;
  vm.createContext(sandbox);
  for (const source of SOURCES) vm.runInContext(source, sandbox);

  const page = (tabId, frameId, url) => ({ tab: { id: tabId }, frameId, url });
  const fromPage = (message, url = 'https://github.com/login', frameId = 0) =>
    runtimeListeners[0](message, page(1, frameId, url));
  const fromBar = (message) => runtimeListeners[0](message, page(1, 5, 'moz-extension://x/save.html#s1'));
  const native = (message) => nativeListeners.forEach((fn) => fn({ v: 1, ...message }));
  const flush = () => new Promise((resolve) => setImmediate(resolve));
  const advance = async (ms) => {
    now += ms;
    for (const t of timers.splice(0).sort((a, b) => a.at - b.at)) {
      if (t.at <= now) t.fn();
      else timers.push(t);
    }
    await flush();
  };
  return { posted, tabMessages, fromPage, fromBar, native, flush, advance };
}

/** Yakalama, KeyKey'in `new` yanıtı ve şeridin açılması. */
async function openOffer(b) {
  b.fromPage({ kind: 'captured', username: 'furkan', password: 'p1' });
  await b.flush();
  const offer = b.posted.find((m) => m.type === 'offer');
  b.native({ id: offer.id, type: 'offerState', state: 'new', token: 't1', site: 'github.com' });
  await b.flush();
  await b.advance(1500);
  b.fromPage({ kind: 'barOpen', session: 's1', barFrameId: 5 });
  await b.flush();
}

test('kilitliyken kaydet: Hello 3 saniyeden uzun sürse de sonuç beklenir', async () => {
  const b = load();
  await openOffer(b);
  const result = b.fromBar({ kind: 'barAction', session: 's1', action: 'save' });
  await b.flush();
  const action = b.posted.find((m) => m.type === 'offerAction');
  assert.equal(action.token, 't1');
  await b.advance(30 * 1000);
  b.native({ id: action.id, type: 'offerResult', result: 'updated' });
  assert.equal(await result, 'updated');
});

test("Hello'suz kaydetme düzenlemeye geçince şerit kapanır", async () => {
  const b = load();
  await openOffer(b);
  const result = b.fromBar({ kind: 'barAction', session: 's1', action: 'save' });
  await b.flush();
  const action = b.posted.find((m) => m.type === 'offerAction');
  b.native({ id: action.id, type: 'offerResult', result: 'editing' });
  assert.equal(await result, 'closed');
  assert.ok(b.tabMessages.some((m) => m.message.kind === 'closeBar'));
});

test('şerit gösterildikten sonra başka siteye geçilince yeniden açılmaz', async () => {
  const b = load();
  await openOffer(b);
  const opens = () => b.tabMessages.filter((m) => m.message.kind === 'openBar').length;
  assert.equal(opens(), 1);
  b.fromPage({ kind: 'pageReady' }, 'https://example.com/');
  await b.flush();
  assert.equal(opens(), 1);
  b.fromPage({ kind: 'pageReady' }, 'https://github.com/');
  await b.flush();
  assert.equal(opens(), 2);
});

test('gönderimden hemen sonraki yönlendirmede şerit öteki sitede açılır', async () => {
  const b = load();
  b.fromPage({ kind: 'captured', username: 'furkan', password: 'p1' });
  await b.flush();
  const offer = b.posted.find((m) => m.type === 'offer');
  b.native({ id: offer.id, type: 'offerState', state: 'new', token: 't1', site: 'github.com' });
  await b.flush();
  b.fromPage({ kind: 'pageReady' }, 'https://sso.example.com/');
  await b.flush();
  assert.equal(b.tabMessages.filter((m) => m.message.kind === 'openBar').length, 1);
});

test("A'nın yanıtı gelmeden B yakalanırsa A'nın tokenı bırakılır, B'ye dokunulmaz", async () => {
  const b = load();
  b.fromPage({ kind: 'captured', username: 'a', password: 'p1' });
  b.fromPage({ kind: 'captured', username: 'b', password: 'p2' });
  await b.flush();
  const [first, second] = b.posted.filter((m) => m.type === 'offer');
  b.native({ id: first.id, type: 'offerState', state: 'new', token: 'tA', site: 'github.com' });
  await b.flush();
  assert.deepEqual(
    b.posted.filter((m) => m.type === 'offerDone').map((m) => m.token),
    ['tA'],
  );
  await b.advance(1500);
  assert.equal(b.tabMessages.filter((m) => m.message.kind === 'openBar').length, 0);
  b.native({ id: second.id, type: 'offerState', state: 'update', token: 'tB', site: 'github.com' });
  await b.flush();
  await b.advance(1500);
  assert.deepEqual(
    b.tabMessages.filter((m) => m.message.kind === 'openBar').map((m) => m.message.token),
    ['tB'],
  );
  b.fromPage({ kind: 'barOpen', session: 's1', barFrameId: 5 });
  const state = await b.fromBar({ kind: 'barLoad', session: 's1' });
  assert.equal(state.username, 'b');
  assert.equal(state.state, 'update');
});
