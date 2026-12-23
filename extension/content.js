// Sayfadaki giriş kutuları: öneri listesini açar, kısayolda odaklı kutuyu
// bildirir ve KeyKey'in gönderdiği kaydı doldurur. Tasarım:
// resources/docs/tarayici-eklentisi.md. Sayfaya mesaj kanalı açmaz
// (window.postMessage dinlemez); listenin içeriği eklentinin kendi
// çerçevesinde durur, bu betik yalnızca çerçevenin yerini ayarlar.
'use strict';

(function () {
  // Yalıtılmış (sandbox) çerçeve gibi opak kökenli belgede hiçbir şey
  // yapılmaz: öneri, doldurma, yakalama ve odak yanıtı yok.
  if (window.origin === 'null') return;

  const F = globalThis.KeyKeyFields;
  const LIST_WIDTH = 320;
  const ASK_INTERVAL_MS = 1000;
  const CLICK_GUARD_MS = 300;
  // Listenin bu kadar kayması korumayı yenilemez. Alt piksel ve yuvarlama
  // farkından büyük, listedeki bir satırın (yaklaşık 35 px) çok altında.
  const MOVE_TOLERANCE_PX = 8;

  /** Açık liste: kutu, çerçeve, oturum, korumanın başladığı an ve yer. */
  let list = null;
  let lastAsk = { field: null, at: 0 };

  function randomSession() {
    const bytes = new Uint8Array(16);
    crypto.getRandomValues(bytes);
    return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
  }

  function send(message) {
    return browser.runtime.sendMessage(message).catch(() => undefined);
  }

  /** Kabın stili: satır içi ve !important, sayfanın stili ezemez. */
  function pin(el, rules) {
    for (const [name, value] of Object.entries(rules)) {
      el.style.setProperty(name, value, 'important');
    }
  }

  function open(field) {
    const now = Date.now();
    if (list && list.field === field) return;
    if (lastAsk.field === field && now - lastAsk.at < ASK_INTERVAL_MS) return;
    lastAsk = { field, at: now };
    close();
    const session = randomSession();
    const { host, frame } = makeFrame(LIST_WIDTH, '10px');
    list = { field, host, frame, session, openedAt: now, anchor: null, selected: false };
    document.documentElement.appendChild(host);
    host.showPopover();
    place();
    let listFrameId;
    try {
      listFrameId = browser.runtime.getFrameId(frame);
    } catch {
      close();
      return;
    }
    frame.src = browser.runtime.getURL('suggest.html') + '#' + session;
    send({
      kind: 'open',
      session,
      field: F.classify(field, document, window),
      // Arka plan yalnızca bu çerçevenin isteklerini bu oturuma sayar.
      listFrameId,
    });
  }

  /**
   * Eklentinin sayfası için kap ve çerçeve. Kap tarayıcının üst katmanında
   * (popover) durur: sayfanın hiçbir öğesi üstüne çıkamaz. Çerçeve kapalı
   * bir gölge kökün içinde: sayfa onun adresini (eklentinin kimliği ve
   * oturum) okuyamaz, onu stillendiremez.
   */
  function makeFrame(width, radius) {
    const host = document.createElement('div');
    host.setAttribute('popover', 'manual');
    pin(host, {
      position: 'fixed',
      inset: 'auto',
      margin: '0',
      padding: '0',
      border: '0',
      overflow: 'visible',
      background: 'transparent',
      display: 'block',
      opacity: '1',
      visibility: 'visible',
      filter: 'none',
      transform: 'none',
      'clip-path': 'none',
      'mask-image': 'none',
      'mix-blend-mode': 'normal',
      'pointer-events': 'auto',
      width: width + 'px',
      height: '0',
      'border-radius': radius,
      'box-shadow': '0 6px 24px rgba(0,0,0,.18)',
    });
    const frame = document.createElement('iframe');
    frame.setAttribute('aria-label', 'KeyKey');
    frame.setAttribute('tabindex', '-1');
    frame.style.cssText =
      'display:block;width:100%;height:100%;border:0;margin:0;padding:0;' +
      'border-radius:' + radius + ';background:transparent;color-scheme:normal';
    host.attachShadow({ mode: 'closed' }).appendChild(frame);
    return { host, frame };
  }

  function place() {
    if (!list) return;
    const rect = list.field.getBoundingClientRect();
    const left = Math.max(0, Math.min(rect.left, window.innerWidth - LIST_WIDTH - 4));
    pin(list.host, { left: left + 'px', top: rect.bottom + 4 + 'px' });
    guardMove();
  }

  /**
   * Liste korumanın başladığı yerden uzaklaştıysa koruma yeniden başlar:
   * sayfa onu imlecin altına taşıyıp tıklatamasın. Uzaklık son çağrıdan
   * değil o yerden ölçülür, küçük adımlarla kaydırmak korumayı atlamaz.
   * Yeri değişmeyen kaydırmalar (sabit duran kutu, sayfanın başka yerindeki
   * kayan bölüm) listeyi tıklanamaz hâle getirmez.
   */
  function guardMove() {
    const { left, top } = list.host.getBoundingClientRect();
    const from = list.anchor;
    if (
      from &&
      Math.abs(left - from.left) <= MOVE_TOLERANCE_PX &&
      Math.abs(top - from.top) <= MOVE_TOLERANCE_PX
    ) {
      return;
    }
    if (from) list.openedAt = Date.now();
    list.anchor = { left, top };
  }

  function close() {
    if (!list) return;
    const { host, session } = list;
    list = null;
    host.remove();
    send({ kind: 'close', session });
  }

  function fieldOf(event) {
    const path = event.composedPath ? event.composedPath() : [];
    return path.length ? path[0] : event.target;
  }

  document.addEventListener(
    'focusin',
    (event) => {
      if (!event.isTrusted) return;
      const field = fieldOf(event);
      if (list && field === list.host) return;
      if (F.shouldSuggest(field, document, window)) {
        open(field);
      } else if (list && field !== list.field) {
        close();
      }
    },
    true,
  );

  // Odak zaten kutudaysa (autofocus ya da kapatma sonrası) focusin gelmez;
  // tıklama da listeyi açsın. Sayfa mousedown'ı engellediyse kutu odaksız
  // kalır: liste açılmaz, yoksa Escape listeye ulaşmaz.
  document.addEventListener(
    'click',
    (event) => {
      if (!event.isTrusted) return;
      const field = fieldOf(event);
      if (list && field === list.host) return;
      if (F.deepActive(document) !== field) return;
      if (F.shouldSuggest(field, document, window)) {
        open(field);
      }
    },
    true,
  );

  document.addEventListener(
    'mousedown',
    (event) => {
      if (!list || !event.isTrusted) return;
      const target = fieldOf(event);
      if (target !== list.host && target !== list.field) close();
    },
    true,
  );

  document.addEventListener(
    'keydown',
    (event) => {
      if (!list || !event.isTrusted || fieldOf(event) !== list.field) return;
      const key = event.key;
      if (key === 'Escape') {
        close();
        return;
      }
      if (key === 'ArrowDown' || key === 'ArrowUp') {
        event.preventDefault();
        send({ kind: 'key', session: list.session, key });
        return;
      }
      // Enter yalnızca ok tuşlarıyla bir satır seçildiyse listeye gider;
      // yoksa formu gönderir.
      if (key === 'Enter' && list.selected) {
        event.preventDefault();
        event.stopPropagation();
        send({ kind: 'key', session: list.session, key });
      }
    },
    true,
  );

  // Kaydetme önerisi (Faz 9): gönderilen formun şifresi arka plana gider;
  // köken, sekme ve çerçeve arka planda gönderenden alınır.
  // Tasarım: resources/docs/sifre-kaydetme.md, "Gönderimi yakalamak".
  const CAPTURE_INTERVAL_MS = 1000;
  const lastCapture = new WeakMap();

  function capture(trigger) {
    const found = F.submission(trigger, document, window);
    const step = found ? null : F.usernameStep(trigger, document, window);
    if (!found && !step) return;
    const scope = trigger.form || (trigger.tagName === 'FORM' ? trigger : document);
    const now = Date.now();
    const last = lastCapture.get(scope);
    if (last !== undefined && now - last < CAPTURE_INTERVAL_MS) return;
    lastCapture.set(scope, now);
    if (found) {
      const message = { kind: 'captured', username: found.username, password: found.password };
      if (found.oldPassword) message.oldPassword = found.oldPassword;
      send(message);
    } else {
      // Kademeli giriş: parola sonraki sayfada istenecek.
      send({ kind: 'username', username: step });
    }
  }

  function formOfButton(el) {
    if (el.form) return el.form;
    for (let node = el.parentElement; node; node = node.parentElement) {
      if (String(node.tagName || '').toUpperCase() === 'FORM') return node;
    }
    return null;
  }

  document.addEventListener(
    'submit',
    (event) => {
      if (event.isTrusted) capture(fieldOf(event));
    },
    true,
  );

  document.addEventListener(
    'click',
    (event) => {
      if (!event.isTrusted) return;
      const target = fieldOf(event);
      if (!F.isSubmitLike(target)) return;
      // Düğmenin formu kaydedilir: ardından gelen submit aynı tetik sayılır.
      capture(formOfButton(target) || target);
    },
    true,
  );

  document.addEventListener(
    'keydown',
    (event) => {
      if (!event.isTrusted || event.key !== 'Enter') return;
      const field = fieldOf(event);
      if (F.isPassword(field)) capture(field.form || field);
    },
    true,
  );

  if (window.top === window) send({ kind: 'pageReady' });

  window.addEventListener('scroll', place, { passive: true, capture: true });
  window.addEventListener('resize', place, { passive: true });

  function fill(message) {
    if (location.origin !== message.origin) return 'originChanged';
    const remembered = list && list.field;
    const field =
      remembered && F.isVisible(remembered, window) ? remembered : F.deepActive(document);
    if (message.text !== undefined) {
      if (!F.isTextLike(field)) return 'noField';
      F.setValue(field, message.text, window);
      close();
      return 'ok';
    }
    const found = F.targets(field, document, window);
    let wrote = false;
    if (message.username !== undefined && found.username) {
      F.setValue(found.username, message.username, window);
      wrote = true;
    }
    if (message.password !== undefined && found.password) {
      F.setValue(found.password, message.password, window);
      wrote = true;
    }
    close();
    return wrote ? 'ok' : 'noField';
  }

  // Kaydetme şeridi (Faz 9): yalnızca en üst çerçevede, sağ üstte.
  const BAR_WIDTH = 360;
  let bar = null;

  function openBar() {
    if (window.top !== window) return false;
    closeBar();
    const session = randomSession();
    const { host, frame } = makeFrame(BAR_WIDTH, '12px');
    pin(host, { top: '12px', right: '12px', left: 'auto' });
    bar = { host, session, openedAt: Date.now() };
    document.documentElement.appendChild(host);
    host.showPopover();
    let barFrameId;
    try {
      barFrameId = browser.runtime.getFrameId(frame);
    } catch {
      closeBar();
      return false;
    }
    frame.src = browser.runtime.getURL('save.html') + '#' + session;
    send({ kind: 'barOpen', session, barFrameId });
    return true;
  }

  function closeBar() {
    if (!bar) return;
    const { host } = bar;
    bar = null;
    host.remove();
  }

  browser.runtime.onMessage.addListener((message) => {
    switch (message && message.kind) {
      case 'openBar':
        return Promise.resolve(openBar());
      case 'barSize':
        if (bar && message.session === bar.session) {
          const height = Math.max(0, Math.min(Number(message.height) || 0, 240));
          bar.host.style.setProperty('height', height + 'px', 'important');
        }
        return undefined;
      case 'barVisible': {
        const ok =
          !!bar &&
          message.session === bar.session &&
          Date.now() - bar.openedAt >= CLICK_GUARD_MS &&
          F.frameIsClear(bar.host, document, window, list ? [list.host] : []);
        return Promise.resolve(ok);
      }
      case 'closeBar':
        if (bar && message.session === bar.session) closeBar();
        return undefined;
      case 'context': {
        // Kısayol: odak bu çerçevedeyse kökeni ve kutu türünü söyler;
        // yoksa susar (başka bir çerçeve yanıtlar).
        if (!document.hasFocus()) return undefined;
        const field = F.deepActive(document);
        const kind = F.classify(field, document, window);
        if (!kind) return undefined;
        return Promise.resolve({
          origin: location.origin,
          frameId: browser.runtime.getFrameId(window),
          field: kind,
        });
      }
      case 'fill':
        return Promise.resolve(fill(message));
      case 'size':
        if (list && message.session === list.session) {
          const height = Math.max(0, Math.min(Number(message.height) || 0, 400));
          list.host.style.setProperty('height', height + 'px', 'important');
        }
        return undefined;
      case 'selected':
        if (list && message.session === list.session) list.selected = !!message.has;
        return undefined;
      case 'visible': {
        // Tıklama sayılsın mı: liste 300 ms'dir aynı yerde ve görünüyor.
        // Sayfa kabı kendi stiliyle de taşıyabilir: yer şimdi de okunur.
        if (list) guardMove();
        const ok =
          !!list &&
          message.session === list.session &&
          Date.now() - list.openedAt >= CLICK_GUARD_MS &&
          F.frameIsClear(list.host, document, window, bar ? [bar.host] : []);
        return Promise.resolve(ok);
      }
      case 'close':
        if (list && message.session === list.session) close();
        return undefined;
      default:
        return undefined;
    }
  });
})();
