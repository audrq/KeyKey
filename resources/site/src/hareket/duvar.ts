// audrqq.com'daki kod duvarının aynısı; yalnız sözcükler KeyKey'in.
const kelimeler = (document.documentElement.lang === 'en'
  ? 'password vault.open() totp() passkey lock key card note backup 2FA Argon2id XChaCha20 sync vault.lock() WebDAV'
  : 'parola kasa.ac() totp() passkey kilit anahtar kart not yedek 2FA Argon2id XChaCha20 senkron kasa.kilitle() WebDAV'
).split(' ');

// Duvar ölçüleri (px). PAY_* site.css'teki .duvar payıyla aynı olmalı.
const PAY_X = 80, PAY_Y = 48;
const SATIR = 22, ARA = 16, KOVA = 32;
// İz: etki yarıçapı (px), ömür (ms), noktalar arası (px), en çok nokta.
const YARICAP = 60, OMUR = 700, NOKTA_ARASI = 12, NOKTA = 60;
const TAU_YANMA = 70; // ms
const EN_PARLAK = 1;
const DURGUN_KARE = 50; // ms, fare dururken kare aralığı

// site.css'teki "suz" canlandırmasıyla aynı yol.
const SUZ_SURESI = 48000;
const YOL = [[-66, 0], [0, -40], [66, 0], [0, 40], [-66, 0]];

// CSS ease-in-out, yani cubic-bezier(.42, 0, .58, 1).
function yumusat(t: number) {
  let s = t;
  for (let i = 0; i < 5; i++) {
    const u = 1 - s;
    s -= (1.26 * u * u * s + 1.74 * u * s * s + s * s * s - t) / (1.26 * u * u + .96 * u * s + 1.26 * s * s);
  }
  return s * s * (3 - 2 * s);
}

const duvar = document.querySelector<HTMLElement>('.duvar')!;
const ust = duvar.querySelector('canvas')!;
const boyali = document.createElement('canvas');

export function hazirla(w: number, h: number) {
  const d = Math.min(devicePixelRatio, 2);
  const en = w + 2 * PAY_X, boy = h + 2 * PAY_Y;
  function katman(el: HTMLCanvasElement) {
    el.width = Math.round(en * d);
    el.height = Math.round(boy * d);
    el.style.width = `${el.width / d}px`;
    el.style.height = `${el.height / d}px`;
    return el.getContext('2d')!;
  }
  const turuncu = katman(boyali), isik = katman(ust);
  turuncu.scale(d, d);
  turuncu.font = `600 ${w < 680 ? 11 : 12}px monospace`;
  turuncu.textBaseline = 'middle';
  turuncu.fillStyle = '#ff7433';

  // Turuncu duvar ekran dışında bir kez çizilir; her harfin hücresi kaydedilir.
  const harf = turuncu.measureText('0').width;
  const satirSayisi = Math.ceil(boy / SATIR), kovaSayisi = Math.ceil(en / KOVA) + 1;
  const satirBasi = new Int32Array(satirSayisi + 1);
  const kova = new Int32Array(satirSayisi * kovaSayisi);
  const ortalar: number[] = [], sollar: number[] = [], enler: number[] = [], satirlar: number[] = [];
  for (let s = 0, tohum = 7, yer = 0; s < satirSayisi; s++) {
    for (let x = -(s * 119 % 50); x < en;) {
      // Karışık ama her açılışta aynı sıra; yan yana aynı kelime gelmez.
      tohum = (tohum * 1103515245 + 12345) & 0x7fffffff;
      yer = (yer + 1 + (tohum >> 8) % (kelimeler.length - 1)) % kelimeler.length;
      const kelime = kelimeler[yer];
      const y = (s + .5) * SATIR;
      turuncu.fillText(kelime, x, y);
      for (let j = 0; j < kelime.length; j++) {
        // Kelime uçlarında taşan piksel de hücreye girsin.
        const a = Math.round((x + j * harf - (j ? 0 : 1)) * d);
        const b = Math.round((x + (j + 1) * harf + (j === kelime.length - 1 ? 1 : 0)) * d);
        ortalar.push(x + (j + .5) * harf);
        sollar.push(a);
        enler.push(b - a);
        satirlar.push(s);
      }
      x += kelime.length * harf + ARA;
    }
    satirBasi[s + 1] = ortalar.length;
    // Satırdaki her kova, içine düşen ilk harfi gösterir.
    for (let k = 0, i = satirBasi[s]; k < kovaSayisi; k++) {
      while (k && i < ortalar.length && ortalar[i] < k * KOVA) i++;
      kova[s * kovaSayisi + k] = i;
    }
  }

  const sayi = ortalar.length;
  const orta = Float32Array.from(ortalar), sol = Int32Array.from(sollar), genis = Int32Array.from(enler);
  const satir = Int16Array.from(satirlar);
  const istenen = new Float32Array(sayi), seviye = new Float32Array(sayi);
  const cizili = new Uint8Array(sayi), yanik = new Uint8Array(sayi);
  const yananlar = new Int32Array(sayi);
  let yanan = 0;

  const izX = new Float32Array(NOKTA), izY = new Float32Array(NOKTA);
  const izT = new Float64Array(NOKTA).fill(-Infinity);
  let sira = 0, bagli = false, kaynak = false;
  let onceki = 0, sonX = NaN, sonY = NaN, kimildadi = 0;

  function ekle(x: number, y: number, t: number) {
    izX[sira] = x;
    izY[sira] = y;
    izT[sira] = t;
    sira = (sira + 1) % NOKTA;
  }

  // Noktanın çevresindeki harflere istenen seviyeyi yazar.
  function yak(x: number, y: number, guc: number) {
    const r2 = YARICAP * YARICAP;
    const son = Math.min(satirSayisi - 1, Math.floor((y + YARICAP) / SATIR - .5));
    for (let s = Math.max(0, Math.ceil((y - YARICAP) / SATIR - .5)); s <= son; s++) {
      const dy = (s + .5) * SATIR - y;
      const yari = Math.sqrt(r2 - dy * dy);
      const k = Math.max(0, Math.min(kovaSayisi - 1, Math.floor((x - yari) / KOVA)));
      for (let i = kova[s * kovaSayisi + k]; i < satirBasi[s + 1]; i++) {
        const dx = orta[i] - x;
        if (dx > yari) break;
        const q = 1 - (dx * dx + dy * dy) / r2;
        const v = q * guc;
        if (q <= 0 || v < .01 || v <= istenen[i]) continue;
        istenen[i] = v;
        if (!yanik[i]) {
          yanik[i] = 1;
          yananlar[yanan++] = i;
        }
      }
    }
  }

  // Süzülmenin o anki kayması canlandırmanın saatinden hesaplanır; yerleşim okunmaz.
  const suzulme = duvar.getAnimations()[0];

  return {
    // x, y: ışığın ekran (+ kaydırma) konumu; fare: gerçek imleç mi.
    // Sonraki çizime kaç ms kaldığını döndürür; 0 bir sonraki kare demek.
    ciz(x: number, y: number, fare: boolean, simdi: number) {
      const ara = simdi - onceki;
      onceki = simdi;
      if (ara > 200 || (fare && !kaynak)) bagli = false;
      kaynak = fare;
      if (x !== sonX || y !== sonY) {
        sonX = x;
        sonY = y;
        kimildadi = simdi;
      }

      const an = Number(suzulme?.currentTime ?? 0) % SUZ_SURESI / SUZ_SURESI * 4;
      const parca = Math.min(3, Math.floor(an));
      const f = suzulme ? yumusat(an - parca) : 0;
      const [ax, ay] = YOL[parca], [bx, by] = YOL[parca + 1];
      const X = x + PAY_X - (suzulme ? ax + (bx - ax) * f : 0);
      const Y = y + PAY_Y - (suzulme ? ay + (by - ay) * f : 0);

      // Son nokta imleç uzaklaşana dek taze kalır; hızlı harekette araya nokta girer.
      const son = (sira + NOKTA - 1) % NOKTA;
      if (!bagli) ekle(X, Y, simdi);
      else {
        const x0 = izX[son], y0 = izY[son], t0 = izT[son];
        const yol = Math.hypot(X - x0, Y - y0);
        if (yol < NOKTA_ARASI) izT[son] = simdi;
        else {
          const adet = Math.floor(yol / NOKTA_ARASI);
          for (let i = Math.max(1, adet - NOKTA + 1); i <= adet; i++) {
            const o = i * NOKTA_ARASI / yol;
            ekle(x0 + (X - x0) * o, y0 + (Y - y0) * o, t0 + (simdi - t0) * o);
          }
        }
      }
      bagli = true;

      for (let i = 0; i < yanan; i++) istenen[yananlar[i]] = 0;
      yak(X, Y, 1);
      for (let i = 0; i < NOKTA; i++) {
        const yas = (simdi - izT[i]) / OMUR;
        if (yas < 1) yak(izX[i], izY[i], 1 - yas * yas);
      }

      const k = 1 - Math.exp(-Math.min(50, Math.max(0, ara)) / TAU_YANMA);
      let kalan = 0, degisiyor = false;
      for (let j = 0; j < yanan; j++) {
        const i = yananlar[j];
        const hedef = istenen[i];
        let s = seviye[i] + (hedef - seviye[i]) * k;
        if (!hedef && s < .01) s = 0;
        seviye[i] = s;
        if (Math.abs(hedef - s) > .03) degisiyor = true;
        const alfa = Math.round(s * EN_PARLAK * 100);
        if (alfa !== cizili[i]) {
          cizili[i] = alfa;
          const a = sol[i], gen = genis[i];
          const b = Math.round(satir[i] * SATIR * d), yuk = Math.round((satir[i] + 1) * SATIR * d) - b;
          isik.clearRect(a, b, gen, yuk);
          if (alfa) {
            isik.globalAlpha = alfa / 100;
            isik.drawImage(boyali, a, b, gen, yuk, a, b, gen, yuk);
          }
        }
        if (s || hedef) yananlar[kalan++] = i;
        else yanik[i] = 0;
      }
      yanan = kalan;
      if (!fare) return 0;
      return degisiyor || simdi - kimildadi < OMUR ? 0 : DURGUN_KARE;
    },
    sondur() {
      isik.clearRect(0, 0, ust.width, ust.height);
      istenen.fill(0);
      seviye.fill(0);
      cizili.fill(0);
      yanik.fill(0);
      yanan = 0;
      izT.fill(-Infinity);
      bagli = false;
    },
  };
}
