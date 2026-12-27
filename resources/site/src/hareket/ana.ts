import { hazirla } from './duvar';
import type { Dil } from '../icerik/site';

const SERIT_HIZI = 22; // px/sn
const TUR = 26000; // ms
const TAU_DONUS = 700; // ms
const SIFRE_KAR = '0123456789abcdef·#*$%!';

const kok = document.documentElement;
const dil: Dil = kok.lang === 'en' ? 'en' : 'tr';
const azalt = matchMedia('(prefers-reduced-motion: reduce)');

// 1. Cihaza göre birincil indirme düğmesi
function cihazaGoreIndir() {
  const dugme = document.querySelector<HTMLAnchorElement>('[data-birincil-indir]');
  if (!dugme) return;
  const ua = navigator.userAgent || '';
  if (/Android/i.test(ua)) {
    const adres = dugme.dataset.androidHref;
    const metin = dugme.dataset.androidMetin;
    if (adres && metin) {
      dugme.href = adres;
      dugme.textContent = metin;
    }
  } else if (/Windows/i.test(ua)) {
    const adres = dugme.dataset.windowsHref;
    const metin = dugme.dataset.windowsMetin;
    if (adres && metin) {
      dugme.href = adres;
      dugme.textContent = metin;
      dugme.setAttribute('download', '');
    }
  }
}

// 2. Kasa kilit / açma gösterimi (JS yoksa açık hâl görünür; JS varsa kilitli başlar)
function kasaKur() {
  const kutu = document.querySelector<HTMLElement>('[data-kasa-gosterim]');
  const dugme = kutu?.querySelector<HTMLButtonElement>('[data-kasa-dugme]');
  const duyuru = kutu?.querySelector<HTMLElement>('[data-kasa-duyuru]');
  const etiket = kutu?.querySelector<HTMLElement>('[data-kasa-etiket]');
  const degerler = Array.from(kutu?.querySelectorAll<HTMLElement>('[data-kasa-deger]') ?? []);
  if (!kutu || !dugme || !degerler.length) return;

  let acik = false;
  let zamanlayicilar: number[] = [];

  const temizle = () => {
    for (const id of zamanlayicilar) clearTimeout(id);
    zamanlayicilar = [];
  };

  function anindaUygula(yeniAcik: boolean, bildir: boolean) {
    temizle();
    acik = yeniAcik;
    kutu!.dataset.durum = acik ? 'acik' : 'kilitli';
    dugme!.setAttribute('aria-pressed', String(acik));
    dugme!.textContent = acik ? dugme!.dataset.kilitleMetin || '' : dugme!.dataset.acMetin || '';
    if (etiket) etiket.textContent = acik ? etiket.dataset.acikEtiket || '' : etiket.dataset.kilitliEtiket || '';
    for (const el of degerler) {
      el.textContent = acik ? el.dataset.acik || '' : el.dataset.sifreli || '';
      el.classList.toggle('cozuldu', acik);
    }
    if (bildir && duyuru) {
      duyuru.textContent = acik ? duyuru.dataset.acikDurum || '' : duyuru.dataset.kilitliDurum || '';
    }
  }

  function cozulerekAc() {
    temizle();
    acik = true;
    kutu!.dataset.durum = 'acik';
    dugme!.setAttribute('aria-pressed', 'true');
    dugme!.textContent = dugme!.dataset.kilitleMetin || '';
    if (etiket) etiket.textContent = etiket.dataset.acikEtiket || '';
    if (duyuru) duyuru.textContent = duyuru.dataset.acikDurum || '';

    degerler.forEach((el, sira) => {
      const hedef = el.dataset.acik || '';
      const adimSayisi = 6;
      const gecikme = sira * 85;
      for (let adim = 1; adim <= adimSayisi; adim++) {
        const id = window.setTimeout(() => {
          if (!acik) return;
          if (adim === adimSayisi) {
            el.textContent = hedef;
            el.classList.add('cozuldu');
            return;
          }
          const sabit = Math.floor((hedef.length * adim) / adimSayisi);
          let karisik = hedef.slice(0, sabit);
          for (let j = sabit; j < hedef.length; j++) {
            const ch = hedef[j];
            karisik += ch === ' ' || ch === '·' ? ch : SIFRE_KAR[(j * 7 + adim * 5 + sira) % SIFRE_KAR.length];
          }
          el.textContent = karisik;
        }, gecikme + adim * 34);
        zamanlayicilar.push(id);
      }
    });
  }

  // JS etkinse başlangıçta kilitli duruma al ve düğmeyi göster.
  dugme.hidden = false;
  anindaUygula(false, false);

  dugme.addEventListener('click', () => {
    if (acik) {
      anindaUygula(false, true);
    } else if (azalt.matches) {
      anindaUygula(true, true);
    } else {
      cozulerekAc();
    }
  });
}

// 3. Akan şerit + şifreli arka plan duvarı
function sahneKur() {
  const alan = document.querySelector<HTMLElement>('.alan');
  const duvarEl = alan?.querySelector<HTMLElement>('.duvar');
  const akis = document.querySelector<HTMLElement>('.akis');

  function seritAyarla() {
    if (!akis) return;
    akis.style.setProperty('--sure', `${akis.scrollWidth / 6 / SERIT_HIZI}s`);
  }

  seritAyarla();
  if (!alan || !duvarEl) return;

  let en = 0;
  let boy = 0;
  let duvar = hazirla(duvarEl, alan.clientWidth || window.innerWidth, alan.clientHeight || window.innerHeight, dil);
  let duvarAcik = true;
  let hedef: { x: number; y: number } | null = null;
  let ix = NaN;
  let iy = NaN;
  let aci = 0.55;
  let kare = 0;
  let bekle = 0;
  let son = 0;
  let kayma = scrollY;
  let dokunus = 0;

  const turX = () => en * (en < 900 ? 0.5 + 0.3 * Math.cos(aci) : 0.64 + 0.24 * Math.cos(aci));
  const turY = () => boy * (en < 900 ? 0.72 + 0.08 * Math.sin(2 * aci) : 0.46 + 0.28 * Math.sin(aci));

  function iste() {
    if (kare || document.hidden) return;
    clearTimeout(bekle);
    kare = requestAnimationFrame(guncelle);
  }

  function guncelle(zaman: number) {
    kare = 0;
    if (document.hidden) return;
    const dt = son ? Math.min(50, zaman - son) : 16;
    son = zaman;
    const hareket = !azalt.matches;
    const kodAcik = kayma < boy + 120;

    if (!hedef) aci = (aci + (dt / TUR) * 2 * Math.PI) % (2 * Math.PI);
    const a = hedef ? hedef.x : turX();
    const b = hedef ? hedef.y + kayma : turY();
    const kd = hedef || Number.isNaN(ix) ? 1 : 1 - Math.exp(-dt / TAU_DONUS);
    ix = kd === 1 ? a : ix + (a - ix) * kd;
    iy = kd === 1 ? b : iy + (b - iy) * kd;

    if (kodAcik !== duvarAcik) {
      duvarAcik = kodAcik;
      alan!.classList.toggle('durgun', !kodAcik);
      if (!kodAcik) duvar.sondur();
    }

    const sonra = kodAcik && hareket ? duvar.ciz(ix, iy, !!hedef, zaman) : Infinity;
    if (sonra === 0) iste();
    else if (sonra < Infinity) bekle = window.setTimeout(iste, sonra);
    else son = 0;
  }

  function kur() {
    seritAyarla();
    en = alan!.clientWidth;
    boy = alan!.clientHeight;
    if (!en || !boy) return;
    duvarAcik = true;
    alan!.classList.remove('durgun');
    duvar = hazirla(duvarEl!, en, boy, dil);
    kayma = scrollY;
    iste();
  }

  function takip(e: PointerEvent) {
    if (azalt.matches) return;
    clearTimeout(dokunus);
    hedef = { x: e.clientX, y: e.clientY };
    iste();
  }

  function birak() {
    clearTimeout(dokunus);
    hedef = null;
    iste();
  }

  window.addEventListener('pointermove', takip);
  window.addEventListener('pointerdown', (e) => {
    if (e.pointerType === 'touch') takip(e);
  });
  kok.addEventListener('pointerleave', (e) => {
    if (e.pointerType !== 'touch') birak();
  });
  window.addEventListener('pointerup', (e) => {
    if (e.pointerType !== 'touch') return;
    clearTimeout(dokunus);
    dokunus = window.setTimeout(birak, 1400);
  });
  window.addEventListener('pointercancel', birak);
  window.addEventListener('blur', birak);
  window.addEventListener(
    'scroll',
    () => {
      kayma = scrollY;
      iste();
    },
    { passive: true },
  );
  document.addEventListener('visibilitychange', () => {
    kok.classList.toggle('duraklat', document.hidden);
    if (document.hidden) {
      cancelAnimationFrame(kare);
      clearTimeout(bekle);
      kare = son = 0;
    } else {
      iste();
    }
  });
  azalt.addEventListener('change', () => {
    birak();
    kur();
  });
  new ResizeObserver(kur).observe(alan);
  document.fonts.ready.then(kur);
  kur();
}

cihazaGoreIndir();
kasaKur();
sahneKur();
