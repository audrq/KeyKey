// Açılış sahnesi: giriş → dönen kadran → kasa açılır, ilk içerik görünür.
// Sahne iki ekran boyundadır ve içi yapışıktır; ilerleme (u) yalnız kaydırma konumundan okunur.
// Üstteyken tek hareket bütün sahneyi oynatır, sahneden sonrası tarayıcının kendi kaydırmasıdır.
import { hazirla } from './duvar';

const SERIT_HIZI = 22; // px/sn
const TUR = 26000; // ms, ışığın kendi başına bir turu
const TAU_DONUS = 700; // ms, imleç gidince ışığın kendi yoluna dönüşü
const SURE = 2900; // ms, sahnenin baştan sona oynaması
const GERI_CARPANI = .62;
const SUSKUNLUK = 140; // ms, bu kadar ara yeni tekerlek hareketi sayılır

const kok = document.documentElement;
const uygun = matchMedia('(min-height: 37.5em) and (prefers-reduced-motion: no-preference)');
const azalt = matchMedia('(prefers-reduced-motion: reduce)');

const sinirla = (t: number) => Math.max(0, Math.min(1, t));
const yumusak = (t: number) => {
  const s = sinirla(t);
  return s * s * (3 - 2 * s);
};
const oturus = (t: number) => 1 - (1 - sinirla(t)) ** 4;
// u içindeki [a, b] aralığını 0–1'e çevirir.
const ara = (u: number, a: number, b: number) => sinirla((u - a) / (b - a));

export function sahneKur() {
  const bul = (s: string) => document.querySelector<HTMLElement>(s)!;
  const sahne = bul('.sahne');
  const alan = bul('.alan');
  const menu = bul('.menu');
  const giris = bul('.giris');
  const harfler = Array.from(giris.querySelectorAll<HTMLElement>('h1 span'));
  const cubuk = giris.querySelector<HTMLElement>('h1 i')!;
  const alt = giris.querySelector<HTMLElement>('p')!;
  const ipucu = bul('.ipucu');
  const serit = bul('.serit');
  const akis = bul('.akis');
  const kadran = bul('.kadran');
  const yarilar = Array.from(kadran.querySelectorAll<HTMLElement>('.kadran-yari'));
  const halkalar = Array.from(kadran.querySelectorAll<SVGElement>('.kadran-halka'));
  const isik = bul('.kadran-isik');
  const metin = bul('.acilis-metin');
  const gorsel = bul('.acilis-gorsel');
  const parcalar = [alan, ...harfler, cubuk, alt, ipucu, serit, kadran, ...yarilar, isik, metin, gorsel];

  let canli: boolean | undefined;
  let yol = 1, mesafe = 0, u = -1;

  // --- Kaydırmaya bağlı çizim ---
  function yerlestir(yeni: number) {
    if (yeni === u) return;
    u = yeni;
    alan.style.opacity = String(1 - ara(u, 0, .12));
    alan.style.visibility = u < .12 ? '' : 'hidden';
    serit.style.transform = `translateY(${-mesafe * yumusak(ara(u, 0, .36))}px)`;
    ipucu.style.opacity = String(1 - ara(u, 0, .05));

    const orta = (harfler.length - 1) / 2;
    harfler.forEach((h, i) => {
      const t = yumusak(ara(u, i * .008, .3 + i * .008));
      const yan = (i - orta) * t;
      h.style.transform = t ? `translate(${yan * .42}em,${-.25 * t}em) scale(${1 + 1.1 * t * t}) rotate(${yan * 2}deg)` : '';
      h.style.opacity = String(1 - sinirla(t * 1.15));
    });
    const a = yumusak(ara(u, 0, .17));
    alt.style.opacity = String(1 - a);
    alt.style.transform = a ? `scale(${1 + .08 * a})` : '';
    cubuk.style.visibility = u > .015 ? 'hidden' : '';
    giris.style.visibility = u < .4 ? '' : 'hidden';

    // Kadran belirir, üç adımda döner (sağa, sola, sağa), sonra ikiye ayrılır.
    const gel = yumusak(ara(u, .13, .3));
    const ayril = yumusak(ara(u, .63, .84));
    const aci = 90 * yumusak(ara(u, .2, .36)) - 65 * yumusak(ara(u, .38, .47)) + 125 * yumusak(ara(u, .49, .6));
    kadran.style.visibility = gel && ayril < 1 ? 'visible' : 'hidden';
    kadran.style.opacity = String(gel * (1 - ara(ayril, .45, 1)));
    kadran.style.transform = `scale(${.72 + .28 * gel + .12 * ayril})`;
    for (const h of halkalar) h.style.transform = `rotate(${aci}deg)`;
    yarilar.forEach((y, i) => { y.style.transform = `translateX(${(i ? 1 : -1) * 92 * ayril}%)` });
    isik.style.opacity = String(ara(u, .58, .66) * (1 - ara(u, .74, .9)));
    isik.style.transform = `scale(${.5 + 1.1 * ara(u, .58, .88)})`;

    // Kasanın içinden ilk içerik çıkar.
    const g = oturus(ara(u, .68, .97)), m = oturus(ara(u, .74, 1));
    gorsel.style.opacity = String(ara(u, .68, .8));
    gorsel.style.transform = g < 1 ? `translateX(${-9 * (1 - g)}vw) scale(${.8 + .2 * g})` : '';
    metin.style.opacity = String(ara(u, .74, .88));
    metin.style.transform = m < 1 ? `translateX(${6 * (1 - m)}vw)` : '';
    metin.style.visibility = gorsel.style.visibility = u > .66 ? '' : 'hidden';
  }

  // --- Kendiliğinden iniş ---
  let oynuyor = 0, yon = 0, sonOlay = -Infinity, yut = false;

  function oynat(asagi: boolean) {
    const bas = scrollY, son = asagi ? yol : 0;
    yon = asagi ? 1 : -1;
    cancelAnimationFrame(oynuyor);
    if (Math.abs(son - bas) < 1) { oynuyor = 0; return }
    const sure = Math.max(500, SURE * Math.sqrt(Math.abs(son - bas) / yol) * (asagi ? 1 : GERI_CARPANI));
    let ilk = 0;
    const adim = (z: number) => {
      ilk ||= z;
      const t = sinirla((z - ilk) / sure);
      // Uçlarda yumuşak, ortada düz: kadranın dönüşü sabit hızda okunur.
      const e = t < .15 ? t * t / .255 : t > .85 ? 1 - (1 - t) ** 2 / .255 : (t - .075) / .85;
      scrollTo({ top: bas + (son - bas) * e, behavior: 'instant' });
      oynuyor = t < 1 ? requestAnimationFrame(adim) : 0;
    };
    oynuyor = requestAnimationFrame(adim);
  }
  function durdur() {
    cancelAnimationFrame(oynuyor);
    oynuyor = 0;
  }

  // Sahnenin içindeyken ya da tam sınırındayken hareketi sahne karşılar.
  const sahnede = (s: number) => s > 0 ? scrollY < yol - 1 : scrollY > 0 && scrollY <= yol + 1;

  window.addEventListener('wheel', e => {
    if (!canli || e.ctrlKey || e.shiftKey || Math.abs(e.deltaX) > Math.abs(e.deltaY) || !e.deltaY) return;
    const s = Math.sign(e.deltaY);
    const sustu = e.timeStamp - sonOlay > SUSKUNLUK;
    sonOlay = e.timeStamp;
    if (sustu) yut = false;
    // Aşağıda başlamış kaydırma durdurulamaz; sahneye taşarsa tamamla() bitirir.
    if (!e.cancelable) return;
    if (oynuyor) {
      e.preventDefault();
      yut = true;
      if (sustu && s !== yon) oynat(s > 0);
      return;
    }
    // Sahneyi oynatan hareketin sönen kuyruğu sayfayı kaydırmaz.
    if (yut) { e.preventDefault(); return }
    if (sahnede(s)) {
      e.preventDefault();
      yut = true;
      oynat(s > 0);
      return;
    }
    // Aşağıdan yukarı gelirken önce sahnenin sonunda durulur.
    const dy = e.deltaY * (e.deltaMode === 1 ? 40 : e.deltaMode === 2 ? innerHeight : 1);
    if (s < 0 && scrollY > yol && scrollY + dy < yol) {
      e.preventDefault();
      yut = true;
      scrollTo({ top: yol, behavior: 'smooth' });
    }
  }, { passive: false });

  window.addEventListener('keydown', e => {
    if (!canli || e.defaultPrevented || e.altKey || e.ctrlKey || e.metaKey) return;
    const bosluk = e.key === ' ';
    if ((e.target as Element).closest('input,textarea,select,[contenteditable]')) return;
    if (bosluk && (e.target as Element).closest('a,button,summary')) return;
    if (e.key === 'Home' || e.key === 'End') { durdur(); return }
    if (e.shiftKey && !bosluk) return;
    const s = e.key === 'ArrowDown' || e.key === 'PageDown' || (bosluk && !e.shiftKey) ? 1
      : e.key === 'ArrowUp' || e.key === 'PageUp' || bosluk ? -1 : 0;
    if (!s || !(oynuyor || sahnede(s))) return;
    e.preventDefault();
    if (!e.repeat && !(oynuyor && s === yon)) oynat(s > 0);
  });

  // Dokunmatikte sahne parmağı izlemez: küçük bir kaydırma sahneyi oynatır.
  let parmak: number | null = null;
  window.addEventListener('touchstart', e => { parmak = canli && e.touches.length === 1 ? e.touches[0].clientY : null }, { passive: true });
  window.addEventListener('touchmove', e => {
    if (parmak === null || e.touches.length > 1) return;
    const fark = parmak - e.touches[0].clientY;
    if (!oynuyor && !sahnede(Math.sign(fark))) return;
    if (e.cancelable) e.preventDefault();
    if (Math.abs(fark) < 14) return;
    const s = Math.sign(fark);
    if (!(oynuyor && s === yon)) oynat(s > 0);
  }, { passive: false });

  // Kaydırma çubuğu ortada bırakılırsa sahne gidilen yöne tamamlanır.
  let dinlen = 0, onceki = scrollY, gidis = 1;
  function tamamla() {
    clearTimeout(dinlen);
    if (scrollY !== onceki) gidis = Math.sign(scrollY - onceki);
    onceki = scrollY;
    if (!canli || oynuyor || scrollY <= 0 || scrollY >= yol - 1) return;
    dinlen = window.setTimeout(() => {
      if (!oynuyor && scrollY > 0 && scrollY < yol - 1) oynat(gidis > 0 || scrollY > yol * .92);
    }, 160);
  }
  document.addEventListener('click', e => { if ((e.target as Element).closest('a[href*="#"]')) durdur() });

  // --- Kod duvarı ve akan şerit (audrqq.com ile aynı) ---
  let en = 0, boy = 0, kare = 0, bekle = 0, son = 0, dokunus = 0, aci = 0;
  let hedef: { x: number; y: number } | null = null;
  let duvar: ReturnType<typeof hazirla>;
  let duvarAcik = true;
  let ix = NaN, iy = NaN;
  const turX = () => en * (.5 + (en < 900 ? .3 : .36) * Math.cos(aci));
  const turY = () => boy * (en < 900 ? .76 + .05 * Math.sin(2 * aci) : .48 + .33 * Math.sin(aci));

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
    if (canli) yerlestir(sinirla(scrollY / yol));
    const kay = canli ? 0 : scrollY;
    const acik = canli ? u < .12 : scrollY < boy;
    if (!hedef) aci = (aci + dt / TUR * 2 * Math.PI) % (2 * Math.PI);
    const a = hedef ? hedef.x : turX();
    const b = hedef ? hedef.y + kay : turY();
    const k = hedef || Number.isNaN(ix) ? 1 : 1 - Math.exp(-dt / TAU_DONUS);
    ix = k === 1 ? a : ix + (a - ix) * k;
    iy = k === 1 ? b : iy + (b - iy) * k;
    if (acik !== duvarAcik) {
      duvarAcik = acik;
      alan.classList.toggle('durgun', !acik);
      if (!acik) duvar.sondur();
    }
    const sonra = acik && !azalt.matches ? duvar.ciz(ix, iy, !!hedef, zaman) : Infinity;
    if (sonra === 0) iste();
    else if (sonra < Infinity) bekle = window.setTimeout(iste, sonra);
    else son = 0;
  }

  function kur() {
    const yeni = uygun.matches;
    const sondaydi = canli === true && scrollY >= yol - 2;
    const fazla = scrollY - yol;
    if (canli !== yeni) durdur();
    canli = yeni;
    kok.classList.toggle('canli', canli);
    for (const el of parcalar) for (const ad of ['transform', 'opacity', 'visibility']) el.style.removeProperty(ad);
    giris.style.visibility = '';
    u = -1;
    en = alan.clientWidth;
    boy = alan.clientHeight;
    akis.style.setProperty('--sure', `${akis.scrollWidth / 6 / SERIT_HIZI}s`);
    yol = Math.max(1, sahne.offsetHeight - innerHeight);
    mesafe = serit.offsetTop - menu.offsetHeight;
    if (canli) {
      // Pencere boyutlanınca okunan yer kaymasın.
      if (sondaydi) scrollTo({ top: yol + Math.max(0, fazla), behavior: 'instant' });
      yerlestir(sinirla(scrollY / yol));
    }
    duvarAcik = true;
    alan.classList.remove('durgun');
    duvar = hazirla(en, boy);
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
  window.addEventListener('pointerdown', e => { if (e.pointerType === 'touch') takip(e) });
  kok.addEventListener('pointerleave', e => { if (e.pointerType !== 'touch') birak() });
  window.addEventListener('pointerup', e => {
    if (e.pointerType !== 'touch') return;
    clearTimeout(dokunus);
    dokunus = window.setTimeout(birak, 1400);
  });
  window.addEventListener('pointercancel', birak);
  window.addEventListener('blur', birak);
  window.addEventListener('scroll', () => { iste(); tamamla() }, { passive: true });
  document.addEventListener('visibilitychange', () => {
    kok.classList.toggle('duraklat', document.hidden);
    if (document.hidden) {
      cancelAnimationFrame(kare);
      clearTimeout(bekle);
      kare = son = 0;
    } else iste();
  });
  azalt.addEventListener('change', birak);
  uygun.addEventListener('change', kur);
  new ResizeObserver(kur).observe(alan);
  document.fonts.ready.then(kur);
  kur();
}
