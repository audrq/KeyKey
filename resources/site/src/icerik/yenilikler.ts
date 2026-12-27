import type { Dil } from './site';

export interface SurumNotu {
  surum: string;
  ozet: Record<Dil, string>;
  yeni?: Record<Dil, string[]>;
  degisen?: Record<Dil, string[]>;
  guvenlik?: Record<Dil, string[]>;
  duzeltilen?: Record<Dil, string[]>;
}

// Kaynak: resources/CHANGELOG.md. Yayımlanan sürümden yeni kayıtlar sayfada gösterilmez.
export const yenilikler: SurumNotu[] = [
  {
    surum: '1.26.1',
    ozet: {
      tr: 'Yeni web adresi (audrqq.com/keykey), siteden Windows güncellemeleri, Mozilla eklenti mağazası ve beyaz pencere düzeltmesi.',
      en: 'New website (audrqq.com/keykey), Windows updates from the site, Mozilla Add-ons listing and blank-window recovery.',
    },
    degisen: {
      tr: [
        'Ayarlar → Hakkında’dan artık KeyKey’in sitesine (audrqq.com/keykey) gidebilirsin; Sorun bildir sitenin iletişim bölümünü açar (Android ve Windows).',
        'Kurucuyla yüklenen Windows KeyKey yeni sürümleri artık kendi sitesinden denetler ve indirir; Yenilikler sürüm notlarını arayüz dilinde açar. Mağaza sürümünü Microsoft Store güncellemeye devam eder.',
        'Zen ve Firefox eklentisi Mozilla eklenti mağazasında KeyKey simgesiyle görünüyor ve Ayarlar → Otomatik doldurma → Tarayıcı eklentisi’nden tek tıkla ekleniyor (Windows).',
        '1.26.0’da onay bekleyen eklenti düzeltmeleri geldi: öneriler ilk tıklamada açılıyor, siteler öneri listesini tıklayacağın yere kaydıramıyor ve kaydetme önerileri birbirine karışmıyor.',
      ],
      en: [
        'Settings → About now links to KeyKey’s website (audrqq.com/keykey), and Report an issue opens its contact section (Android and Windows).',
        'On Windows, KeyKey installed with the installer now checks for and downloads updates from its own website, and What’s new opens release notes in your interface language. The Microsoft Store version keeps updating through the Store.',
        'The Zen and Firefox extension is listed on Mozilla Add-ons with the KeyKey icon and can be added straight from Settings → Autofill → Browser extension (Windows).',
        'Extension fixes awaiting review in 1.26.0 are now live: suggestions open on the first click, pages cannot shift the dropdown under your pointer, and save prompts no longer mix up.',
      ],
    },
    duzeltilen: {
      tr: [
        'Windows’ta ekran kartı sürücüsü sıfırlanıp pencere yaklaşık 10 saniye beyaz kalırsa KeyKey kendini yeniden başlatır; kasan kilitli açılır, formda kaydetmediğin değişiklikler kaybolur.',
      ],
      en: [
        'On Windows, if a graphics driver reset leaves the window blank for about 10 seconds, KeyKey restarts itself with the vault locked; unsaved form changes are lost.',
      ],
    },
  },
  {
    surum: '1.26.0',
    ozet: {
      tr: 'Android’de Google Play genel yayını, eklenti ve eşitleme iyileştirmeleri.',
      en: 'Public Google Play release on Android, plus extension, sync and reliability fixes.',
    },
    yeni: {
      tr: [
        'KeyKey Android’de kapalı testten çıktı ve Google Play’de herkese açık.',
      ],
      en: [
        'KeyKey left closed testing and is now publicly available on Google Play.',
      ],
    },
    degisen: {
      tr: [
        'Zen ve Firefox tarayıcı eklentisi güncellemelerini Mozilla eklenti mağazasından alacak şekilde hazırlandı (Windows).',
        'Eklenti izin açıklamaları ve gizlilik bildirimi şifre kaydetme önerilerini ve sorulmayacak siteler listesini açıkça anlatacak biçimde güncellendi.',
      ],
      en: [
        'Prepared the Zen and Firefox browser extension to deliver updates through Mozilla Add-ons (Windows).',
        'Clarified browser extension permissions and updated the privacy policy for save prompts and ignored sites.',
      ],
    },
    guvenlik: {
      tr: [
        'Tarayıcıdaki kaydetme şeridinde bekleyen şifre süresi dolunca bellekten kendiliğinden siliniyor (Windows).',
        'Web sayfaları öneri listesini tıklamak üzere olduğun yerin altına kaydıramıyor; Google Drive girişi dışarıdan yarıda kesilemiyor.',
      ],
      en: [
        'Pending passwords from the browser save bar are automatically cleared from memory when they expire (Windows).',
        'Web pages cannot reposition the suggestion list under your click, and Google Drive sign-in cannot be intercepted mid-flow.',
      ],
    },
    duzeltilen: {
      tr: [
        'Yedekte tek bir bozuk kayıt olsa bile kalan kayıtların tamamı geri yükleniyor; yazılamayan otomatik yedek sonraki işlemde yeniden deneniyor.',
        'Büyük kasalar yavaş bağlantılarda da takılmadan eşitleniyor; yavaş yedek klasörü Windows arayüzünü dondurmuyor.',
        'Bitwarden’dan çok satırlı alanlar ve onay kutuları korunuyor; Android’de boşta kalan doldurma önerileri ve yinelenen kayıtlar giderildi.',
        'Windows’ta beyaz/donuk pencere, bildirim alanında geç kilitlenme ve çift Windows Hello istemi düzeltildi.',
      ],
      en: [
        'A single unreadable record no longer blocks restoring the rest of a backup, and failed automatic backups retry on the next change.',
        'Large vaults sync cleanly over slower connections, and slow backup folders no longer freeze the Windows interface.',
        'Preserves multiline fields and checkboxes from Bitwarden imports; fixed empty autofill prompts and duplicate saves on Android.',
        'Fixed blank or frozen startup windows, delayed tray auto-lock and duplicate Windows Hello prompts on Windows.',
      ],
    },
  },
  {
    surum: '1.25.2',
    ozet: {
      tr: 'Çok kayıtlı kasalarda akıcı performans ve senkron güvenliği.',
      en: 'Smooth performance for large vaults and stricter sync handling.',
    },
    degisen: {
      tr: [
        'Büyük kasalarda açılış, kaydırma, arama, parola raporu ve doldurma listeleri beklemeden çalışır; şifre çözme ve yedekleme arka planda yapılır.',
      ],
      en: [
        'Opening, scrolling, searching, password reports and autofill pickers stay responsive on large vaults, with decryption and backups running off the UI thread.',
      ],
    },
    guvenlik: {
      tr: [
        'Senkron sunucudan sıkıştırılmış yanıt istemiyor ve boyut sınırını açma işleminden önce uyguluyor.',
      ],
      en: [
        'Sync no longer requests compressed responses and enforces size limits before reading payload data.',
      ],
    },
    duzeltilen: {
      tr: [
        'Android’de doldurma ve passkey pencereleri hata durumunda boş kalıp takılmak yerine kendiliğinden kapanır.',
        'İçe aktarma sırasında 2FA ekleme/düzenleme çakışması ve Bitwarden önizlemesindeki eksik alan bildirimi düzeltildi.',
      ],
      en: [
        'Autofill and passkey sheets on Android close cleanly instead of hanging empty on errors.',
        'Fixed deadlocks when editing 2FA entries during import, and improved Bitwarden import previews for skipped fields.',
      ],
    },
  },
  {
    surum: '1.25.1',
    ozet: {
      tr: 'Android ödeme formlarında kart doldurma ve koyu klavye simgesi düzeltmeleri.',
      en: 'Android payment form card autofill and dark keyboard icon fixes.',
    },
    duzeltilen: {
      tr: [
        'Adsız ödeme formlarında CVV kutusu artık parola sanılmıyor; yanlış yere yazmadan kart numarası ve isim tek seferde doldurulabiliyor.',
        'Elle "Otomatik doldur" menüsü kutunun yanında açılıyor; KeyKey klavye simgesi koyu temalı klavyelerde de görünür kalıyor.',
      ],
      en: [
        'Hidden CVV fields in unlabeled payment forms are no longer treated as passwords, and unlabeled card forms fill accurately.',
        'Manual "Autofill" menus now anchor next to the field, and the KeyKey keyboard icon remains visible on dark keyboards.',
      ],
    },
  },
  {
    surum: '1.25.0',
    ozet: {
      tr: 'Windows tarayıcı eklentisi Zen’in yanında Firefox’ta da çalışıyor.',
      en: 'The Windows browser extension now works in Firefox alongside Zen.',
    },
    yeni: {
      tr: [
        'Tarayıcı eklentisi artık Firefox’ta da çalışıyor: giriş kutularında öneri listesi, tek tıkla doldurma, kilitliyken öneriler, Ctrl+Shift+L ve yeni şifre kaydetme şeridi.',
      ],
      en: [
        'The browser extension now supports Firefox in addition to Zen: inline suggestions, one-click fill, locked-vault suggestions, Ctrl+Shift+L and the save-password bar.',
      ],
    },
    duzeltilen: {
      tr: [
        'Zen ve Firefox aynı anda açıkken Ctrl+Shift+L yalnızca öndeki tarayıcıdaki giriş kutusuna bakar.',
      ],
      en: [
        'When both Zen and Firefox are open, Ctrl+Shift+L targets only the active browser window.',
      ],
    },
  },
];

function surumKarsilastir(a: string, b: string): number {
  const pa = a.split('.').map((n) => Number.parseInt(n, 10) || 0);
  const pb = b.split('.').map((n) => Number.parseInt(n, 10) || 0);
  const boy = Math.max(pa.length, pb.length);
  for (let i = 0; i < boy; i++) {
    const fark = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (fark !== 0) return fark;
  }
  return 0;
}

export function yayinlananYenilikler(yayinSurumu: string): SurumNotu[] {
  return yenilikler.filter((not) => surumKarsilastir(not.surum, yayinSurumu) <= 0);
}

export function guncelSurumNotu(yayinSurumu: string): SurumNotu | undefined {
  return (
    yenilikler.find((not) => not.surum === yayinSurumu) ??
    yayinlananYenilikler(yayinSurumu)[0]
  );
}

export function kisaMaddeler(not: SurumNotu | undefined, dil: Dil, adet = 3): string[] {
  if (!not) return [];
  return [
    ...(not.yeni?.[dil] ?? []),
    ...(not.degisen?.[dil] ?? []),
    ...(not.guvenlik?.[dil] ?? []),
    ...(not.duzeltilen?.[dil] ?? []),
  ].slice(0, adet);
}

export function tarihBicimle(iso: string, dil: Dil): string {
  const eslesme = /^(\d{4})-(\d{2})-(\d{2})$/.exec(iso);
  if (!eslesme) return iso;
  const tarih = new Date(
    Date.UTC(Number(eslesme[1]), Number(eslesme[2]) - 1, Number(eslesme[3])),
  );
  return new Intl.DateTimeFormat(dil === 'tr' ? 'tr-TR' : 'en-US', {
    day: 'numeric',
    month: 'long',
    year: 'numeric',
    timeZone: 'UTC',
  }).format(tarih);
}
