export type Dil = 'tr' | 'en';

export const SITE_BASE = '/keykey';

export function siteYolu(yol: string): string {
  const temiz = yol.startsWith('/') ? yol : `/${yol}`;
  if (temiz === SITE_BASE || temiz.startsWith(`${SITE_BASE}/`)) return temiz;
  return `${SITE_BASE}${temiz}`;
}

export const posta = 'audrqq@gmail.com';
export const baglantilar = {
  audrqq: { tr: 'https://audrqq.com/', en: 'https://audrqq.com/en/' },
  play: 'https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey',
  msStore: {
    tr: 'https://apps.microsoft.com/detail/9N6RL9152D21?hl=tr-TR&gl=TR',
    en: 'https://apps.microsoft.com/detail/9N6RL9152D21?hl=en-US',
  },
  mozilla: 'https://addons.mozilla.org/firefox/addon/keykey-password-manager/',
  winKurucu: `${SITE_BASE}/indir/windows`,
  githubYayinlar: 'https://github.com/audrq/KeyKey/releases/latest',
};

export interface KasaSatir {
  etiket: string;
  sifreli: string;
  acik: string;
  tur: 'parola' | 'kart' | 'not' | 'kod' | 'passkey';
}

export interface CihazBolumu {
  id: 'telefon' | 'bilgisayar' | 'tarayici';
  etiket: string;
  baslik: string;
  metin: string;
  maddeler: string[];
  alt: string;
}

export interface GuvenlikSatir {
  soru: string;
  yanit: string;
}

export interface SssOge {
  soru: string;
  yanit: string;
}

const tr = {
  siteBaslik: 'KeyKey | Parola yöneticisi ve 2FA',
  siteAciklama:
    'Parolaların, 2FA kodların, kartların ve notların cihazında şifreli durur. Hesap yok, sunucu yok, reklam yok, ücretsiz.',
  ogAlt: 'KeyKey — Kasan sende. Anahtarı da.',
  gec: 'İçeriğe geç',
  menuEtiket: 'Ana menü',
  anaDon: 'Ana sayfa',
  dilSec: { tr: 'Türkçe', en: 'English' },

  acilis: {
    vaat: 'Kasan sende. Anahtarı da.',
    baslik: 'Kasayı yalnızca senin ana parolan açar.',
    alt: 'Parolaların, 2FA kodların, kartların ve notların cihazında şifreli durur.',
    indir: 'İndir',
    indirAndroid: "Google Play'den yükle",
    indirWindows: 'Windows için indir',
    tumSecenekler: 'Tüm sürümler',
    telefonAlt: "KeyKey'in Android ana ekranı: kasa sağlığı, son kullanılan kayıtlar ve 2FA kodları",
    windowsAlt: "Windows'ta KeyKey: sol menü, kasa listesi ve seçilen kaydın ayrıntıları",
  },

  serit: ['Hesap yok', 'Sunucu yok', 'Reklam yok', 'Takip yok', 'Ücretsiz'],

  kasa: {
    komut: '› ls kasa/',
    baslik: 'Kilitliyken kimse okuyamaz. Biz de.',
    sekme: 'kasa',
    acDugme: 'Ana parolanla aç',
    kilitleDugme: 'Kilitle',
    ornekNot: 'Örnek veriler',
    kilitliDurum: 'Kasa kilitli. Beş kayıt şifreli görünüyor.',
    acikDurum: 'Kasa açıldı. Beş örnek kayıt okunur durumda.',
    satirlar: [
      {
        etiket: 'E-posta parolası',
        sifreli: '9f4a·c8e1·2b7d·60a3·e5f2',
        acik: 'k9#mP4!vR7xQ2&nL',
        tur: 'parola',
      },
      {
        etiket: 'Banka kartı',
        sifreli: '3d8c·71b4·e90f·a26e',
        acik: '4532 •••• •••• 8814 · 08/29',
        tur: 'kart',
      },
      {
        etiket: 'Ev Wi-Fi notu',
        sifreli: 'b61e·4f90·8a3d·c712·50e8',
        acik: 'Salon-5G · mavi-fincan-42',
        tur: 'not',
      },
      {
        etiket: '2FA kodu',
        sifreli: 'e2a9·0c57',
        acik: '428 168 · 24 sn',
        tur: 'kod',
      },
      {
        etiket: 'Passkey',
        sifreli: '7c01·9e4b·d38a·11f6',
        acik: 'posta.example · cihaz anahtarı',
        tur: 'passkey',
      },
    ] as KasaSatir[],
  },

  cihazlar: {
    komut: '› ls cihazlar/',
    senkronEtiket: 'Eşitleme',
    senkronMetin:
      "Aynı kasayı telefonunla bilgisayarın arasında eşitlemek istersen kendi Google Drive'ını ya da kendi WebDAV sunucunu seçersin. Dosya oraya da ana parolanla şifreli gider.",
    bolumler: [
      {
        id: 'telefon',
        etiket: 'Android',
        baslik: 'Uygulamada ve tarayıcıda tek dokunuşla doldurur.',
        metin:
          'Giriş kutusuna dokun, parmak izinle aç. Parolalar, kartlar, 2FA kodları ve Android 14 ve üstünde passkey’ler aynı kasada durur.',
        maddeler: [
          'Uygulamalarda ve tarayıcılarda otomatik doldurma',
          'Passkey oluşturma ve giriş (Android 14+)',
          'Parmak iziyle kilit açma, sahte uygulama uyarısı',
        ],
        alt: "Android'de KeyKey: bir e-posta kaydının kullanıcı adı, gizli parolası ve 2FA kodu",
      },
      {
        id: 'bilgisayar',
        etiket: 'Windows',
        baslik: 'Bilgisayarında aynı kasa, her programda doldurma.',
        metin:
          'Windows Hello ile aç. Tarayıcıda ya da Steam ve Discord gibi programlarda Ctrl+Shift+L’ye bas; kullanıcı adını, parolanı ve 2FA kodunu panoya atmadan yazsın.',
        maddeler: [
          'Windows Hello ile açma, ekran görüntüsünde gizlenen pencere',
          'Ctrl+Shift+L ile her programda doldurma',
          'Pano geçmişine girmeyen, 30 saniyede silinen kopyalama',
        ],
        alt: "Windows'ta KeyKey: sol gezinme menüsü, ortada kasa ve sağda seçilen kaydın ayrıntıları",
      },
      {
        id: 'tarayici',
        etiket: 'Zen ve Firefox',
        baslik: 'Kutuya tıkla, hesabını seç.',
        metin:
          'Tarayıcı eklentisi yalnızca o adrese ait kayıtları kutunun altında gösterir; sahte bir sitede öneri çıkmaz. Yeni bir şifre girdiğinde kaydetmeyi önerir.',
        maddeler: [
          'Tek tıkla kullanıcı adı ve parola doldurma',
          'Kasa kilitliyken yalnızca Windows Hello ile açıp doldurma',
          'Bilgisayarın içinden konuşur, verin hiçbir sunucuya gitmez',
        ],
        alt: "Zen ve Firefox'ta KeyKey tarayıcı eklentisi: giriş kutusunun altında açılan hesap öneri listesi",
      },
    ] as CihazBolumu[],
  },

  guvenlik: {
    komut: '› cat guvenlik.md',
    sekme: 'guvenlik.md',
    baslik: 'KeyKey neyi görebilir?',
    satirlar: [
      {
        soru: 'Hesap veya e-posta',
        yanit: 'Yok. İndir, ana parolanı belirle, kullanmaya başla.',
      },
      {
        soru: 'Parolaların, kartların, 2FA kodların',
        yanit: 'Hiçbirini. Yalnızca cihazında, ana parolandan türetilen anahtarla şifreli durur.',
      },
      {
        soru: 'Eşitleme dosyası',
        yanit: "Göremez. Kendi Google Drive'ına ya da WebDAV sunucuna şifreli gider.",
      },
      {
        soru: 'Reklam, takip, kullanım bilgisi',
        yanit: 'Yok. KeyKey hiçbir veri toplamaz.',
      },
      {
        soru: 'Şifreleme',
        yanit: 'XChaCha20-Poly1305 (kasa ve kayıtlar) · Argon2id (ana parola, libsodium).',
      },
    ] as GuvenlikSatir[],
    sinirEtiket: 'Bilmen gereken',
    sinirMetin:
      'KeyKey henüz bağımsız bir güvenlik denetiminden geçmedi. Şifreli yedeğini düzenli al; ana parolanı ve kurtarma anahtarını ikisini birden kaybedersen kasan açılamaz ve kimse verilerini kurtaramaz.',
    gizlilikBag: 'Gizlilik bildiriminin tamamı',
    kosullarBag: 'Kullanım koşulları',
  },

  indir: {
    komut: '› ls indir/',
    baslik: 'Cihazına göre indir.',
    androidAd: 'Android',
    androidAlt: 'Google Play',
    androidBilgi: 'Android 11 ve üstü',
    winExeAd: 'Windows',
    winExeAlt: 'Kurulum dosyası (.exe)',
    winExeBilgi: 'Windows 11 (x64) · doğrudan indir',
    githubIndir: "GitHub'dan indir",
    winStoreAd: 'Windows',
    winStoreAlt: 'Microsoft Store',
    winStoreBilgi: 'Windows 11 (x64)',
    eklentiAd: 'Zen ve Firefox',
    eklentiAlt: 'Mozilla eklenti mağazası',
    eklentiBilgi: 'Tarayıcı eklentisi (Windows)',
    guncelSurum: 'Güncel sürüm',
    tumYenilikler: 'Bütün yenilikler',
    guncellemeNotu:
      "Windows'ta KeyKey yeni sürümü kendisi haber verir; Ayarlar → Hakkında'dan da bakabilirsin. Telefonda Google Play günceller.",
    notlar: [
      'Windows kurulum dosyası imzasızdır: SmartScreen uyarırsa "Ek bilgi"ye, ardından "Yine de çalıştır"a tıkla. Güncellerken kasan ve ayarların yerinde kalır.',
      'Zen ve Firefox eklentisi yalnızca bu siteden indirdiğin kurulum dosyasıyla kurulan KeyKey ile çalışır; Microsoft Store sürümüyle çalışmaz.',
    ],
  },

  sss: {
    komut: '› cat sss.md',
    baslik: 'Sık sorulanlar',
    ogeler: [
      {
        soru: 'KeyKey ücretli mi?',
        yanit:
          'Hayır. KeyKey tamamen ücretsiz ve açık kaynaklıdır (GPL-3.0). Abonelik, kilitli özellik ya da reklam yoktur.',
      },
      {
        soru: 'Ana parolamı unutursam ne olur?',
        yanit:
          'Kasa oluştururken yalnızca bir kez gösterilen kurtarma anahtarınla kasayı açıp yeni bir ana parola belirleyebilirsin. Hem ana parolanı hem kurtarma anahtarını kaybedersen kasan açılamaz; bunu çözebilecek bir sunucu ya da arka kapı yoktur.',
      },
      {
        soru: 'Başka bir uygulamadan taşınabilir miyim?',
        yanit:
          'Evet. Bitwarden (JSON, CSV), KeePass (.kdbx), KeePassXC, Chrome ve Firefox’tan parolalarını; Google Authenticator, Aegis ve 2FAS’tan 2FA kodlarını içe aktarabilirsin. Ayrılmak istersen de verilerini CSV ya da JSON olarak dışa aktarabilirsin.',
      },
      {
        soru: 'iPhone veya Mac sürümü var mı?',
        yanit:
          'Şimdilik yok. KeyKey Android (11 ve üstü) ile Windows 11 (x64) üzerinde çalışır; Windows’ta Zen ve Firefox tarayıcı eklentisi de vardır.',
      },
      {
        soru: 'Eşitleme nasıl çalışıyor?',
        yanit:
          'KeyKey’in kendi sunucusu yoktur. İstersen kendi Google Drive hesabındaki gizli uygulama klasörünü ya da kendi WebDAV sunucunu (Nextcloud, ownCloud gibi) seçersin. Kasan cihazından ana parolanla şifreli çıkar; ne Google ne de sunucu içeriğini okuyabilir. Senkron yedeğin yerine geçmez, düzenli şifreli yedek almayı sürdür.',
      },
      {
        soru: 'Tarayıcı eklentisi neden kurulum dosyası istiyor?',
        yanit:
          'Zen ve Firefox eklentisi, bilgisayardaki KeyKey uygulamasıyla yalnızca senin Windows kullanıcına açık yerel bir bağlantı (Native Messaging) üzerinden konuşur. Microsoft Store paketinin yalıtım kuralları bu bağlantıya izin vermediği için eklenti yalnızca bu siteden indirilen kurulum dosyasıyla kurulan KeyKey ile çalışır.',
      },
    ] as SssOge[],
  },

  altlik: {
    etk: 'Alt bağlantılar',
    gizlilik: 'Gizlilik',
    kosullar: 'Koşullar',
    yenilikler: 'Yenilikler',
    eposta: 'e-posta',
    audrqq: 'audrqq',
    iletisimMetin: 'Soru, sorun veya güvenlik bildirimi için:',
  },

  belge: {
    icindekiler: 'İçindekiler',
    digerDil: 'English',
    geri: '‹ KeyKey',
  },

  yeniliklerSayfa: {
    baslik: 'Yenilikler | KeyKey',
    aciklama: "KeyKey'in son sürümlerindeki kullanıcıya görünen değişiklikler.",
    komut: '› cat yenilikler.md',
    sekme: 'yenilikler.md',
    alt: 'Yalnızca yayımlanan sürümlerdeki önemli değişikliklerin sade özeti.',
    yeniEtiket: 'Yeni',
    degisenEtiket: 'Değişenler',
    guvenlikEtiket: 'Güvenlik',
    duzeltilenEtiket: 'Düzeltilenler',
  },

  hata: {
    baslik: '404 | KeyKey',
    bulunamadi: 'Sayfa bulunamadı.',
    don: 'Ana sayfaya dön',
  },
};

const en: typeof tr = {
  siteBaslik: 'KeyKey | Password manager & 2FA',
  siteAciklama:
    'Your passwords, 2FA codes, cards and notes stay encrypted on your device. No account, no server, no ads, free.',
  ogAlt: 'KeyKey — Your vault. Your key.',
  gec: 'Skip to content',
  menuEtiket: 'Main navigation',
  anaDon: 'Home',
  dilSec: { tr: 'Türkçe', en: 'English' },

  acilis: {
    vaat: 'Your vault. Your key.',
    baslik: 'Only your master password opens the vault.',
    alt: 'Your passwords, 2FA codes, cards and notes stay encrypted on your device.',
    indir: 'Download',
    indirAndroid: 'Get it on Google Play',
    indirWindows: 'Download for Windows',
    tumSecenekler: 'All platforms',
    telefonAlt: "KeyKey's home screen on Android: vault health, recently used items and 2FA codes",
    windowsAlt: 'KeyKey on Windows: navigation on the left, vault list in the middle, entry details on the right',
  },

  serit: ['No account', 'No server', 'No ads', 'No tracking', 'Free'],

  kasa: {
    komut: '› ls vault/',
    baslik: 'Locked, no one can read it. Not even us.',
    sekme: 'vault',
    acDugme: 'Unlock with master password',
    kilitleDugme: 'Lock',
    ornekNot: 'Sample data',
    kilitliDurum: 'Vault locked. Five entries shown encrypted.',
    acikDurum: 'Vault unlocked. Five sample entries are now readable.',
    satirlar: [
      {
        etiket: 'Email password',
        sifreli: '9f4a·c8e1·2b7d·60a3·e5f2',
        acik: 'k9#mP4!vR7xQ2&nL',
        tur: 'parola',
      },
      {
        etiket: 'Bank card',
        sifreli: '3d8c·71b4·e90f·a26e',
        acik: '4532 •••• •••• 8814 · 08/29',
        tur: 'kart',
      },
      {
        etiket: 'Home Wi-Fi note',
        sifreli: 'b61e·4f90·8a3d·c712·50e8',
        acik: 'LivingRoom-5G · blue-mug-42',
        tur: 'not',
      },
      {
        etiket: '2FA code',
        sifreli: 'e2a9·0c57',
        acik: '428 168 · 24 s',
        tur: 'kod',
      },
      {
        etiket: 'Passkey',
        sifreli: '7c01·9e4b·d38a·11f6',
        acik: 'mail.example · device key',
        tur: 'passkey',
      },
    ] as KasaSatir[],
  },

  cihazlar: {
    komut: '› ls devices/',
    senkronEtiket: 'Sync',
    senkronMetin:
      'Want the same vault on your phone and computer? Pick your own Google Drive or your own WebDAV server. The file leaves your device encrypted with your master password.',
    bolumler: [
      {
        id: 'telefon',
        etiket: 'Android',
        baslik: 'Fills in apps and browsers with one tap.',
        metin:
          'Tap a sign-in field and unlock with your fingerprint. Passwords, cards, 2FA codes and passkeys (Android 14+) stay together in one encrypted vault.',
        maddeler: [
          'Autofill in apps and browsers',
          'Create and sign in with passkeys (Android 14+)',
          'Fingerprint unlock and unverified app warnings',
        ],
        alt: 'KeyKey on Android: an email entry with its username, hidden password and 2FA code',
      },
      {
        id: 'bilgisayar',
        etiket: 'Windows',
        baslik: 'The same vault on your PC, fills in any app.',
        metin:
          'Unlock with Windows Hello. Press Ctrl+Shift+L in your browser or apps like Steam and Discord to type your username, password and 2FA code without touching the clipboard.',
        maddeler: [
          'Windows Hello unlock, window hidden from screenshots',
          'Press Ctrl+Shift+L to fill in any desktop program',
          'Copied passwords skip clipboard history and clear in 30 s',
        ],
        alt: 'KeyKey on Windows: navigation sidebar, vault entries and selected item details',
      },
      {
        id: 'tarayici',
        etiket: 'Zen & Firefox',
        baslik: 'Click a field, pick your account.',
        metin:
          'The extension only lists entries that match the current site, so nothing appears on phishing pages. When you sign in with a new password, it offers to save it.',
        maddeler: [
          'One-click username and password fill',
          'Unlock right from the page with Windows Hello',
          'Talks locally inside your PC — never sends data online',
        ],
        alt: 'KeyKey browser extension in Zen and Firefox: account suggestions shown right under the email input',
      },
    ] as CihazBolumu[],
  },

  guvenlik: {
    komut: '› cat security.md',
    sekme: 'security.md',
    baslik: 'What can KeyKey see?',
    satirlar: [
      {
        soru: 'Account or email',
        yanit: 'None. Install, choose your master password, done.',
      },
      {
        soru: 'Passwords, cards and 2FA codes',
        yanit: 'Nothing. They stay on your device, encrypted with a key derived from your master password.',
      },
      {
        soru: 'Sync file',
        yanit: 'Nothing. It travels encrypted to your Google Drive or your own WebDAV server.',
      },
      {
        soru: 'Ads, tracking, analytics',
        yanit: 'None. KeyKey collects no data.',
      },
      {
        soru: 'Encryption',
        yanit: 'XChaCha20-Poly1305 (vault & entries) · Argon2id (master password, libsodium).',
      },
    ] as GuvenlikSatir[],
    sinirEtiket: 'Good to know',
    sinirMetin:
      'KeyKey has not yet had an independent security audit. Take regular encrypted backups; if you lose both your master password and your recovery key, your vault cannot be opened and no one can recover your data.',
    gizlilikBag: 'Full privacy policy',
    kosullarBag: 'Terms of use',
  },

  indir: {
    komut: '› ls download/',
    baslik: 'Get KeyKey for your device.',
    androidAd: 'Android',
    androidAlt: 'Google Play',
    androidBilgi: 'Android 11 and later',
    winExeAd: 'Windows',
    winExeAlt: 'Installer (.exe)',
    winExeBilgi: 'Windows 11 (x64) · direct download',
    githubIndir: 'Download from GitHub',
    winStoreAd: 'Windows',
    winStoreAlt: 'Microsoft Store',
    winStoreBilgi: 'Windows 11 (x64)',
    eklentiAd: 'Zen & Firefox',
    eklentiAlt: 'Mozilla Add-ons',
    eklentiBilgi: 'Browser extension (Windows)',
    guncelSurum: 'Latest version',
    tumYenilikler: 'All release notes',
    guncellemeNotu:
      'On Windows, KeyKey notifies you when a new version is out; you can also check under Settings → About. On Android, Google Play updates it.',
    notlar: [
      'The Windows installer is unsigned: if SmartScreen warns you, choose "More info", then "Run anyway". Updating keeps your vault and settings intact.',
      'The Zen and Firefox extension requires KeyKey installed with the Windows installer from this site; it does not work with the Microsoft Store version.',
    ],
  },

  sss: {
    komut: '› cat faq.md',
    baslik: 'Questions',
    ogeler: [
      {
        soru: 'Is KeyKey free?',
        yanit:
          'Yes. KeyKey is completely free and open source (GPL-3.0). No subscriptions, no locked features, no ads.',
      },
      {
        soru: 'What happens if I forget my master password?',
        yanit:
          'You can open your vault with the recovery key shown once when you created it, and set a new master password. If you lose both your master password and your recovery key, your vault cannot be opened — there is no server or backdoor.',
      },
      {
        soru: 'Can I move my passwords from another app?',
        yanit:
          'Yes. Import logins from Bitwarden (JSON, CSV), KeePass (.kdbx), KeePassXC, Chrome and Firefox, and 2FA codes from Google Authenticator, Aegis and 2FAS. You can also export to CSV or JSON whenever you want to leave.',
      },
      {
        soru: 'Is there an iPhone or Mac version?',
        yanit:
          'Not at the moment. KeyKey runs on Android (11 and later) and Windows 11 (x64), with a browser extension for Zen and Firefox on Windows.',
      },
      {
        soru: 'How does syncing work?',
        yanit:
          'KeyKey has no server of its own. You choose either the hidden app folder in your Google Drive or your own WebDAV server (such as Nextcloud or ownCloud). Your vault leaves your device encrypted with your master password, so neither Google nor the server can read it. Sync is not a backup — keep taking encrypted backups.',
      },
      {
        soru: 'Why does the browser extension need the installer?',
        yanit:
          'The Zen and Firefox extension talks to KeyKey on your PC through a local Native Messaging bridge accessible only to your Windows user. Microsoft Store sandboxing blocks that local bridge, so the extension only works with KeyKey installed using the installer from this site.',
      },
    ] as SssOge[],
  },

  altlik: {
    etk: 'Footer links',
    gizlilik: 'Privacy',
    kosullar: 'Terms',
    yenilikler: "What's new",
    eposta: 'email',
    audrqq: 'audrqq',
    iletisimMetin: 'For questions, issues or security reports:',
  },

  belge: {
    icindekiler: 'On this page',
    digerDil: 'Türkçe',
    geri: '‹ KeyKey',
  },

  yeniliklerSayfa: {
    baslik: "What's new | KeyKey",
    aciklama: 'Plain summaries of user-facing changes in recent KeyKey releases.',
    komut: '› cat whats-new.md',
    sekme: 'whats-new.md',
    alt: 'Plain summaries of notable changes in published releases.',
    yeniEtiket: 'New',
    degisenEtiket: 'Changed',
    guvenlikEtiket: 'Security',
    duzeltilenEtiket: 'Fixed',
  },

  hata: {
    baslik: '404 | KeyKey',
    bulunamadi: 'Page not found.',
    don: 'Back home',
  },
};

export const metinler: Record<Dil, typeof tr> = { tr, en };
