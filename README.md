<div align="center">

<img src="resources/design/keykey-simge-yuvarlak.svg" width="96" alt="KeyKey simgesi">

# KeyKey

**Android ve Windows için hesapsız, sunucusuz, açık kaynak parola yöneticisi ve 2FA doğrulayıcı.**

[![CI](https://github.com/audrq/KeyKey/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/audrq/KeyKey/actions/workflows/ci.yml)
[![Son sürüm](https://img.shields.io/github/v/release/audrq/KeyKey?label=s%C3%BCr%C3%BCm)](https://github.com/audrq/KeyKey/releases/latest)
[![Android 11 ve üstü](https://img.shields.io/badge/Android-11%2B-3DDC84?logo=android&logoColor=white)](https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey)
[![Windows 11](https://img.shields.io/badge/Windows-11-0078D4?logo=windows11&logoColor=white)](https://apps.microsoft.com/detail/9N6RL9152D21)
[![Lisans: GPL-3.0](https://img.shields.io/badge/lisans-GPL--3.0-blue)](LICENSE)

[Kullanım kılavuzu](resources/docs/kullanim.md) · [Güvenlik tasarımı](resources/docs/guvenlik-tasarimi.md) · [Site](https://audrqq.com/keykey/) · [Gizlilik](https://audrqq.com/keykey/gizlilik/) · [Değişiklik günlüğü](resources/CHANGELOG.md) · [English](#in-english)

<img src="resources/design/kilavuz/04-kasa-listesi.webp" width="190" alt="Kasa listesi">
<img src="resources/design/kilavuz/09-2fa-kodlari.webp" width="190" alt="2FA kodları">
<img src="resources/design/kilavuz/08-parola-uretici.webp" width="190" alt="Parola üretici">
<img src="resources/design/kilavuz/15-koyu-tema.webp" width="190" alt="Koyu tema">

</div>

## Neden KeyKey?

- **Verilerin sende kalır.** KeyKey'in sunucusu da hesabı da yok. Kasan telefonunda ve bilgisayarında şifreli durur.
- **Parolaların şifresiz hiçbir yere gitmez.** KeyKey dört işlem için internete bağlanır.
  - **Sızıntı kontrolü:** parola özetinin yalnızca ilk 5 karakteri gider.
  - **Senkron:** kasan, kendi Google Drive'ın ya da kendi WebDAV sunucun (Nextcloud, ownCloud…) üzerinden ana parolanla uçtan uca şifreli eşitlenir.
  - **Site doğrulaması:** otomatik doldurmada uygulamanın sitesindeki `assetlinks.json` okunur.
  - **Windows kurucusuyla yüklediysen** KeyKey günde bir kez kendi sitesinden yeni sürüm olup olmadığını denetler. Bu denetimde yalnızca sürüm numarasını gönderir. Ayarlar → Hakkında'dan kapatabilirsin.

  Ağ kodu altı dosyayla sınırlıdır. Her derlemede bu sınır denetlenir.
- **Yedeğin senin elinde.** Şifreli yedeği istediğin klasöre elle ya da otomatik olarak alırsın.
- **Kodu açık.** Uygulamanın ne yaptığını herkes inceleyebilir.

## Özellikler

| Alan | Özellikler |
|---|---|
| **Ana sayfa ve kasa** | Kasa sağlığı, son kullanılanlar ve 2FA kodları tek bakışta; parolalar, kartlar ve notlar tek Kasa sekmesinde bölüm bölüm; renkli kayıtlar ve uygulama simgeleri |
| **Parola kasası** | Arama, klasörler, favoriler, toplu seçim, çöp kutusu, parola geçmişi; parola üretici ve güç ölçer; zayıf ve tekrar eden parolaları gösteren parola raporu; isteğe bağlı sızıntı kontrolü (Have I Been Pwned) |
| **Kartlar ve notlar** | Banka kartları (numara, son kullanma, güvenlik kodu, PIN; marka numaradan anlaşılır) ve güvenli notlar |
| **2FA doğrulama** | TOTP, HOTP ve Steam Guard kodları; QR ile ekleme; Google Authenticator, Aegis ve 2FAS'tan aktarım; kodları göstermek için isteğe bağlı ek onay |
| **Otomatik doldurma** | Android uygulamalarında ve tarayıcılarda parola doldurma ve kaydetme, ödeme formlarında kart doldurma; uygulamalar imza sertifikasıyla eşleşir, şüpheli durumlarda uyarı verilir |
| **Passkey** | Android 14 ve üstünde passkey sağlayıcısı: sitelerde ve uygulamalarda passkey oluşturma ve onunla giriş; passkey'ler kasada şifreli, yedek ve senkronla taşınır; Bitwarden ve KeePassXC'den içe aktarma |
| **Kilit** | Ana parola, parmak izi ya da Windows Hello ile açma, kurtarma anahtarı; otomatik kilitlenme ve arka planda kilitlenme süresi |
| **Yedek ve aktarım** | Şifreli yedek, otomatik yedek ve geri yükleme; Bitwarden, Chrome, Firefox ve KeePassXC'den içe aktarma, KeePass dosyalarını (`.kdbx`) doğrudan açma; başka bir parola yöneticisine geçmek için şifresiz dışa aktarma (CSV ya da JSON) |
| **Senkron** | Kendi Google Drive'ın ya da WebDAV sunucun üzerinden telefonlar ve bilgisayarlar arasında uçtan uca şifreli eşitleme; yeni cihazı senkrondan kurma, başka kasası olan cihazı katma; bir cihazı listeden kaldırma ya da senkronu bütün cihazlarda kapatma, istenirse kaybolan cihazın verilerini uzaktan silme |
| **Windows** | Aynı kasa bilgisayarda: Windows'un kendi görünümünde menü, liste ve ayrıntı yan yana; Windows Hello, pano geçmişine girmeyen kopyalama, ekran görüntüsü engeli, klavye kısayolları, panodan QR okuma; tarayıcıda ve programlarda kısayolla doldurma (Ctrl+Shift+L), Zen ve Firefox eklentisi, bildirim alanı, uygulama içinden güncelleme |
| **Görünüm** | Yüzen cam menü; açık, koyu ya da sistem teması; Türkçe ve İngilizce |

## Kurulum

**Android 11 ve üstü:** [Google Play](https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey) üzerinden indirilir; KeyKey Android'de yalnızca Google Play'den dağıtılır.

**Windows 11:**

- **[Windows kurucusu](https://audrqq.com/keykey/#indir)** (önerilen) yönetici izni istemez. İndirdiğin `KeyKey-<sürüm>-windows-x64-kurulum.exe` dosyasının özetini `Get-FileHash .\KeyKey-<sürüm>-windows-x64-kurulum.exe` ile hesaplayıp [aynı sürümün `sha256` değeriyle](https://audrqq.com/keykey/indir/surum.json) karşılaştır. Kurucu imzasız olduğu için SmartScreen uyarır (**Ek bilgi** → **Yine de çalıştır**). Uygulama güncellemeleri KeyKey'in sitesinden alır.
- **[Microsoft Store](https://apps.microsoft.com/detail/9N6RL9152D21)** paketi Microsoft tarafından imzalanır ve güncellenir. Yeni sürümler incelemeden sonra gelir. Zen ve Firefox eklentisi, Windows açılınca başlatma ve uygulama içi güncelleme yalnızca sitedeki kurucuyla yüklenen sürümde bulunur.
- **Tarayıcı eklentisi** için sitedeki Windows kurucusuyla KeyKey'i kur. Zen veya Firefox'ta [Mozilla mağazasını](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) açıp KeyKey'i ekle.

<img src="resources/microsoft-store/ekran-goruntuleri/01-kasa-tr.png" width="760" alt="Windows'ta KeyKey: solda menü, ortada kasa, sağda seçilen kaydın ayrıntısı">

İlk kasa, otomatik doldurma, 2FA, yedek, senkron ve bilinen sınırlar ekran görüntüleriyle [kullanım kılavuzunda](resources/docs/kullanim.md).

## Güvenlik yaklaşımı

- **Kendi kriptografimizi yazmıyoruz.** Kasa denenmiş [libsodium](https://libsodium.org) kütüphanesiyle şifrelenir: ana paroladan anahtar türetmek için **Argon2id**, verileri şifrelemek için **XChaCha20-Poly1305**.
- **Standart algoritmalar test vektörleriyle doğrulanır.** 2FA kodları (TOTP, HOTP) ve başka uygulamaların şifreli dışa aktarmalarını açmak için gereken birkaç algoritmayı biz uyguluyoruz; hepsi RFC test vektörleriyle sınanır.
- **Arka kapı yok.** Ana parola hiçbir yerde saklanmaz. Onu ve kurtarma anahtarını birlikte kaybedersen verilerin geri getirilemez. Senkron sunucusu da yalnızca şifreli dosya görür.
- **Veri toplanmaz.** KeyKey'de analitik, reklam ya da hata raporlama yok ([gizlilik bildirimi](https://audrqq.com/keykey/gizlilik/)).

Neyin korunduğu ve neyin korunmadığı, [güvenlik tasarımı belgesinin](resources/docs/guvenlik-tasarimi.md) "Tehdit modeli" ve "Bilinen sınırlar" bölümlerinde. Projenin OWASP MASVS'e göre yaptığı kendi denetimi [denetim belgesinde](resources/docs/guvenlik-denetimi.md).

Bir güvenlik açığı bulursan lütfen [güvenlik politikasındaki](.github/SECURITY.md) adımları izle; herkese açık issue açma.

## Proje hakkında

KeyKey'in kodunun büyük kısmı bir yapay zekâ kodlama asistanıyla yazıldı. Yönü ve kararları proje sahibi belirledi, uygulamayı kendi telefonunda ve bilgisayarında kullanarak denedi. KeyKey bağımsız bir güvenlik denetiminden geçmedi; en kritik bölümleri (şifreleme, kilit, senkron, yedek, otomatik doldurma) çok ajanlı bir yapay zekâ incelemesinden geçti ve bulgular düzeltildi. Bu yüzden testlere, belgelenmiş kararlara ve dışarıdan incelemeye ayrıca önem veriliyor:

- **Testler:** 3000'i aşkın Dart testi ve Kotlin testleri her değişiklikte CI'da koşuyor; emülatör ve cihaz testleri her fazın sonunda Android 11 ve 17'de çalıştırılıyor.
- **Denetimler:** CI her değişiklikte gizli bilgi taraması ve APK güvenlik denetimi yapıyor. Yayın zinciri her hafta ve yayın dosyalarına dokunan her değişiklikte, tek kullanımlık bir anahtarla baştan sona deneniyor.
- **Kararlar:** Her kararın gerekçesi [yol haritasında](resources/yol-haritasi.md) yazılı. İnceleme ve geri bildirim için [issue'lar](https://github.com/audrq/KeyKey/issues) açık.

| Belge | İçerik |
|---|---|
| [Kullanım kılavuzu](resources/docs/kullanim.md) | Kurulumdan yedeğe adım adım, ekran görüntüleriyle |
| [Güvenlik tasarımı](resources/docs/guvenlik-tasarimi.md) | Tehdit modeli, anahtar hiyerarşisi, bilinen sınırlar |
| [Güvenlik denetimi](resources/docs/guvenlik-denetimi.md) | OWASP MASVS'e göre kendi denetimimiz |
| [Senkron](resources/docs/senkron.md) | Senkronun tasarımı: dosyalar, birleştirme, çakışmalar |
| [Senkronu durdurmak](resources/docs/senkron-durdurma.md) | Kaldır, bütün cihazlarda kapatma ve uzaktan silme |
| [Windows sürümü](resources/docs/windows.md) | Bilgisayardaki kasa, Windows Hello, dağıtım |
| [Yayın](resources/docs/yayin.md) | Anahtarlar, sürüm numarası, Google Play ve Microsoft Store |
| [Bağımlılıklar](resources/docs/bagimliliklar.md) | Kullanılan paketler, lisanslar, derlemede indirilenler |
| [Değişiklik günlüğü](resources/CHANGELOG.md) | Sürümlerde ne değişti |
| [Yol haritası](resources/yol-haritasi.md) | Fazlar, kararlar, sıradaki işler |

## Geliştirme

[Flutter](https://flutter.dev) ve Dart; Android'e özgü bölümler için Kotlin, Windows'a özgü bölümler için C++. Kasa, kaynaktan derlenen SQLite üstünde kayıt kayıt şifreli tutulur. Proje fazlar hâlinde ilerler ve her fazın kendi dalı vardır. Çalışma düzeni [yol haritasında](resources/yol-haritasi.md#çalışma-düzeni), katkı kuralları [katkı rehberinde](.github/CONTRIBUTING.md).

<details>
<summary><b>Windows'ta geliştirme ortamı</b></summary>

1. [Flutter](https://docs.flutter.dev/get-started) ve Android Studio'yu kur.
2. [Git for Windows](https://git-scm.com/install/windows) kurup `C:\Program Files\Git\bin` klasörünü PATH'e ekle.
3. GNU Make kur: `winget install ezwinports.make`
4. Visual Studio'yu "Desktop development with C++" iş yüküyle kur.
5. Düzenleyiciyi yeniden başlat, sonra çalıştır:

```powershell
flutter pub get
flutter test
flutter run

# Emülatör testleri, çalışan bir emülatör gerekir
flutter test integration_test -d <emülatör>

# Parmak izi, pano ve kamera betikleri dahil bütün cihaz testleri
bash resources/scripts/all-device-tests.sh <emülatör>

# Cihaz yardımcıları: ui.sh (uiautomator), it.sh (dosya dosya test),
# kur-kasa.sh (ilk kurulumda deneme kasası)
bash resources/scripts/cihaz/it.sh <emülatör> f "integration_test/a_test.dart integration_test/b_test.dart"
bash resources/scripts/cihaz/kur-kasa.sh <emülatör>
```

Repoyu `C:\KeyKey` ya da `D:\Projeler\KeyKey` gibi kısa bir yola klonla; uzun yollarda libsodium derlemesi hata verebiliyor. Ayrıntılar yol haritasının [Geliştirme ortamı](resources/yol-haritasi.md#geliştirme-ortamı) bölümünde.

</details>

## In English

KeyKey is an open-source password manager and 2FA authenticator for Android 11+ and Windows 11, with no account and no server. The vault stays encrypted on your device (libsodium: Argon2id and XChaCha20-Poly1305). Optional end-to-end encrypted sync goes through your own Google Drive or your own WebDAV server (Nextcloud, ownCloud…); you can remove a device or turn sync off everywhere, and optionally erase a lost device's data remotely. The app is available in English and Turkish; the project's documents are in Turkish.

- **Features:** a home screen with vault health, recent items and 2FA codes; passwords, bank cards and secure notes in one Vault tab; TOTP/HOTP/Steam codes; autofill for apps and browsers; a passkey provider (Android 14+); encrypted and automatic backups; imports from Bitwarden, Chrome, Firefox, KeePassXC, KeePass (.kdbx) files, Google Authenticator, Aegis and 2FAS.
- **Download KeyKey** for Android from [Google Play](https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey). On Windows, use the [Microsoft Store](https://apps.microsoft.com/detail/9N6RL9152D21) or the [unsigned installer from the KeyKey website](https://audrqq.com/keykey/en/#indir). Compare the installer's SHA-256 with the [hash for that version](https://audrqq.com/keykey/indir/surum.json) before running it (SmartScreen → "More info" → "Run anyway").
- **Browser extension** — Install KeyKey with the Windows installer from the KeyKey website, then open [Mozilla Add-ons](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) in Zen or Firefox and add KeyKey.
- **About:** most of the code was written with an AI coding assistant; the owner set the direction and tested it on their own phone and computer. KeyKey has not had an independent security audit. Its most critical parts (crypto, lock, sync, backup, autofill) went through a multi-agent AI review, and the findings were fixed.
- **English documents:** [security design summary](resources/docs/security-summary.md), [privacy policy](https://audrqq.com/keykey/privacy/), [terms of use](https://audrqq.com/keykey/terms/) and [security policy](.github/SECURITY.md#security-policy).

## Lisans

© 2026 KeyKey geliştiricileri. KeyKey, [GNU GPL v3.0](LICENSE) lisansıyla dağıtılır: kaynak kodunu inceleyebilir, değiştirebilir ve aynı lisansla paylaşabilirsin. Google Drive senkronu için Google Play hizmetleri kütüphaneleriyle birlikte dağıtılabilmesine [ek izin](resources/LISANS-EK-IZNI.md) verilmiştir (GPL-3.0 madde 7). KeyKey **hiçbir garanti olmadan**, olduğu gibi sunulur (lisansın 15. ve 16. maddeleri). Uygulamayı ilk açtığında [kullanım koşulları](https://audrqq.com/keykey/kosullar/) ([English](https://audrqq.com/keykey/terms/)) gösterilir. Kullanılan kütüphanelerin lisansları uygulamada Ayarlar → Hakkında → Lisanslar'da ve [bağımlılıklar belgesinde](resources/docs/bagimliliklar.md).
