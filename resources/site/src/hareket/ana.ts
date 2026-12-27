import { sahneKur } from './sahne';

const SIFRE_KAR = '0123456789abcdef·#*$%!';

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

// 3. Ekran görüntüleri görünürken bir parmak öteden yerine oturur
function gorselleriOturt() {
  if (azalt.matches) return;
  const gozlem = new IntersectionObserver((kayitlar) => {
    for (const { target, isIntersecting } of kayitlar) {
      if (!isIntersecting) continue;
      target.classList.remove('bekliyor');
      gozlem.unobserve(target);
    }
  }, { rootMargin: '0px 0px -22% 0px' });
  for (const el of document.querySelectorAll('.kasa-telefon, .cihaz-gorsel')) {
    // Sayfa ortasında açılınca görünen ya da geçilmiş görsel kıpırdamaz.
    if (el.getBoundingClientRect().top < innerHeight) continue;
    el.classList.add('oturur', 'bekliyor');
    gozlem.observe(el);
  }
}

cihazaGoreIndir();
gorselleriOturt();
kasaKur();
sahneKur();
