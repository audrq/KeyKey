# Google Cloud: OAuth istemcisi

Google Drive senkronunun ([tasarım](../docs/google-drive.md)) çalışması için proje sahibinin Google hesabıyla bir kez yapılır. Ücretsizdir, faturalandırma hesabı gerekmez. Depoya hiçbir gizli bilgi girmez: Android istemcisinin gizli anahtarı yoktur, Google uygulamayı paket adı ve imza parmak iziyle tanır.

Konsolun menü adları İngilizce verilmiştir; konsol Türkçe açılırsa aynı sıradaki karşılıkları seçilir.

## 1. Proje

1. [console.cloud.google.com](https://console.cloud.google.com) → üstteki proje seçici → **New project**. Ad: `KeyKey`. Kuruluş yoksa "No organization" kalır. **Create**.
2. Proje seçiliyken **APIs & Services → Library** → "Google Drive API" → **Enable**.

## 2. Google Auth Platform

Sol menü **Google Auth Platform** (ya da **APIs & Services → OAuth consent screen**). İlk açılışta **Get started**:

1. **App information:** App name `KeyKey`; User support email: kendi adresin.
2. **Audience:** **External**.
3. **Contact information:** kendi adresin.
4. Kullanıcı verisi politikasını kabul et → **Create**.

Sonra:

- **Branding:**
  - App home page: `https://audrqq.com/keykey/`
  - Privacy policy: `https://audrqq.com/keykey/gizlilik/`
  - Terms of service: `https://audrqq.com/keykey/kosullar/`
  - Authorized domains: `audrqq.com`
  - **Logo:** kasa kadranlı KeyKey logosu ([`logo-120.png`](logo-120.png)), 2026-12-27'de onaylandı. Düz K harfi "markaya özgü değil" diye reddedilmişti. Logo, ad ya da adres değişirse marka yeniden doğrulanır: alan adı aynı hesapla Search Console'da kayıtlı olmalı, onaydan sonra 7 gün içinde **Publish branding**'e basılmalı.
- **Data access → Add or remove scopes:** yalnızca `https://www.googleapis.com/auth/drive.appdata` ("See, create, and delete its own configuration data in your Google Drive"). Listede yoksa en alttaki kutuya elle yaz. **Update → Save**. Bu izin "non-sensitive" bölümünde görünmeli; başka bölümde görünürse dur ve haber ver.
- **Audience → Publishing status:** **Publish app** → onayla. Durum "In production" olmalı. ("Testing" durumunda yalnızca test kullanıcıları girebilir ve izin 7 günde düşer.)

## 3. Android istemcileri

**Clients → Create client → Application type: Android.** Her biri için paket adı aynı: `io.github.aaudraa.keykey`. Custom URI scheme ayarı kapalı kalır.

| Ad | SHA-1 | Ne zaman |
|---|---|---|
| `KeyKey geliştirme` | `F9:BB:90:73:4E:61:D0:A8:CB:EE:8E:F1:22:43:26:F4:B1:72:9A:0C` | Bu bilgisayarın hata ayıklama anahtarı; emülatörde denemek için. 2026-12-20 formatından sonra yenilendi (eskisi `FE:34:1A:…:56:F4`). |
| `KeyKey yükleme anahtarı` | `96:93:87:35:4B:0E:B7:05:C2:4E:5A:AE:7E:B7:F1:F0:8E:80:FD:42` | Şimdi. Taslak yayındaki AAB'den kurulan denemeler için. |
| `KeyKey Play` | `A2:1C:9F:C5:C4:32:CA:D8:50:79:9E:98:52:53:31:AE:2C:96:4C:CC` | Play'den kurulan sürüm bunu kullanır. Play'in imzaladığı evrensel APK'dan okundu (2026-12-01; SHA-256 `A4:65:DB:…:51:30`). Play Console'daki "Uygulama imzalama" sayfası sertifikaları başlıksız listeler; değer oradan değil APK'dan doğrulanır. |

Ayrıca bir masaüstü istemcisi: **Create client → Application type: Desktop app**, ad `KeyKey masaüstü deneme`. Windows sürümünün (Faz 3) Drive'daki aynı klasörü görebildiğini şimdiden denemek için. Çıkan JSON dosyasını (**Download JSON**) depoya koyma; Claude'a dosyanın bilgisayardaki yerini söyle.

Her istemci için **Create**. Çıkan "Client ID" bir yere yazılmak zorunda değil; uygulama onu kullanmaz.

## 4. Bitince

Claude'a "OAuth tamam" de. Emülatörde gerçek Drive denemesi için ayrıca emülatöre bir Google hesabıyla giriş gerekir (ayrı bir deneme hesabı önerilir); o adım geldiğinde ayrıca söylenir.
