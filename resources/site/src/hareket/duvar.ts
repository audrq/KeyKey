import type { Dil } from '../icerik/site';

const KELIMELER: Record<Dil, string[]> = {
  tr: [
    'parola', 'kart', 'not', '2FA', 'passkey', 'kasa', 'anahtar', 'TOTP',
    'yedek', 'kilit', 'kod', 'kasa.ac()', 'Argon2id', 'XChaCha20',
  ],
  en: [
    'password', 'card', 'note', '2FA', 'passkey', 'vault', 'key', 'TOTP',
    'backup', 'lock', 'code', 'vault.open()', 'Argon2id', 'XChaCha20',
  ],
};

const SIFRE_ALFABE = '0123456789abcdef·#*$%!=+~^';

// Duvar ölçüleri (px). PAY_* site.css'teki .duvar payıyla aynı olmalı.
const PAY_X = 80;
const PAY_Y = 48;
const SATIR = 22;
const ARA = 18;
const KOVA = 32;
// İz: etki yarıçapı (px), ömür (ms), noktalar arası (px), en çok nokta.
const YARICAP = 96;
const OMUR = 800;
const NOKTA_ARASI = 12;
const NOKTA = 60;
const TAU_YANMA = 70; // ms
const EN_PARLAK = 1;
const DURGUN_KARE = 50; // ms

// site.css'teki "suz" canlandırmasıyla aynı yol.
const SUZ_SURESI = 48000;
const YOL = [
  [-66, 0],
  [0, -40],
  [66, 0],
  [0, 40],
  [-66, 0],
];

// CSS ease-in-out, yani cubic-bezier(.42, 0, .58, 1).
function yumusat(t: number) {
  let s = t;
  for (let i = 0; i < 5; i++) {
    const u = 1 - s;
    s -=
      (1.26 * u * u * s + 1.74 * u * s * s + s * s * s - t) /
      (1.26 * u * u + 0.96 * u * s + 1.26 * s * s);
  }
  return s * s * (3 - 2 * s);
}

function sifreliUret(uzunluk: number, tohum: number): { metin: string; tohum: number } {
  let t = tohum;
  let s = '';
  for (let i = 0; i < uzunluk; i++) {
    t = (t * 1103515245 + 12345) & 0x7fffffff;
    s += SIFRE_ALFABE[(t >> 10) % SIFRE_ALFABE.length];
  }
  return { metin: s, tohum: t };
}

export function hazirla(duvar: HTMLElement, w: number, h: number, dil: Dil) {
  const ust = duvar.querySelector('canvas')!;
  const sifreliTuval = document.createElement('canvas');
  const acikTuval = document.createElement('canvas');
  const kelimeler = KELIMELER[dil];

  const d = Math.min(devicePixelRatio || 1, 2);
  const en = w + 2 * PAY_X;
  const boy = h + 2 * PAY_Y;

  function katman(el: HTMLCanvasElement) {
    el.width = Math.round(en * d);
    el.height = Math.round(boy * d);
    el.style.width = `${el.width / d}px`;
    el.style.height = `${el.height / d}px`;
    return el.getContext('2d')!;
  }

  const temel = katman(sifreliTuval);
  const turuncu = katman(acikTuval);
  const gorunen = katman(ust);

  const font = `500 ${w < 680 ? 11 : 12}px "JetBrains Mono Variable", monospace`;
  for (const ctx of [temel, turuncu]) {
    ctx.scale(d, d);
    ctx.font = font;
    ctx.textBaseline = 'middle';
  }
  temel.fillStyle = '#332f2c';
  turuncu.fillStyle = '#ff7a3a';

  const harf = temel.measureText('0').width || 7.2;
  const satirSayisi = Math.ceil(boy / SATIR);
  const kovaSayisi = Math.ceil(en / KOVA) + 1;
  const satirBasi = new Int32Array(satirSayisi + 1);
  const kova = new Int32Array(satirSayisi * kovaSayisi);

  const ortalar: number[] = [];
  const sollar: number[] = [];
  const enler: number[] = [];
  const satirlar: number[] = [];

  for (let s = 0, tohum = 13, yer = 0; s < satirSayisi; s++) {
    for (let x = -((s * 119) % 50); x < en; ) {
      tohum = (tohum * 1103515245 + 12345) & 0x7fffffff;
      yer = (yer + 1 + ((tohum >> 8) % (kelimeler.length - 1))) % kelimeler.length;
      const kelime = kelimeler[yer];
      const uretilen = sifreliUret(kelime.length, tohum);
      tohum = uretilen.tohum;

      const y = (s + 0.5) * SATIR;
      temel.fillText(uretilen.metin, x, y);
      turuncu.fillText(kelime, x, y);

      for (let j = 0; j < kelime.length; j++) {
        const a = Math.round((x + j * harf - (j ? 0 : 1)) * d);
        const b = Math.round((x + (j + 1) * harf + (j === kelime.length - 1 ? 1 : 0)) * d);
        ortalar.push(x + (j + 0.5) * harf);
        sollar.push(a);
        enler.push(b - a);
        satirlar.push(s);
      }
      x += kelime.length * harf + ARA;
    }
    satirBasi[s + 1] = ortalar.length;
    for (let k = 0, i = satirBasi[s]; k < kovaSayisi; k++) {
      while (k && i < ortalar.length && ortalar[i] < k * KOVA) i++;
      kova[s * kovaSayisi + k] = i;
    }
  }

  // Başlangıçta soluk şifreli duvarı çiz.
  gorunen.clearRect(0, 0, ust.width, ust.height);
  gorunen.globalAlpha = 0.72;
  gorunen.drawImage(sifreliTuval, 0, 0);
  gorunen.globalAlpha = 1;

  const sayi = ortalar.length;
  const orta = Float32Array.from(ortalar);
  const sol = Int32Array.from(sollar);
  const genis = Int32Array.from(enler);
  const satir = Int16Array.from(satirlar);
  const istenen = new Float32Array(sayi);
  const seviye = new Float32Array(sayi);
  const cizili = new Uint8Array(sayi);
  const yanik = new Uint8Array(sayi);
  const yananlar = new Int32Array(sayi);
  let yanan = 0;

  const izX = new Float32Array(NOKTA);
  const izY = new Float32Array(NOKTA);
  const izT = new Float64Array(NOKTA).fill(-Infinity);
  let sira = 0;
  let bagli = false;
  let kaynak = false;
  let onceki = 0;
  let sonX = NaN;
  let sonY = NaN;
  let kimildadi = 0;

  function ekle(x: number, y: number, t: number) {
    izX[sira] = x;
    izY[sira] = y;
    izT[sira] = t;
    sira = (sira + 1) % NOKTA;
  }

  function yak(x: number, y: number, guc: number) {
    const r2 = YARICAP * YARICAP;
    const son = Math.min(satirSayisi - 1, Math.floor((y + YARICAP) / SATIR - 0.5));
    for (let s = Math.max(0, Math.ceil((y - YARICAP) / SATIR - 0.5)); s <= son; s++) {
      const dy = (s + 0.5) * SATIR - y;
      const yari = Math.sqrt(r2 - dy * dy);
      const k = Math.max(0, Math.min(kovaSayisi - 1, Math.floor((x - yari) / KOVA)));
      for (let i = kova[s * kovaSayisi + k]; i < satirBasi[s + 1]; i++) {
        const dx = orta[i] - x;
        if (dx > yari) break;
        const q = 1 - (dx * dx + dy * dy) / r2;
        const v = q * guc;
        if (q <= 0 || v < 0.01 || v <= istenen[i]) continue;
        istenen[i] = v;
        if (!yanik[i]) {
          yanik[i] = 1;
          yananlar[yanan++] = i;
        }
      }
    }
  }

  const suzulme = duvar.getAnimations()[0];

  return {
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

      const an = ((Number(suzulme?.currentTime ?? 0) % SUZ_SURESI) / SUZ_SURESI) * 4;
      const parca = Math.min(3, Math.floor(an));
      const f = suzulme ? yumusat(an - parca) : 0;
      const [ax, ay] = YOL[parca];
      const [bx, by] = YOL[parca + 1];
      const X = x + PAY_X - (suzulme ? ax + (bx - ax) * f : 0);
      const Y = y + PAY_Y - (suzulme ? ay + (by - ay) * f : 0);

      const son = (sira + NOKTA - 1) % NOKTA;
      if (!bagli) ekle(X, Y, simdi);
      else {
        const x0 = izX[son];
        const y0 = izY[son];
        const t0 = izT[son];
        const yol = Math.hypot(X - x0, Y - y0);
        if (yol < NOKTA_ARASI) izT[son] = simdi;
        else {
          const adet = Math.floor(yol / NOKTA_ARASI);
          for (let i = Math.max(1, adet - NOKTA + 1); i <= adet; i++) {
            const o = (i * NOKTA_ARASI) / yol;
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
      let kalan = 0;
      let degisiyor = false;

      for (let j = 0; j < yanan; j++) {
        const i = yananlar[j];
        const hedef = istenen[i];
        let s = seviye[i] + (hedef - seviye[i]) * k;
        if (!hedef && s < 0.01) s = 0;
        seviye[i] = s;
        if (Math.abs(hedef - s) > 0.03) degisiyor = true;

        const alfa = Math.round(s * EN_PARLAK * 100);
        if (alfa !== cizili[i]) {
          cizili[i] = alfa;
          const a = sol[i];
          const gen = genis[i];
          const b = Math.round(satir[i] * SATIR * d);
          const yuk = Math.round((satir[i] + 1) * SATIR * d) - b;
          gorunen.clearRect(a, b, gen, yuk);
          // Işık güçlendikçe şifreli karakter solar, çözülen kelime turuncu yanar.
          const sifreliAlfa = Math.max(0, 0.72 * (1 - (alfa / 100) * 1.15));
          if (sifreliAlfa > 0.02) {
            gorunen.globalAlpha = sifreliAlfa;
            gorunen.drawImage(sifreliTuval, a, b, gen, yuk, a, b, gen, yuk);
          }
          if (alfa > 0) {
            gorunen.globalAlpha = alfa / 100;
            gorunen.drawImage(acikTuval, a, b, gen, yuk, a, b, gen, yuk);
          }
          gorunen.globalAlpha = 1;
        }
        if (s || hedef) yananlar[kalan++] = i;
        else yanik[i] = 0;
      }
      yanan = kalan;
      if (!fare) return 0;
      return degisiyor || simdi - kimildadi < OMUR ? 0 : DURGUN_KARE;
    },

    sondur() {
      gorunen.clearRect(0, 0, ust.width, ust.height);
      gorunen.globalAlpha = 0.72;
      gorunen.drawImage(sifreliTuval, 0, 0);
      gorunen.globalAlpha = 1;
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
