// KeyKey'le bağlantı: yerel köprü (keykey-tarayici.exe) üzerinden. Bu
// betik mesajları taşır ve kökeni sayfanın değil tarayıcının bildirdiği
// adresten alır. Tasarım: resources/docs/tarayici-eklentisi.md, "Akış".
'use strict';

const HOST = 'io.github.aaudraa.keykey';
const REQUEST_TIMEOUT_MS = 3000;
/**
 * Şeritteki tıklamanın yanıtı: kasa kilitliyse KeyKey önce Windows Hello'yu
 * sorar; kullanıcının yüzünü ya da PIN'ini beklemek saniyeler sürer.
 */
const ACTION_TIMEOUT_MS = 2 * 60 * 1000;
const RETRY_MS = 60 * 1000;
const SUGGEST_PAGE = browser.runtime.getURL('suggest.html');
const SAVE_PAGE = browser.runtime.getURL('save.html');
/** KeyKey'in eklentinin isteklerine verdiği yanıtlar. */
const REPLY_TYPES = new Set(['suggestions', 'offerState', 'offerResult']);
const BAR_DELAY_MS = 1500;
const EXPIRE_CHECK_MS = 15 * 1000;

/** Kaydetme önerileri (Faz 9): sekme başına en çok bir tane (offers.js). */
const offers = globalThis.KeyKeyOffers.createOffers();

let port = null;
let nextId = 1;
const pending = new Map();

/** Açık listeler: oturum → sekme, çerçeve, köken ve kutu türü. */
const sessions = new Map();

function connect() {
  if (port) return port;
  try {
    port = browser.runtime.connectNative(HOST);
  } catch (_) {
    port = null;
    return null;
  }
  port.onMessage.addListener(onNative);
  port.onDisconnect.addListener(() => {
    port = null;
    for (const resolve of pending.values()) resolve(null);
    pending.clear();
  });
  post({ type: 'hello', version: browser.runtime.getManifest().version });
  return port;
}

function post(message) {
  const p = connect();
  if (!p) return false;
  try {
    p.postMessage({ v: 1, ...message });
    return true;
  } catch (_) {
    return false;
  }
}

/** KeyKey'e sorar; yanıt gelmezse ya da KeyKey kapalıysa null. */
function request(message, timeoutMs = REQUEST_TIMEOUT_MS) {
  const id = nextId++;
  return new Promise((resolve) => {
    pending.set(id, resolve);
    if (!post({ id, ...message })) {
      pending.delete(id);
      resolve(null);
      return;
    }
    setTimeout(() => {
      if (pending.delete(id)) resolve(null);
    }, timeoutMs);
  });
}

function originOf(url) {
  try {
    const origin = new URL(url).origin;
    return origin === 'null' ? null : origin;
  } catch (_) {
    return null;
  }
}

function toFrame(session, message) {
  return browser.tabs
    .sendMessage(session.tabId, message, { frameId: session.frameId })
    .catch(() => undefined);
}

function toLists(message) {
  return browser.runtime.sendMessage(message).catch(() => undefined);
}

async function onNative(message) {
  if (!message || message.v !== 1) return;
  // Yalnızca öneri yanıtı bekleyen isteği karşılar: KeyKey'in kendi
  // istekleri (context, fillNow) aynı numarayı taşıyabilir.
  if (REPLY_TYPES.has(message.type) && pending.has(message.id)) {
    const resolve = pending.get(message.id);
    pending.delete(message.id);
    resolve(message);
    return;
  }
  switch (message.type) {
    case 'vault':
      toLists({ kind: 'vault', state: message.state });
      break;
    case 'context':
      post({ id: message.id, type: 'context', ...(await focusedField()) });
      break;
    case 'fillNow':
      post({ id: message.id, type: 'filled', result: await fillFrame(message) });
      break;
    default:
      break;
  }
}

/** Kısayol: odaktaki pencerenin etkin sekmesinde odaklı kutusu olan çerçeve. */
async function focusedField() {
  try {
    const [tab] = await browser.tabs.query({ active: true, lastFocusedWindow: true });
    if (!tab) return { found: false };
    const reply = await browser.tabs.sendMessage(tab.id, { kind: 'context' });
    if (!reply || typeof reply.frameId !== 'number') return { found: false };
    return {
      found: true,
      tabId: tab.id,
      frameId: reply.frameId,
      origin: reply.origin,
      field: reply.field,
    };
  } catch (_) {
    return { found: false };
  }
}

/** KeyKey'in kaydı yalnızca o sekmenin o çerçevesine gider. */
async function fillFrame(message) {
  if (typeof message.tabId !== 'number' || typeof message.frameId !== 'number') {
    return 'noField';
  }
  const fill = { kind: 'fill', origin: message.origin };
  for (const key of ['username', 'password', 'text']) {
    if (typeof message[key] === 'string') fill[key] = message[key];
  }
  try {
    const result = await browser.tabs.sendMessage(message.tabId, fill, {
      frameId: message.frameId,
    });
    return typeof result === 'string' ? result : 'noField';
  } catch (_) {
    return 'noField';
  }
}

function frameMessage(session, extra) {
  return {
    origin: session.origin,
    tabId: session.tabId,
    frameId: session.frameId,
    ...extra,
  };
}

/** Listedeki tıklama sayılsın mı: içerik betiği çerçevenin görünürlüğünü denetler. */
async function clickCounts(session, sessionId) {
  return (await toFrame(session, { kind: 'visible', session: sessionId })) === true;
}

browser.runtime.onMessage.addListener((message, sender) => {
  if (!message || typeof message.kind !== 'string' || !sender.tab) return undefined;
  const url = typeof sender.url === 'string' ? sender.url : '';
  if (url.startsWith(SUGGEST_PAGE)) return fromSuggestPage(message, sender);
  if (url.startsWith(SAVE_PAGE)) return fromSavePage(message, sender);
  return fromPage(message, sender);
});

function fromPage(message, sender) {
  switch (message.kind) {
    case 'open': {
      const origin = originOf(sender.url);
      if (!origin || typeof message.session !== 'string') return undefined;
      if (typeof message.listFrameId !== 'number' || message.listFrameId <= 0) {
        return undefined;
      }
      sessions.set(message.session, {
        tabId: sender.tab.id,
        frameId: sender.frameId,
        listFrameId: message.listFrameId,
        origin,
        field: typeof message.field === 'string' ? message.field : null,
      });
      return undefined;
    }
    case 'close':
      sessions.delete(message.session);
      return undefined;
    case 'captured':
      onCaptured(message, sender);
      return undefined;
    case 'username': {
      const origin = originOf(sender.url);
      if (origin) offers.rememberUsername(sender.tab.id, origin, message.username, Date.now());
      return undefined;
    }
    case 'pageReady':
      if (sender.frameId === 0) onPageReady(sender);
      return undefined;
    case 'barOpen': {
      const entry = offers.get(sender.tab.id);
      if (!entry || !entry.token || sender.frameId !== 0) return undefined;
      if (typeof message.session !== 'string' || typeof message.barFrameId !== 'number') return undefined;
      if (message.barFrameId <= 0) return undefined;
      bars.set(message.session, { tabId: sender.tab.id, barFrameId: message.barFrameId, token: entry.token });
      return undefined;
    }
    case 'key': {
      const session = sessions.get(message.session);
      if (session && session.tabId === sender.tab.id && session.frameId === sender.frameId) {
        // Ayrı tür: içerik betiğinin 'key' iletisi listeye doğrudan da ulaşır.
        toLists({ kind: 'listKey', session: message.session, key: message.key });
      }
      return undefined;
    }
    default:
      return undefined;
  }
}

async function fromSuggestPage(message, sender) {
  const session = sessions.get(message.session);
  // Liste yalnızca içerik betiğinin açtığı çerçeveden konuşabilir: sayfa
  // suggest.html'i kendisi gömse de oturuma sayılmaz.
  if (
    !session ||
    session.tabId !== sender.tab.id ||
    session.listFrameId !== sender.frameId
  ) {
    return undefined;
  }
  switch (message.kind) {
    case 'suggest': {
      const reply = await request({
        type: 'suggest',
        ...frameMessage(session, { field: session.field }),
      });
      if (!reply) return { state: 'offline' };
      return {
        state: reply.state,
        items: Array.isArray(reply.items) ? reply.items : [],
        host: new URL(session.origin).hostname,
      };
    }
    case 'size':
      toFrame(session, { kind: 'size', session: message.session, height: message.height });
      return undefined;
    case 'selected':
      toFrame(session, { kind: 'selected', session: message.session, has: message.has });
      return undefined;
    case 'pick':
      if (typeof message.token !== 'string') return undefined;
      if (!(await clickCounts(session, message.session))) return false;
      post({
        type: 'fill',
        ...frameMessage(session, { token: message.token, field: session.field }),
      });
      return true;
    case 'choose':
      if (!(await clickCounts(session, message.session))) return false;
      post({ type: 'choose', ...frameMessage(session, { field: session.field }) });
      toFrame(session, { kind: 'close', session: message.session });
      return true;
    case 'close':
      toFrame(session, { kind: 'close', session: message.session });
      return undefined;
    default:
      return undefined;
  }
}

browser.tabs.onRemoved.addListener((tabId) => {
  for (const [id, session] of sessions) {
    if (session.tabId === tabId) sessions.delete(id);
  }
  const token = offers.remove(tabId);
  offerDone(token);
  if (token) closeBarsOf(token);
});

// Kaydetme önerisi (Faz 9). Tasarım: resources/docs/sifre-kaydetme.md,
// "Şeridi ne zaman göstermek".

function offerDone(token) {
  if (token) post({ type: 'offerDone', token });
}

async function onCaptured(message, sender) {
  const origin = originOf(sender.url);
  if (!origin || typeof message.password !== 'string' || !message.password) return;
  const tabId = sender.tab.id;
  const captured = offers.capture(
    tabId,
    origin,
    {
      username: typeof message.username === 'string' ? message.username : '',
      password: message.password,
      oldPassword: typeof message.oldPassword === 'string' ? message.oldPassword : undefined,
    },
    Date.now(),
  );
  if (!captured) return;
  offerDone(captured.replaced);
  const reply = await request({ type: 'offer', tabId, ...captured.request });
  const entry = offers.accept(tabId, captured.entry, reply);
  if (!entry) {
    // Atlandı, ya da yanıt beklenirken öneri düştü veya yerini yenisi aldı:
    // token geldiyse KeyKey şifreyi unutsun.
    offerDone(reply && reply.token);
    return;
  }
  setTimeout(() => showOffer(tabId, entry.token), BAR_DELAY_MS);
}

/** Şeridi sekmenin en üst çerçevesinde açtırır; ulaşamazsa pageReady bekler. */
async function showOffer(tabId, token) {
  const entry = offers.get(tabId);
  if (!entry || !token || entry.token !== token || entry.shown) return;
  const opened = await browser.tabs
    .sendMessage(tabId, { kind: 'openBar', token }, { frameId: 0 })
    .catch(() => false);
  if (opened === true) {
    entry.shown = true;
    entry.everShown = true;
  }
}

function onPageReady(sender) {
  const origin = originOf(sender.url);
  const tabId = sender.tab.id;
  const entry = offers.get(tabId);
  if (!origin || !entry) return;
  const where = offers.pageReady(tabId, origin);
  if (where === 'drop') {
    offerDone(entry.token);
    closeBarsOf(entry.token);
    return;
  }
  // Başka bir sitede şerit yalnızca gönderimden hemen sonraki yönlendirmede
  // (giriş sonrası tek oturum açma sayfası) çıkar; kullanıcı şeridi gördükten
  // sonra başka siteye geçtiyse o sitede gösterilmez.
  if (where === 'away' && entry.everShown) return;
  // Yeni sayfa önceki şeridi götürdü: yeniden açılır.
  entry.shown = false;
  showOffer(tabId, entry.token);
}

/** Açık şeritler: oturum → sekme, şerit çerçevesi, token. */
const bars = new Map();

function closeBarsOf(token) {
  for (const [session, b] of bars) {
    if (b.token !== token) continue;
    bars.delete(session);
    browser.tabs.sendMessage(b.tabId, { kind: 'closeBar', session }, { frameId: 0 }).catch(() => undefined);
  }
}

/** Şerit yalnızca içerik betiğinin açtığı çerçeveden konuşabilir. */
async function fromSavePage(message, sender) {
  const b = bars.get(message.session);
  if (!b || b.tabId !== sender.tab.id || b.barFrameId !== sender.frameId) return undefined;
  const entry = offers.get(b.tabId);
  if (!entry || entry.token !== b.token) {
    closeBarsOf(b.token);
    return undefined;
  }
  switch (message.kind) {
    case 'barLoad':
      return { state: entry.state, site: entry.site, name: entry.name, username: entry.username };
    case 'barSize':
      browser.tabs
        .sendMessage(b.tabId, { kind: 'barSize', session: message.session, height: message.height }, { frameId: 0 })
        .catch(() => undefined);
      return undefined;
    case 'barClose':
      offerDone(offers.remove(b.tabId));
      closeBarsOf(b.token);
      return undefined;
    case 'barAction':
      return barAction(b, message);
    default:
      return undefined;
  }
}

const BAR_ACTIONS = new Set(['save', 'edit', 'dismiss', 'never']);

async function barAction(b, message) {
  if (!BAR_ACTIONS.has(message.action)) return undefined;
  const visible = await browser.tabs
    .sendMessage(b.tabId, { kind: 'barVisible', session: message.session }, { frameId: 0 })
    .catch(() => false);
  if (visible !== true) return undefined;
  if (message.action === 'dismiss') {
    offerDone(offers.remove(b.tabId));
    closeBarsOf(b.token);
    return 'closed';
  }
  const reply = await request(
    { type: 'offerAction', token: b.token, action: message.action },
    ACTION_TIMEOUT_MS,
  );
  const result = reply && typeof reply.result === 'string' ? reply.result : 'failed';
  if (message.action === 'save' && result === 'cancelled') return result;
  // Kaydedildi, düzenleme penceresine geçti ya da site listeye girdi:
  // KeyKey tokenı bıraktı.
  offers.remove(b.tabId);
  // `editing`: Hello yoktu, kayıt KeyKey'in penceresinde açıldı.
  if (message.action !== 'save' || result === 'editing') {
    closeBarsOf(b.token);
    return 'closed';
  }
  return result;
}

setInterval(() => {
  for (const token of offers.expire(Date.now())) {
    offerDone(token);
    closeBarsOf(token);
  }
}, EXPIRE_CHECK_MS);

// KeyKey sonradan açılırsa kısayol da eklentiyi bulsun diye arada bir
// yeniden bağlanılır (köprü KeyKey kapalıyken hemen kapanır).
connect();
setInterval(() => {
  if (!port) connect();
}, RETRY_MS);
