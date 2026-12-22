/* KeyKey sitesi: ortalı büyük kasa kadranı sahnesi, kaydırmalı hareket ve demolar */
(function () {
  'use strict';

  var root = document.documentElement;
  root.classList.add('js');

  var motionQuery = window.matchMedia('(prefers-reduced-motion: reduce)');
  var reducedMotion = motionQuery.matches;

  function clamp(v, lo, hi) {
    return v < lo ? lo : v > hi ? hi : v;
  }

  function smoothstep(a, b, x) {
    var t = clamp((x - a) / (b - a), 0, 1);
    return t * t * (3 - 2 * t);
  }

  function easeOutCubic(t) {
    t = clamp(t, 0, 1);
    return 1 - Math.pow(1 - t, 3);
  }

  function easeInOutCubic(t) {
    t = clamp(t, 0, 1);
    return t < 0.5 ? 4 * t * t * t : 1 - Math.pow(-2 * t + 2, 3) / 2;
  }

  /* Dar ekran <details> menüsünü seçimde veya Esc ile kapat */
  var menu = document.querySelector('.bar-menu');
  if (menu) {
    var menuSummary = menu.querySelector('summary');
    menu.addEventListener('click', function (e) {
      if (e.target.closest('a')) menu.removeAttribute('open');
    });
    document.addEventListener('click', function (e) {
      if (menu.hasAttribute('open') && !menu.contains(e.target)) {
        menu.removeAttribute('open');
      }
    });
    document.addEventListener('keydown', function (e) {
      if (e.key === 'Escape' && menu.hasAttribute('open')) {
        menu.removeAttribute('open');
        if (menuSummary) menuSummary.focus();
      }
    });
  }

  /* =========================================================
     1. TEK rAF KAYDIRMA MOTORU (SIFIR LAYOUT OKUMASI)
     ========================================================= */
  var vaultStage = document.querySelector('[data-vault-stage]');
  var heroIntro = vaultStage ? vaultStage.querySelector('[data-hero-intro]') : null;
  var vaultRig = vaultStage ? vaultStage.querySelector('[data-vault-rig]') : null;
  var vaultRings = vaultStage ? vaultStage.querySelectorAll('[data-dial-ring]') : [];
  var vaultKnobs = vaultStage ? vaultStage.querySelectorAll('[data-dial-knob]') : [];
  var vaultLeft = vaultStage ? vaultStage.querySelector('[data-vault-left]') : null;
  var vaultRight = vaultStage ? vaultStage.querySelector('[data-vault-right]') : null;
  var doorEdges = vaultStage ? vaultStage.querySelectorAll('[data-door-edge]') : [];
  var vaultSeam = vaultStage ? vaultStage.querySelector('[data-vault-seam]') : null;
  var vaultGlow = vaultStage ? vaultStage.querySelector('[data-vault-glow]') : null;
  var vaultPhone = vaultStage ? vaultStage.querySelector('[data-vault-phone]') : null;
  var capLeft = vaultStage ? vaultStage.querySelector('[data-vault-cap-left]') : null;
  var capRight = vaultStage ? vaultStage.querySelector('[data-vault-cap-right]') : null;
  var stepDots = vaultStage ? vaultStage.querySelectorAll('[data-step-dot]') : [];

  var syncStage = document.querySelector('[data-sync-stage]');
  var syncPhone = syncStage ? syncStage.querySelector('[data-sync-phone]') : null;
  var syncDesktop = syncStage ? syncStage.querySelector('[data-sync-desktop]') : null;
  var syncFill = syncStage ? syncStage.querySelector('[data-sync-fill]') : null;
  var syncPacket = syncStage ? syncStage.querySelector('[data-sync-packet]') : null;
  var syncBridge = syncStage ? syncStage.querySelector('.sync-bridge') : null;

  var closeStage = document.querySelector('[data-close-stage]');
  var closeRing = closeStage ? closeStage.querySelector('[data-close-ring]') : null;
  var closeKnob = closeStage ? closeStage.querySelector('[data-close-knob]') : null;

  /* Kaydırmaya bağlı yönlü giriş öğeleri */
  var scrollInNodes = document.querySelectorAll('[data-scroll-in]');
  var scrollItems = [];
  for (var si = 0; si < scrollInNodes.length; si++) {
    scrollItems.push({
      el: scrollInNodes[si],
      dir: scrollInNodes[si].getAttribute('data-scroll-in'),
      top: 0,
      lastP: -1
    });
  }

  var m = {
    vw: window.innerWidth,
    vh: window.innerHeight,
    barH: 62,
    vaultTop: 0,
    vaultTravel: 1,
    dialInitY: 260,
    dialCenterScale: 1,
    syncTop: 0,
    syncHeight: 400,
    bridgeSpan: 120,
    closeTop: 0,
    closeHeight: 320,
    maxScroll: 1
  };

  var vis = { vault: true, sync: false, close: false };
  var lastVaultP = -1;
  var lastSyncS = -1;
  var lastCloseC = -1;
  var syncArrived = false;
  var rafId = 0;

  function measureAll() {
    m.vw = window.innerWidth;
    m.vh = window.innerHeight;
    m.barH = m.vw <= 680 ? 56 : 62;
    var sy = window.scrollY || window.pageYOffset || 0;
    var stickyH = Math.max(320, m.vh - m.barH);

    // data-scroll-in dönüşümleri sahne ve scrollHeight ölçümlerini bozmasın
    var prevTransforms = [];
    for (var p = 0; p < scrollItems.length; p++) {
      var prevT = scrollItems[p].el.style.transform;
      prevTransforms.push(prevT);
      if (prevT) scrollItems[p].el.style.transform = '';
    }

    if (vaultStage) {
      var vr = vaultStage.getBoundingClientRect();
      m.vaultTop = vr.top + sy - m.barH;
      m.vaultTravel = Math.max(1, vaultStage.offsetHeight - stickyH);

      if (heroIntro && vaultRig) {
        var dialSize = vaultRig.offsetWidth || 400;
        var introTop = heroIntro.offsetTop || 24;
        var introBot = introTop + heroIntro.offsetHeight;
        // İlk ekranda kadranın üst yarısı + K görünür, alt kenardan taşar
        var minTop = introBot + (m.vw < 680 ? 28 : 28);
        var idealTop = stickyH - dialSize * (m.vw < 680 ? 0.56 : 0.66);
        var maxTop = introBot + (m.vw < 680 ? 136 : 76);
        var dialTop = Math.max(minTop, Math.min(idealTop, maxTop));
        m.dialInitY = Math.round(dialTop + dialSize * 0.5 - stickyH * 0.5);
        // Dar ekranda kadran merkeze gelince ekran genişliğine tam sığsın
        m.dialCenterScale = m.vw < 700
          ? Math.min(1, (m.vw - 34) / Math.max(1, dialSize))
          : 1;
      }
    }

    if (syncStage) {
      var sr = syncStage.getBoundingClientRect();
      m.syncTop = sr.top + sy;
      m.syncHeight = Math.max(1, syncStage.offsetHeight);
    }

    if (syncBridge) {
      var isMob = m.vw < 900;
      m.bridgeSpan = Math.max(
        36,
        (isMob ? syncBridge.offsetHeight : syncBridge.offsetWidth) - (isMob ? 44 : 136)
      );
    }

    if (closeStage) {
      var cr = closeStage.getBoundingClientRect();
      m.closeTop = cr.top + sy;
      m.closeHeight = Math.max(1, closeStage.offsetHeight);
    }
    m.maxScroll = Math.max(1, document.documentElement.scrollHeight - m.vh);

    for (var i = 0; i < scrollItems.length; i++) {
      var it = scrollItems[i];
      it.top = it.el.getBoundingClientRect().top + sy;
      it.lastP = -1;
    }

    for (var r = 0; r < scrollItems.length; r++) {
      if (prevTransforms[r]) scrollItems[r].el.style.transform = prevTransforms[r];
    }

    lastVaultP = -1;
    lastSyncS = -1;
    lastCloseC = -1;
  }

  /* Şifre adımları: ileri (+90°), oturma, geri (-65°), oturma, ileri (+125°) */
  function dialAngle(p) {
    var a = 90 * easeInOutCubic(clamp(p / 0.17, 0, 1));
    var b = -65 * easeInOutCubic(clamp((p - 0.21) / 0.12, 0, 1));
    var c = 125 * easeInOutCubic(clamp((p - 0.36) / 0.11, 0, 1));
    return a + b + c;
  }

  function renderVault(p) {
    if (!vaultStage || reducedMotion) return;
    if (Math.abs(p - lastVaultP) < 0.0004) return;
    lastVaultP = p;

    // 1. Açılış metni yukarı kayıp solar (kadran yukarı çıkmadan önce biter)
    if (heroIntro) {
      var introOut = smoothstep(0.01, 0.17, p);
      heroIntro.style.opacity = (1 - introOut).toFixed(3);
      heroIntro.style.transform = 'translate3d(0,' + (-introOut * 68).toFixed(1) + 'px,0)';
      heroIntro.style.pointerEvents = introOut > 0.65 ? 'none' : '';
    }

    // Adım noktaları
    if (stepDots.length === 3) {
      stepDots[0].classList.toggle('is-lit', p >= 0.11);
      stepDots[1].classList.toggle('is-lit', p >= 0.27);
      stepDots[2].classList.toggle('is-lit', p >= 0.43);
    }

    // 2. Büyük kadran merkeze yükselir ve şifre adımlarıyla döner
    var rise = easeInOutCubic(clamp(p / 0.26, 0, 1));
    var rigY = m.dialInitY * (1 - rise);
    var rigScale = 1 + (m.dialCenterScale - 1) * rise;
    if (vaultRig) {
      vaultRig.style.transform = 'translate3d(0,' + rigY.toFixed(1) + 'px,0) scale(' + rigScale.toFixed(4) + ')';
    }

    var deg = dialAngle(p);
    var knobPulse = smoothstep(0.43, 0.48, p) * (1 - smoothstep(0.49, 0.56, p));
    var knobScale = 1 + knobPulse * 0.065;

    for (var i = 0; i < vaultRings.length; i++) {
      vaultRings[i].style.transform = 'rotate(' + deg.toFixed(2) + 'deg)';
    }
    for (var j = 0; j < vaultKnobs.length; j++) {
      vaultKnobs[j].style.transform = 'scale(' + knobScale.toFixed(4) + ')';
    }

    // 3. Işık kadranla birlikte yükselir, açılışta parlar, son halde sakinleşir
    if (vaultGlow) {
      var gOp = 0.42 + 0.18 * smoothstep(0, 0.45, p)
        + 0.40 * smoothstep(0.44, 0.58, p)
        - 0.34 * smoothstep(0.64, 0.90, p);
      var gSc = 0.88 + 0.10 * smoothstep(0, 0.45, p)
        + 0.24 * smoothstep(0.44, 0.60, p)
        - 0.22 * smoothstep(0.66, 0.90, p);
      vaultGlow.style.opacity = gOp.toFixed(3);
      vaultGlow.style.transform = 'translate3d(0,' + (rigY * 0.85).toFixed(1) + 'px,0) scale(' + gSc.toFixed(3) + ')';
    }

    // 4. Kapı yarık ışığı ve kesik kapak kenarı kalınlığı
    if (vaultSeam) {
      var seamOp = smoothstep(0.45, 0.50, p) * (1 - smoothstep(0.51, 0.60, p));
      var seamSc = 0.45 + 0.55 * smoothstep(0.45, 0.52, p);
      vaultSeam.style.opacity = seamOp.toFixed(3);
      vaultSeam.style.transform = 'scaleY(' + seamSc.toFixed(3) + ')';
    }

    var edgeOp = smoothstep(0.47, 0.52, p);
    for (var e = 0; e < doorEdges.length; e++) {
      doorEdges[e].style.opacity = edgeOp.toFixed(3);
    }

    // 5. İki kapak ekran dışına doğru açılır ve p=0.75'te tamamen kaybolur
    var split = easeInOutCubic(clamp((p - 0.48) / 0.27, 0, 1));
    var doorOp = 1 - smoothstep(0.61, 0.75, p);
    var doorTx = split * 124;
    if (vaultLeft && vaultRight) {
      vaultLeft.style.transform = 'translate3d(' + (-doorTx).toFixed(2) + '%,0,0)';
      vaultRight.style.transform = 'translate3d(' + doorTx.toFixed(2) + '%,0,0)';
      vaultLeft.style.opacity = doorOp.toFixed(3);
      vaultRight.style.opacity = doorOp.toFixed(3);
    }

    // 6. Telefon ortadan yükselir ve büyür
    if (vaultPhone) {
      var ph = easeOutCubic(clamp((p - 0.53) / 0.29, 0, 1));
      var phOp = smoothstep(0.53, 0.70, p);
      var phY = (1 - ph) * 68;
      var phSc = 0.74 + ph * 0.26;
      vaultPhone.style.opacity = phOp.toFixed(3);
      vaultPhone.style.transform = 'translate3d(0,' + phY.toFixed(1) + 'px,0) scale(' + phSc.toFixed(4) + ')';
    }

    // 7. Yan (mobilde alt) metinler kapaklar tamamen gittikten sonra (p >= 0.76) gelir
    var capP = easeOutCubic(clamp((p - 0.76) / 0.13, 0, 1));
    var isMob = m.vw < 900;
    if (capLeft) {
      capLeft.style.opacity = capP.toFixed(3);
      capLeft.style.transform = isMob
        ? 'translate3d(0,' + ((1 - capP) * 18).toFixed(1) + 'px,0)'
        : 'translate3d(' + (-(1 - capP) * 26).toFixed(1) + 'px,0,0)';
    }
    if (capRight) {
      capRight.style.opacity = capP.toFixed(3);
      capRight.style.transform = isMob
        ? 'translate3d(0,' + ((1 - capP) * 22).toFixed(1) + 'px,0)'
        : 'translate3d(' + ((1 - capP) * 26).toFixed(1) + 'px,0,0)';
    }
  }

  /* Özellik parçaları ve başlıklar: kaydırmaya bağlı yönlü giriş, okunurken sabit */
  function renderScrollIns(sy) {
    if (reducedMotion || !scrollItems.length) return;
    var enterStart = m.vh * 0.98;
    var enterSpan = Math.max(180, m.vh * 0.34);
    var xScale = m.vw < 700 ? 0.42 : 1;

    for (var i = 0; i < scrollItems.length; i++) {
      var it = scrollItems[i];
      var relTop = it.top - sy;
      // Görünümün çok üstünde veya çok altındaysa atla
      if (relTop > m.vh + 160 && it.lastP === 0) continue;
      if (relTop < -400 && it.lastP === 1) continue;

      var raw = clamp((enterStart - relTop) / enterSpan, 0, 1);
      var p = easeOutCubic(raw);
      if (Math.abs(p - it.lastP) < 0.002) continue;
      it.lastP = p;

      var inv = 1 - p;
      var tx = 0;
      var ty = inv * 28;
      var sc = 0.955 + p * 0.045;
      if (it.dir === 'left') {
        tx = -inv * 36 * xScale;
        ty = inv * 24;
      } else if (it.dir === 'right') {
        tx = inv * 36 * xScale;
        ty = inv * 26;
      } else {
        ty = inv * 34;
        sc = 0.965 + p * 0.035;
      }

      it.el.style.opacity = (0.12 + p * 0.88).toFixed(3);
      it.el.style.transform = 'translate3d(' + tx.toFixed(1) + 'px,' + ty.toFixed(1) + 'px,0) scale(' + sc.toFixed(4) + ')';
    }
  }

  /* Eşitleme: telefon soldan, bilgisayar sağdan yaklaşır; paket varınca vurgu */
  function renderSync(sy) {
    if (!syncStage || reducedMotion) return;
    var start = m.syncTop - m.vh * 0.86;
    var end = m.syncTop + m.syncHeight * 0.42 - m.vh * 0.28;
    var s = clamp((sy - start) / Math.max(1, end - start), 0, 1);
    if (Math.abs(s - lastSyncS) < 0.001) return;
    lastSyncS = s;

    var isMob = m.vw < 900;
    var approach = easeOutCubic(clamp(s / 0.46, 0, 1));
    var invA = 1 - approach;

    if (syncPhone) {
      syncPhone.style.opacity = (0.2 + approach * 0.8).toFixed(3);
      syncPhone.style.transform = isMob
        ? 'translate3d(0,' + (-invA * 24).toFixed(1) + 'px,0)'
        : 'translate3d(' + (-invA * 56).toFixed(1) + 'px,0,0)';
    }
    if (syncDesktop) {
      syncDesktop.style.opacity = (0.2 + approach * 0.8).toFixed(3);
      syncDesktop.style.transform = isMob
        ? 'translate3d(0,' + (invA * 32).toFixed(1) + 'px,0)'
        : 'translate3d(' + (invA * 56).toFixed(1) + 'px,0,0)';
    }

    var pkt = easeInOutCubic(clamp((s - 0.18) / 0.68, 0, 1));
    var offset = (pkt - 0.5) * m.bridgeSpan;
    if (syncFill && syncPacket) {
      if (isMob) {
        syncFill.style.transform = 'scaleY(' + pkt.toFixed(3) + ')';
        syncPacket.style.transform = 'translate3d(0,' + offset.toFixed(1) + 'px,0)';
      } else {
        syncFill.style.transform = 'scaleX(' + pkt.toFixed(3) + ')';
        syncPacket.style.transform = 'translate3d(' + offset.toFixed(1) + 'px,0,0)';
      }
    }

    if (pkt >= 0.96 && !syncArrived) {
      syncArrived = true;
      syncStage.classList.add('is-arrived');
    } else if (pkt < 0.55 && syncArrived) {
      syncArrived = false;
      syncStage.classList.remove('is-arrived');
    }
  }

  /* Kapanış kadranı: kaydırdıkça 135° → 0° döner ve kilitlenir */
  function renderCloseDial(sy) {
    if (!closeStage || !closeRing || reducedMotion) return;
    var start = Math.max(0, m.closeTop - m.vh * 0.94);
    var end = Math.max(start + 120, m.maxScroll - 16);
    var c = clamp((sy - start) / Math.max(1, end - start), 0, 1);
    if (Math.abs(c - lastCloseC) < 0.001) return;
    lastCloseC = c;

    var lockP = easeOutCubic(clamp(c / 0.86, 0, 1));
    var deg = 135 * (1 - lockP);
    closeRing.style.transform = 'rotate(' + deg.toFixed(2) + 'deg)';

    if (closeKnob) {
      // Kilit otururken kısa tık hissi
      var click = smoothstep(0.82, 0.90, c) * (1 - smoothstep(0.91, 1.0, c));
      var sc = 1 - click * 0.045;
      closeKnob.style.transform = 'scale(' + sc.toFixed(4) + ')';
    }
  }

  function clearAllInline() {
    if (rafId) {
      window.cancelAnimationFrame(rafId);
      rafId = 0;
    }
    var list = [
      heroIntro, vaultRig, vaultLeft, vaultRight, vaultSeam, vaultGlow,
      vaultPhone, capLeft, capRight, syncPhone, syncDesktop, syncFill,
      syncPacket, closeRing, closeKnob
    ];
    for (var i = 0; i < list.length; i++) {
      if (list[i]) list[i].removeAttribute('style');
    }
    for (var r = 0; r < vaultRings.length; r++) vaultRings[r].removeAttribute('style');
    for (var k = 0; k < vaultKnobs.length; k++) vaultKnobs[k].removeAttribute('style');
    for (var e = 0; e < doorEdges.length; e++) doorEdges[e].removeAttribute('style');
    for (var d = 0; d < stepDots.length; d++) stepDots[d].classList.remove('is-lit');
    for (var s = 0; s < scrollItems.length; s++) {
      scrollItems[s].el.removeAttribute('style');
      scrollItems[s].lastP = -1;
    }
    if (syncStage) syncStage.classList.remove('is-arrived');
    syncArrived = false;
    lastVaultP = -1;
    lastSyncS = -1;
    lastCloseC = -1;
  }

  function tickScroll() {
    rafId = 0;
    if (reducedMotion) return;
    var sy = window.scrollY || window.pageYOffset || 0;
    if (vis.vault && vaultStage) {
      var p = clamp((sy - m.vaultTop) / m.vaultTravel, 0, 1);
      renderVault(p);
    }
    renderScrollIns(sy);
    if (vis.sync && syncStage) renderSync(sy);
    if (vis.close && closeStage) renderCloseDial(sy);
  }

  function requestTick() {
    if (!rafId && !reducedMotion) {
      rafId = window.requestAnimationFrame(tickScroll);
    }
  }

  if (vaultStage || syncStage || closeStage || scrollItems.length) {
    if ('IntersectionObserver' in window) {
      var sceneObs = new IntersectionObserver(function (entries) {
        for (var i = 0; i < entries.length; i++) {
          var t = entries[i].target;
          if (t === vaultStage) vis.vault = entries[i].isIntersecting;
          if (t === syncStage) vis.sync = entries[i].isIntersecting;
          if (t === closeStage) vis.close = entries[i].isIntersecting;
        }
        requestTick();
      }, { rootMargin: '260px 0px' });

      if (vaultStage) sceneObs.observe(vaultStage);
      if (syncStage) sceneObs.observe(syncStage);
      if (closeStage) sceneObs.observe(closeStage);
    } else {
      vis.vault = vis.sync = vis.close = true;
    }

    measureAll();
    if (!reducedMotion) tickScroll();

    // Yazı tipleri yüklenince yükseklikler hafifçe değişebilir; bir kez daha ölç
    if (document.fonts && document.fonts.ready) {
      document.fonts.ready.then(function () {
        measureAll();
        requestTick();
      });
    }

    window.addEventListener('scroll', requestTick, { passive: true });
    window.addEventListener('resize', function () {
      measureAll();
      if (!reducedMotion) {
        if (rafId) {
          window.cancelAnimationFrame(rafId);
          rafId = 0;
        }
        tickScroll();
      }
    }, { passive: true });
  }

  /* =========================================================
     2. CANLI 2FA KODLARI (GÖRÜNÜR DEĞİLKEN DURUR)
     ========================================================= */
  var syncTotpRun = null;
  var demo2fa = document.querySelector('[data-demo-2fa]');
  if (demo2fa) {
    var sampleCodes = [
      ['880 994', '355 900', '243 750', '668 660', '514 209'],
      ['176 925', '310 045', '428 168', '363 439', '902 417']
    ];
    var codeEls = demo2fa.querySelectorAll('[data-totp-code]');
    var arcEls = demo2fa.querySelectorAll('[data-totp-arc]');
    var secEls = demo2fa.querySelectorAll('[data-totp-sec]');

    var PERIOD = 30000;
    var CIRC = 2 * Math.PI * 16;
    var elapsed = 21000;
    var stepIndex = 0;
    var lastTs = 0;
    var totpVisible = false;
    var totpRaf = 0;

    function paintTotp(remMs) {
      var frac = clamp(remMs / PERIOD, 0, 1);
      var sec = Math.max(1, Math.ceil(remMs / 1000));
      var dash = (CIRC * (1 - frac)).toFixed(2);
      for (var i = 0; i < arcEls.length; i++) {
        arcEls[i].style.strokeDashoffset = dash;
      }
      for (var j = 0; j < secEls.length; j++) {
        if (secEls[j].textContent !== String(sec)) {
          secEls[j].textContent = String(sec);
        }
      }
      demo2fa.classList.toggle('is-ending', sec <= 5);
    }

    function rotateCodes() {
      stepIndex = (stepIndex + 1) % sampleCodes[0].length;
      for (var i = 0; i < codeEls.length; i++) codeEls[i].classList.add('is-flip');
      window.setTimeout(function () {
        for (var k = 0; k < codeEls.length; k++) {
          codeEls[k].textContent = sampleCodes[k][stepIndex];
          codeEls[k].classList.remove('is-flip');
        }
      }, 140);
    }

    function loopTotp(ts) {
      totpRaf = 0;
      if (!totpVisible || document.hidden || reducedMotion) {
        lastTs = 0;
        return;
      }
      if (lastTs) {
        elapsed += ts - lastTs;
        if (elapsed >= PERIOD) {
          elapsed %= PERIOD;
          rotateCodes();
        }
      }
      lastTs = ts;
      paintTotp(PERIOD - elapsed);
      totpRaf = window.requestAnimationFrame(loopTotp);
    }

    syncTotpRun = function () {
      if (totpVisible && !document.hidden && !reducedMotion) {
        if (!totpRaf) {
          lastTs = 0;
          totpRaf = window.requestAnimationFrame(loopTotp);
        }
      } else if (totpRaf) {
        window.cancelAnimationFrame(totpRaf);
        totpRaf = 0;
        lastTs = 0;
      }
    };

    paintTotp(PERIOD - elapsed);

    if ('IntersectionObserver' in window) {
      var totpObs = new IntersectionObserver(function (entries) {
        totpVisible = entries[0].isIntersecting;
        syncTotpRun();
      }, { threshold: 0.1 });
      totpObs.observe(demo2fa);
    } else {
      totpVisible = true;
      syncTotpRun();
    }

    document.addEventListener('visibilitychange', syncTotpRun);
  }

  /* =========================================================
     3. OTOMATİK DOLDURMA DEMOSU (BİR KEZ, TIKLAYINCA TEKRAR)
     ========================================================= */
  var settleFillOnReduce = null;
  var demoFill = document.querySelector('[data-demo-fill]');
  if (demoFill) {
    var fillTimers = [];
    var fillPlayed = false;

    function clearFillTimers() {
      while (fillTimers.length) window.clearTimeout(fillTimers.pop());
    }

    settleFillOnReduce = function () {
      clearFillTimers();
      demoFill.className = 'demo-fill is-filled';
    };

    function playAutofill() {
      clearFillTimers();
      if (reducedMotion) {
        demoFill.className = 'demo-fill is-filled';
        return;
      }
      demoFill.className = 'demo-fill';
      fillTimers.push(window.setTimeout(function () {
        demoFill.classList.add('is-suggesting');
      }, 240));
      fillTimers.push(window.setTimeout(function () {
        demoFill.classList.add('is-tapped');
      }, 940));
      fillTimers.push(window.setTimeout(function () {
        demoFill.classList.remove('is-tapped');
        demoFill.classList.add('is-user');
      }, 1180));
      fillTimers.push(window.setTimeout(function () {
        demoFill.classList.remove('is-suggesting');
        demoFill.classList.add('is-filled');
      }, 1460));
    }

    demoFill.addEventListener('click', function () {
      fillPlayed = true;
      playAutofill();
    });

    if (!reducedMotion && 'IntersectionObserver' in window) {
      var fillObs = new IntersectionObserver(function (entries, obs) {
        if (!entries[0].isIntersecting || fillPlayed) return;
        fillPlayed = true;
        playAutofill();
        obs.unobserve(demoFill);
      }, { threshold: 0.35 });
      fillObs.observe(demoFill);
    }
  }

  /* =========================================================
     4. KASA SAĞLIĞI (100'E SAYAR, BİR KEZ)
     ========================================================= */
  var settleHealthOnReduce = null;
  var demoHealth = document.querySelector('[data-demo-health]');
  if (demoHealth) {
    var scoreEl = demoHealth.querySelector('[data-health-score]');
    var barEl = demoHealth.querySelector('[data-health-bar]');
    var healthDone = false;
    var healthRaf = 0;

    settleHealthOnReduce = function () {
      healthDone = true;
      if (healthRaf) {
        window.cancelAnimationFrame(healthRaf);
        healthRaf = 0;
      }
      if (scoreEl) scoreEl.textContent = '100';
      if (barEl) barEl.removeAttribute('style');
    };

    if (scoreEl && barEl && !reducedMotion && 'IntersectionObserver' in window) {
      if (demoHealth.getBoundingClientRect().top > window.innerHeight * 0.92) {
        scoreEl.textContent = '0';
        barEl.style.transform = 'scaleX(0)';
      }
      var healthObs = new IntersectionObserver(function (entries, obs) {
        if (!entries[0].isIntersecting || healthDone) return;
        healthDone = true;
        obs.unobserve(demoHealth);
        if (reducedMotion) {
          scoreEl.textContent = '100';
          barEl.removeAttribute('style');
          return;
        }
        var t0 = 0;
        var dur = 920;
        function stepHealth(ts) {
          healthRaf = 0;
          if (reducedMotion) {
            scoreEl.textContent = '100';
            barEl.removeAttribute('style');
            return;
          }
          if (!t0) t0 = ts;
          var p = easeOutCubic((ts - t0) / dur);
          scoreEl.textContent = String(Math.round(p * 100));
          barEl.style.transform = 'scaleX(' + p.toFixed(4) + ')';
          if (ts - t0 < dur) {
            healthRaf = window.requestAnimationFrame(stepHealth);
          } else {
            scoreEl.textContent = '100';
            barEl.style.transform = 'scaleX(1)';
          }
        }
        healthRaf = window.requestAnimationFrame(stepHealth);
      }, { threshold: 0.3 });
      healthObs.observe(demoHealth);
    }
  }

  /* =========================================================
     5. PAROLA ÜRETİCİ (crypto.getRandomValues)
     ========================================================= */
  var demoGen = document.querySelector('[data-demo-gen]');
  if (demoGen) {
    var genOut = demoGen.querySelector('[data-gen-out]');
    var genBtn = demoGen.querySelector('[data-gen-btn]');

    var LOWER = 'abcdefghijkmnopqrstuvwxyz';
    var UPPER = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    var DIGITS = '23456789';
    var SYMS = '!@#$%&*-+?';
    var ALL = LOWER + UPPER + DIGITS + SYMS;

    function randInt(max) {
      var buf = new Uint32Array(1);
      var limit = Math.floor(0x100000000 / max) * max;
      var val;
      do {
        window.crypto.getRandomValues(buf);
        val = buf[0];
      } while (val >= limit);
      return val % max;
    }

    function generatePassword(len) {
      var chars = [
        LOWER[randInt(LOWER.length)],
        UPPER[randInt(UPPER.length)],
        DIGITS[randInt(DIGITS.length)],
        SYMS[randInt(SYMS.length)]
      ];
      while (chars.length < len) chars.push(ALL[randInt(ALL.length)]);
      for (var i = chars.length - 1; i > 0; i--) {
        var j = randInt(i + 1);
        var tmp = chars[i];
        chars[i] = chars[j];
        chars[j] = tmp;
      }
      return chars.join('');
    }

    function renderPassword(str) {
      if (!genOut) return;
      genOut.textContent = '';
      for (var i = 0; i < str.length; i++) {
        var ch = str[i];
        var span = document.createElement('span');
        if (DIGITS.indexOf(ch) !== -1 || (ch >= '0' && ch <= '9')) {
          span.className = 'ch-num';
        } else if (SYMS.indexOf(ch) !== -1 || !(/[a-zA-Z0-9]/.test(ch))) {
          span.className = 'ch-sym';
        }
        span.textContent = ch;
        genOut.appendChild(span);
      }
    }

    if (genOut) renderPassword(genOut.textContent.trim());

    if (genBtn && window.crypto && window.crypto.getRandomValues) {
      var scrambleTimer = 0;
      genBtn.addEventListener('click', function () {
        if (scrambleTimer) window.clearInterval(scrambleTimer);
        var target = generatePassword(16);
        if (reducedMotion) {
          renderPassword(target);
          return;
        }
        var frame = 0;
        scrambleTimer = window.setInterval(function () {
          frame++;
          if (frame >= 5) {
            window.clearInterval(scrambleTimer);
            scrambleTimer = 0;
            renderPassword(target);
          } else {
            renderPassword(generatePassword(16));
          }
        }, 36);
      });
    }
  }

  /* Hareket tercihi değişirse uyarla */
  if (motionQuery.addEventListener) {
    motionQuery.addEventListener('change', function (e) {
      reducedMotion = e.matches;
      if (reducedMotion) {
        clearAllInline();
        if (settleFillOnReduce) settleFillOnReduce();
        if (settleHealthOnReduce) settleHealthOnReduce();
      } else {
        measureAll();
        requestTick();
      }
      if (syncTotpRun) syncTotpRun();
    });
  }
})();
