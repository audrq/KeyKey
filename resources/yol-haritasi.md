# KeyKey yol haritası

KeyKey, Android için hesapsız, sunucusuz ve açık kaynak bir parola yöneticisi ve 2FA uygulaması. Google Play'de, Windows sürümü Microsoft Store'da dağıtılır. Bu belge neyi, hangi sırayla ve neden yaptığımızın tek kaynağıdır; her faz bittiğinde güncellenir.

**Son güncelleme:** 2026-12-27 · **Son sürüm:** `1.26.0` dört kanalda herkese açık. [Google Play](https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey) (2026-12-24), GitHub (Windows kurucusu), Microsoft Store ve [Mozilla mağazası](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) (2026-12-27). GitHub yayınındaki eklenti hâlâ 1.25.2. Faz 1-9 bitti, kodları `main`'de; Faz 10 henüz yok. Faz 1 herkese açık yayın ve telefon denemesiyle kapandı (2026-12-24). Windows'ta dağıtım Microsoft Store (2026-12-08'de yeniden açıldı) ve GitHub'daki kurulum dosyası. Açık işler: aşağıdaki bakım bölümlerinin işaretsiz maddeleri.

## Durum

| Faz | Konu | Büyüklük | Branch | Durum |
|---|---|---|---|---|
| 1 | Google Play | M | `faz/1-google-play` | Bitti: `1.26.0` [Google Play'de herkese açık](https://play.google.com/store/apps/details?id=io.github.aaudraa.keykey) (2026-12-24), `main`'de; Play'den güncellenen sürüm proje sahibinin telefonunda denendi |
| 2 | Google Drive senkronu | L | `faz/2-google-drive` | Bitti, `main`'de |
| 3 | Windows sürümü | XL | `faz/3-windows` | Bitti: [Microsoft Store'da yayında](https://apps.microsoft.com/detail/9N6RL9152D21) (2026-12-03), `main`'de; Store sürümüyle telefon arasında Drive denemesi geçti (2026-12-08) |
| 4 | Yeni tasarım | XL | `faz/4-yeni-tasarim` | Bitti: `1.16.0` Play kapalı testinde ve Microsoft Store'da (2026-12-05), `main`'de |
| 5 | Senkronu durdurma ve ayarlar | M | `faz/5-senkron-durdurma` | Bitti: `1.17.0` GitHub'da ve Play kapalı testinde (2026-12-06) |
| 6 | Otomatik doldurma isabeti | M | `faz/6-doldurma-isabeti` | Bitti: `1.18.0` GitHub'da (2026-12-07), Play kapalı testinde |
| 7 | Windows'ta tarayıcı doldurma | XL | `faz/7-masaustu-doldurma` | Bitti: `1.19.0` GitHub'da (2026-12-08), Play kapalı testinde |
| 8 | Zen eklentisi | L | `faz/8-zen-eklentisi` | Bitti: `1.22.0` GitHub'da (2026-12-08), Mozilla imzalı eklentiyle; Store'a gönderildi |
| 9 | Tarayıcıda şifre kaydetme | M | `faz/9-sifre-kaydetme` | Bitti: `1.23.0` GitHub'da (2026-12-12), Mozilla imzalı eklentiyle; proje sahibinin denemesi tamam |

Büyüklük göreli iş miktarını gösterir, takvim sözü değildir. Dal adları faz başlayınca kesinleşir. İlerlemeyi [milestone'lardan](https://github.com/audrq/KeyKey/milestones) da izleyebilirsin.

## Bugüne kadar

KeyKey `1.13.0` ile şunları yapıyor (ayrıntılar [kullanım kılavuzunda](docs/kullanim.md), güvenlik kuralları [güvenlik tasarımında](docs/guvenlik-tasarimi.md)):

- **Kasa:** ana parola, kurtarma anahtarı ve parmak iziyle açılan şifreli kasa; arka planda kilitlenme süresi; kurtarma anahtarını yenileme.
- **Kayıtlar:** parolalar, kartlar, güvenli notlar, klasörler, sık kullanılanlar, parola geçmişi, özel alanlar, çöp kutusu, toplu seçim; parola üretici ve güç ölçer; parola raporu ve isteğe bağlı sızıntı kontrolü (Have I Been Pwned, k-anonimlik).
- **2FA:** TOTP, HOTP ve Steam Guard kodları; QR ve görselden ekleme; kayda bağlama.
- **Otomatik doldurma:** uygulamalarda ve güvenilen tarayıcılarda giriş ve kart doldurma, kaydetme önerisi, satır içi öneriler; uygulama ve site eşleştirmesi (Android'in doğruladığı siteler, isteğe bağlı `assetlinks.json` doğrulaması).
- **Passkey sağlayıcısı** (Android 14 ve üstü).
- **Yedek ve taşıma:** şifreli yedek, otomatik yedek, kendi WebDAV sunucusu üzerinden uçtan uca şifreli senkron; Bitwarden, KeePass (`.kdbx`), KeePassXC, Firefox, Chrome, Aegis, 2FAS ve Google Authenticator'dan içe aktarma.
- **Arayüz:** Türkçe ve İngilizce, açık ve koyu tema, erişilebilirlik (TalkBack, büyük yazı).

## Temel kararlar

| Konu | Karar | Neden |
|---|---|---|
| Platform | Android ve Windows 11 (x64, 1.15.0'dan) | Otomatik doldurma ve passkey yalnızca Android'de; Windows'ta kasa, kayıtlar, 2FA, yedek ve senkron. iOS için Mac gerekiyor, planda değil. |
| Dağıtım | Android'de yalnızca Google Play; Windows'ta Microsoft Store ve KeyKey'in sitesinde imzasız kurucu | Kullanıcıların uygulama bulduğu yer. Windows'ta Store sürümünü Microsoft imzalar; kod imzalama sertifikası alınmadı, sitedeki kurucunun yanında SHA-256 özeti yayımlanır ([Windows](docs/windows.md)). Uygulamanın imza anahtarı Play App Signing'de, bizde yalnızca yükleme anahtarı var ([yayın](docs/yayin.md)). |
| En düşük sürüm | Android 11 (API 30) | Elimizdeki en eski emülatör bu; test edemediğimiz sürümü desteklemiyoruz. Satır içi doldurma önerileri de bu sürümle geldi. |
| Veri | Cihazda ve kullanıcının seçtiği yerde; bizim sunucumuz ve hesabımız yok | Saldırı yüzeyi küçülür, başkasının verisini koruma yükü doğmaz. Senkronda veri kullanıcının kendi sunucusuna uçtan uca şifreli gider. |
| İnternet | Kullanıcının açtığı özellikler ve Windows kurucusuyla yüklenen sürümün kapatılabilen günlük güncelleme denetimi | Denetim KeyKey'in sitesine sürüm numarasını gönderir. Kasadan çıkan veri uçtan uca şifrelidir ya da parolayı göndermeyen bir yöntemle (k-anonimlik) gider. Bir test ağ kodunu altı dosyayla sınırlar. |
| Lisans | GPL-3.0 | Değiştirip dağıtan herkes kaynak kodunu da açmak zorunda. |
| Dil | Repo Türkçe, koddaki adlar İngilizce, arayüz Türkçe ve İngilizce | Proje Türkçe yürüyor; kodda İngilizce ad Dart ve Flutter dünyasının standardı. |
| Paket kimliği | `io.github.aaudraa.keykey` | Play'de kalıcıdır, değiştirilemez. |

## Teknoloji seçimleri

| İhtiyaç | Seçim | Lisans | Neden |
|---|---|---|---|
| Uygulama çatısı | Flutter 3.47.9, Dart 3.13.7 | BSD-3 | CI aynı sürüme sabitlenir. |
| Android'e özgü kod | Kotlin | — | Otomatik doldurma, passkey ve Keystore gibi işler Flutter'dan yapılamıyor. |
| Windows'a özgü kod | C++ (Win32, C++/WinRT) | — | Pano işaretleri, ekran koruması, oturum ve uyku olayları, Windows Hello; `windows/runner/` altında. |
| Windows'ta içe aktarma kriptosu | Windows CNG (`bcrypt`) ve Argon2 başvuru kaynağı | — | Android'deki AES-GCM ve AES-KDF'in karşılığı; Argon2 Android'dekiyle aynı kaynaktan. |
| Durum yönetimi | `flutter_riverpod` | MIT | Yaygın ve test etmesi kolay. |
| Yönlendirme | `go_router` | BSD-3 | Flutter ekibinin paketi. |
| Veritabanı | `drift` ve `sqlite3` (SQLite kaynaktan derleniyor) | MIT, kamu malı | Tür güvenli sorgular ve göçler. |
| Kriptografi | `sodium` (libsodium) | BSD-3, ISC | Argon2id, XChaCha20-Poly1305, HKDF ve korumalı bellek tek pakette. |
| Passkey imzası | Android'in P-256 sağlayıcısı | — | İncelenmiş, sabit zamanlı uygulama. |
| 2FA hesaplama | Kendi kodumuz ve `crypto` | BSD-3 | Algoritma kısa ve RFC test vektörleriyle doğrulanıyor. |
| QR okuma | `flutter_zxing`, `camera` | MIT, Apache-2.0, BSD-3 | Tamamen cihazda çalışıyor. |
| Dart-Kotlin ve Dart-C++ köprüsü | `pigeon` | BSD-3 | Tür güvenli kanallar. |
| Parmak izi | `androidx.biometric` | Apache-2.0 | Anahtar Keystore'da, `BIOMETRIC_STRONG` ve `CryptoObject` ile. |
| Windows Hello | `Windows.Security.Credentials` (`KeyCredentialManager`) | — | Kasa anahtarı Hello'nun TPM'deki anahtarının imzasından türetilen anahtarla sarılır ([güvenlik tasarımı](docs/guvenlik-tasarimi.md#windows-hello)). |
| Kod kalitesi | `very_good_analysis` | MIT | Sıkı lint kuralları. |

Bütün bağımlılıklar ve lisansları: [bağımlılıklar](docs/bagimliliklar.md).

### Bilerek kullanmadığımız paketler

| Paket | Neden |
|---|---|
| `mobile_scanner` | Android'de kapalı kaynak Google ML Kit kullanıyor. |
| `flutter_autofill_service` | AGPL-3.0; ayrıca projenin en kritik kodunu kendimiz yazmak istiyoruz. |
| `local_auth` | Şifreleme anahtarını parmak izine bağlamıyor. |
| `flutter_secure_storage` | Biyometrik modu cihaz PIN'ini de kabul edebiliyor. Bize yalnızca güçlü biyometriye bağlı, yeni parmak izinde geçersiz olan bir anahtar gerekiyor. |
| `zxcvbn` | Dart 3 ile uyumlu değil. |

### Geliştirme ortamı

| Araç | Neden gerekli |
|---|---|
| Flutter ve Android SDK | Derlemek ve çalıştırmak için. |
| Git Bash (`C:\Program Files\Git\bin` PATH'te) ve GNU Make (`winget install ezwinports.make`) | libsodium'un Android derlemesi için. |
| Visual Studio, "Desktop development with C++" | `flutter test` libsodium'u Windows için de derliyor. |
| bundletool, actionlint | AAB'den APK üretmek, iş akışlarını denetlemek. |
| Windows SDK (MakeAppx, SignTool) ve Inno Setup 6 (`winget install JRSoftware.InnoSetup`) | Windows'un MSIX paketini ve kurucusunu üretmek ([`windows-paketle.ps1`](scripts/windows-paketle.ps1)). |

Proje klasörünün yolu kısa olmalı (2026-12-20'den beri `D:\Projeler\KeyKey`, önceden `C:\KeyKey`): yol uzun olduğunda libsodium'un derlemesi ikinci seferde `PathExistsException` veriyor.

## Mimari

```text
KeyKey/
├── android/                Android projesi ve Kotlin kodu
├── windows/                Windows projesi: C++ kodu (runner/), MSIX ve kurucu (packaging/)
├── lib/
│   ├── main.dart           Uygulamanın, doldurma ve passkey pencerelerinin giriş noktaları
│   ├── app/                Uygulama kabuğu: yönlendirme, tema, ortak bileşenler
│   ├── core/               crypto, storage, vault, backup, network, platform
│   ├── features/           onboarding, lock, vault, generator, authenticator,
│   │                       autofill, passkey, backup, sync, settings
│   └── l10n/               Türkçe ve İngilizce metinler
├── pigeons/                Dart-Kotlin ve Dart-C++ köprü tanımları
├── test/                   Birim ve widget testleri
├── integration_test/       Emülatörde ve Windows'ta çalışan uçtan uca testler
├── fastlane/               Google Play mağaza metinleri ve görselleri
├── resources/              Proje kodu dışındaki her şey
│   ├── yol-haritasi.md     Bu belge
│   ├── CHANGELOG.md        Değişiklik günlüğü
│   ├── docs/               Güvenlik tasarımı, kılavuz, yayın ve denetim belgeleri
│   ├── google-play/        Play Console'a girilenler ve test adımları
│   ├── google-cloud/       Google Cloud kurulumu (Drive senkronunun OAuth istemcileri)
│   ├── microsoft-store/    Microsoft Store sayfası, Partner Center formları
│   ├── planlar/            Fazların uygulama planları
│   ├── site/               KeyKey sitesi, gizlilik bildirimi ve kullanım koşulları
│   ├── design/             Logo ve kılavuz görselleri
│   ├── assets/             Uygulamaya giren veri dosyaları ve kaynakları
│   ├── test-apps/          Doldurma ve saldırı denemeleri için örnek uygulamalar
│   └── scripts/            Yardımcı betikler (cihaz/: ui.sh, it.sh, kur-kasa.sh)
└── .github/                Issue ve PR şablonları, iş akışları
```

**Dosya düzeni kuralı:** Proje kodu dışındaki her şey `resources/` altında durur. Kökte yalnızca orada olması gerekenler kalır: `README.md`, `CLAUDE.md`, `LICENSE`, `.gitignore`, `.gitattributes`, `pubspec.yaml`, `pubspec.lock`, `analysis_options.yaml`, `l10n.yaml`, Flutter'ın `.metadata` dosyası, `fastlane/` (Play araçları orada arar), `windows/` (Flutter orada arar) ve `.github/`.

**Katman kuralları:**

- Her özellik kendi klasöründe `presentation` (ekranlar), `application` (durum ve iş akışı) ve `data` (depolama) olarak ayrılır.
- Ekranlar veritabanına ve kriptoya doğrudan erişemez; yalnızca `application` katmanıyla konuşur.
- `core/crypto` Flutter'a bağımlı olamaz. Anahtarlar bu katmandan ham bayt olarak çıkmaz.

## Güvenlik özeti

Ayrıntılı belge: [güvenlik tasarımı](docs/guvenlik-tasarimi.md).

| Senaryo | KeyKey korur mu? | Nasıl |
|---|---|---|
| Telefon kilitli hâlde çalındı veya kayboldu | Evet | Kasa diskte şifreli, anahtar ana paroladan türetiliyor ve diskte durmuyor. |
| Yedek ya da senkron dosyası başkasının eline geçti | Parola güçlüyse evet | Argon2id deneme yanılmayı çok yavaşlatır; zayıf parola yine de kırılabilir. |
| Başka bir uygulama kasayı okumaya çalışıyor | Evet | Android uygulama yalıtımı ve kasa şifrelemesi. |
| Sahte uygulama veya site parolayı istiyor | Büyük ölçüde | Uygulama imzası ve alan adı eşleştirmesi, doldurmadan önce kullanıcı onayı. |
| Ekran görüntüsü ve ekran kaydı | Evet | Android'de `FLAG_SECURE`, Windows'ta `WDA_EXCLUDEFROMCAPTURE`. |
| Başka bir uygulama panoyu okuyor | Kısmen | Pano 30 saniye sonra temizlenir ve hassas olarak işaretlenir; kopyalama anında aktif bir klavye yine görebilir. |
| Bindirme izni olan uygulama istenmeyen dokunuş yaptırıyor | Evet | Android 12+ bindirmeler gizlenir; Android 11'de örtülü dokunuş düşürülür. |
| Erişilebilirlik izni olan zararlı uygulama ekranı okuyor | Android 14+ evet, 11-13 **hayır** | Android 14+ pencere hassas işaretli. |
| Kötü niyetli klavye | **Hayır** | Yazılan her şeyi görür. |
| Telefon root'lu ya da zararlı yazılım bulaşmış, kasa açık | **Hayır** | Kasa açıkken anahtar bellekte durur. |
| Windows'ta aynı kullanıcıyla çalışan program | Kasa kilitliyse evet, açıksa **hayır** | Windows'ta uygulama yalıtımı yok; dosya şifreli, ama açık kasa ve yazılan parola okunabilir. |
| Ana parola ve kurtarma anahtarı birlikte kayboldu | **Hayır** | Veri geri getirilemez; arka kapı yok. |

```text
Ana parola ── Argon2id ──► Parola anahtarı ─┐
Kurtarma anahtarı (rastgele 256 bit) ───────┼─ sarar ─► Kasa anahtarı (rastgele 256 bit)
Parmak izi ── Android Keystore anahtarı ────┘                     │
                                                             HKDF-SHA256
                                                    ┌─────────────┴─────────────┐
                                             Kayıt anahtarı               2FA anahtarı
```

**Bilinen ödünler:** parola ve 2FA aynı uygulamada; Dart bellekten silmeyi garanti edemiyor; bağımsız bir denetim yapılmadı; yedek yoksa telefon kaybı veri kaybıdır.

## Çalışma düzeni

### Akış

1. **Faz başlar.** `main`'den `faz/<numara>-<kısa-ad>` dalı açılır. Fazın milestone'u ve görev issue'ları açılır.
2. **Geliştirme.** Her iş bir issue'ya bağlıdır. Commit'ler küçük ve tek amaçlıdır.
3. **Doğrulama.** Kontroller temiz, CI yeşil, emülatörlerde ve gerektiğinde telefonda denendi.
4. **PR.** Fazın kodu bitip denenince `main`'e PR açılır, başlık `Faz <numara>: <konu>`. Mağaza adımları (Play'in herkese açılması gibi) PR'ı bekletmez; faz issue'su ve milestone'u o adımlar bitene kadar açık kalır. (2026-12-05'e kadar PR'lar fazın tamamen bitmesini, Faz 1-3'ünkiler Play'in herkese açılmasını bekliyordu; `main` kullanıcıların elindeki sürümün üç sürüm gerisinde kaldığı için proje sahibinin onayıyla değişti.)
5. **Birleştirme.** PR merge commit ile birleşir, squash kullanılmaz; faz dalı `main` ile bağını korur.
6. **Dal kalır.** Biten fazın dalı silinmez; `faz/**` dallarının silinmesi kuralla engellidir.
7. **Faz kapanır.** Bu belge güncellenir, milestone kapanır, faz sonu temizliği yapılır (`CLAUDE.md`).

Kökteki `CLAUDE.md`, Claude Code'un her oturumda okuduğu kısa kural listesidir. Durum bilgisi içermez; plan ve durumun tek kaynağı bu belgedir.

### İnceleme ve alt ajanlar

Hangi işin hangi modele ve araca gideceği proje sahibinin genel Claude Code kurallarında (`~/.claude/CLAUDE.md`) yazılıdır; bu proje onlara uyar. Bu belgede "taze bir alt ajanla son inceleme" denince:

- Alt ajanın modeli her zaman açıkça verilir; boş bırakılırsa ana modeli devralır.
- Güvenliğe dokunan kısımlar (kripto, kilit, anahtar saklama, senkron, yedek, otomatik doldurma, passkey, kimlik doğrulama) Opus ile, orta eforla incelenir.
- Geri kalanı (arayüz, belge, altyapı) Sonnet ile incelenir. Bir dal ikisini de içeriyorsa güvenlik kısmı ayrı bir ajana verilir.
- Bulguları ana sohbet kodda doğrular, düzeltmeleri o commit'ler.

### Commit mesajları

Biçim: `<tür>(<alan>): <kısa açıklama>`. Alan isteğe bağlıdır.

| Tür | Ne zaman | Örnek |
|---|---|---|
| `özellik` | Yeni bir yetenek | `özellik(kasa): parola üretici eklendi` |
| `düzeltme` | Hata düzeltmesi | `düzeltme(2fa): geri sayım sıfırlanması düzeltildi` |
| `güvenlik` | Güvenliği iyileştiren değişiklik | `güvenlik(android): ekran görüntüsü engellendi` |
| `test` | Yalnızca test | `test(kripto): bozuk veri testleri eklendi` |
| `belge` | Yalnızca belge | `belge: yol haritası güncellendi` |
| `altyapı` | Derleme, CI, araçlar | `altyapı: CI'a biçim kontrolü eklendi` |
| `düzenleme` | Davranışı değiştirmeyen kod düzenlemesi | `düzenleme(kasa): depo sınıfı ayrıldı` |

### Issue ve etiketler

- Her fazın bir milestone'u vardır; görevler issue olarak açılır.
- **Tür etiketleri:** `görev`, `özellik`, `hata`, `belge`, `güvenlik`, `faz-takibi`.
- **Alan etiketleri:** `alan: altyapı`, `alan: android`, `alan: arayüz`, `alan: kripto`, `alan: kasa`, `alan: 2fa`, `alan: otomatik-doldurma`, `alan: yedekleme`.
- **Öncelik etiketleri:** `öncelik: yüksek`, `öncelik: orta`, `öncelik: düşük`.
- PR açıklamasında `Closes #12` yazılır; bu anahtar kelime İngilizce kalmalı.

### Test düzeni

| Emülatör | Android | Neden önemli |
|---|---|---|
| `KeyKey_API_30` | 11 | Desteklenen en eski sürüm. |
| `KeyKey_API_34` | 14 | Credential Manager ve passkey'in geldiği sürüm. |
| `KeyKey_API_36` | 16 | Ana geliştirme cihazı. |
| `Medium_Phone_API_37.0` | 17 | En yeni sürüm. |

Emülatör testleri `flutter test integration_test -d <emülatör>` ile çalışır. Parmak izi, pano, kamera, otomatik yedek ve dokunma korsanlığı testleri `resources/scripts/` altındaki `*-device-test.sh` betikleriyle; hepsi birden [`all-device-tests.sh`](scripts/all-device-tests.sh) ile. Tek tek entegrasyon testi dosyaları ve deneme kasası için [`cihaz/`](scripts/cihaz/) altındaki `it.sh`, `kur-kasa.sh` ve `ui.sh` kullanılır. Emülatörlerde gerçek güvenlik donanımı yok; güvenliğe dokunan işler gerçek bir telefonda da denenir.

**Her fazın ortak bitiş koşulları:** `dart format`, `flutter analyze` ve `flutter test` temiz; CI yeşil; emülatörlerde denendi; bu belge güncel; kayıtlarda gizli bilgi yok.

## Fazlar

### Faz 1 — Google Play

**Amaç:** KeyKey'i Google Play'de yayımlamak. Takip: Faz 1 milestone'u.

- [x] Bütün uygulamaları görme izni (`QUERY_ALL_PACKAGES`) kaldırıldı; Play bu izni parola yöneticilerine vermiyor
- [x] Yayın zinciri: imzasız AAB, yükleme anahtarıyla imza, imza ve APK denetimi, taslak sürüm; tek kullanımlık anahtarla yayın provası ([yayın](docs/yayin.md))
- [x] Gizlilik bildirimi ve kullanım koşulları GitHub Pages'te
- [x] Play Console'a girilecek metinler ve form cevapları ([`google-play/`](google-play/))
- [x] İngilizce mağaza ekran görüntüleri; iki dilin görüntüleri de güncel arayüzden
- [x] Yükleme anahtarı (proje sahibi, [`yukleme-anahtari-olustur.sh`](scripts/yukleme-anahtari-olustur.sh))
- [x] `v1.13.0` etiketi, dağıtım onayı, taslakta AAB
- [x] Play Console: kişisel geliştirici hesabı, uygulama, Play App Signing, formlar, iç test (proje sahibi, 2026-12-01; 1.13.0 iç testte, telefona Play'den kuruldu)
- [x] Play'e API ile otomatik yükleme (anahtarsız, WIF): varsayılan `internal` kanalına yükle, telefonda dene, aynı etikette `play-yukselt.yml` ile üretime yükselt. Dağıtım %20 ile başlar. %100'e yalnızca proje sahibi isterse geç ([api-yukleme](google-play/api-yukleme.md))
- [x] Workload Identity havuzu ve sağlayıcısı (Cloud Shell bloğu), Play izinleri ve `yayin` ortamındaki `KEYKEY_PLAY_WIF_PROVIDER`/`KEYKEY_PLAY_SERVICE_ACCOUNT` (proje sahibi, [api-yukleme](google-play/api-yukleme.md))
- [x] Kapalı test: 12 test kullanıcısı, kesintisiz 14 gün (proje sahibi; 2026-12-08 → 2026-12-22)
- [x] Üretime erişim başvurusu (proje sahibi, 2026-12-22; [yanıtlar](google-play/uretim-basvurusu.md))
- [x] Google'ın onayı ve üretim yayını (2026-12-24, `1.26.0`; Google ilk yayında kademeye izin vermediği için kademesiz)
- [x] Play'den güncellenen 1.26.0 proje sahibinin telefonunda: var olan kasa açılıyor, doldurma ve passkey çalışıyor (2026-12-24, proje sahibi bildirdi). Emülatörde Play'e giden AAB deneme imzasıyla kuruldu, Play'den değil.

**Bitti sayılması için:** KeyKey Play'de herkese açık; Play'den kurulan uygulama emülatörde ve proje sahibinin telefonunda kasa kuruyor, dolduruyor ve passkey oluşturuyor.

### Faz 2 — Google Drive senkronu

Kasanın şifreli kopyasının kullanıcının Google Drive'ında, uygulamanın kendi klasöründe tutulması. Kullanıcı yalnızca Google hesabını seçer; sunucu adresi ya da uygulama parolası sorulmaz. Google'ın kendi giriş ekranı kullanılır. Drive yalnızca şifreli dosyayı görür. Takip: #8. Tasarım: [Google Drive senkronu](docs/google-drive.md); plan: [`planlar/`](planlar/2026-11-29-faz-2-google-drive.md); Google Cloud kurulumu: [`google-cloud/oauth.md`](google-cloud/oauth.md).

- [x] Tasarım ve plan
- [x] Google Cloud: proje, izin ekranı, geliştirme, yükleme anahtarı ve masaüstü deneme istemcileri (proje sahibi)
- [x] Doğrulama denemesi (emülatörde Google hesabı, proje sahibi)
- [x] Yetkilendirme köprüsü, Drive istemcisi, ekranlar
- [x] Cihazda ve gerçek Drive ile deneme: Android 17, 16 ve 11 emülatörlerinde senkrondan kurma, iki yönde eşitleme, silme, parola değişikliği, izni kaldırıp yeniden bağlanma; bellek ve günlük taraması
- [x] Taze bir alt ajanla bütün dalın son incelemesi ve bulguların düzeltilmesi
- [x] `play-services-auth` kapalı kaynak: GPL-3.0'a [ek izin](LISANS-EK-IZNI.md) (proje sahibinin kararı)
- [x] Play imza anahtarının istemcisi (proje sahibi, Play Console açılınca) ve Play'den kurulan sürümle telefonda deneme (2026-12-01: Play'in imzaladığı 1.15.0 iç testten telefona kuruldu, Google Drive'a bağlandı; Windows aynı hesaptan "Senkrondan kur" ile katıldı, ekleme ve silme iki yönde geçti)

**Bitti sayılması için:** Play'den kurulan 1.14.0 iki cihazda Google Drive üzerinden eşitleniyor.

### Faz 3 — Windows sürümü

Telefondaki kasanın bilgisayarda da açılması ve iki yönlü eşitlenmesi (Faz 2'nin senkronuyla). Kasa, kayıtlar ve 2FA; otomatik doldurma yok. Windows Hello ile açma, korumalı pano, ekran görüntüsü engeli, geniş pencere düzeni. Sürüm 1.15.0. Tasarım: [Windows sürümü](docs/windows.md); plan: [`planlar/2026-11-30-faz-3-windows.md`](planlar/2026-11-30-faz-3-windows.md); takip: #9.

- [x] Windows projesi, platform yetenekleri, C++ köprüleri, içe aktarma kriptosu, dosyalar
- [x] Windows Hello, korunan pano, ekran koruması, oturum ve uyku kilidi, tek örnek
- [x] Masaüstü Google Drive yetkilendirmesi ve cihaza özel şifreli sırlar (şema 3)
- [x] Geniş pencere düzeni, klavye kısayolları, panodan QR
- [x] MSIX, kurucu, yayın denetimi ve CI'da Windows işi
- [x] Güvenlik tasarımı, gizlilik bildirimi, kullanım koşulları 6, Store metinleri
- [x] Android ve Windows arasında gerçek Drive denemesi, MSIX kurulum denemesi, Store ekran görüntüleri, son inceleme, Ekran Okuyucusu denetimi (2026-12-01)
- [x] Partner Center hesabı ve Store'a gönderme (proje sahibi): 2026-12-01'de gönderildi, sertifikadan geçti, 2026-12-03'ten beri [Store'da yayında](https://apps.microsoft.com/detail/9N6RL9152D21) (Store kimliği `9N6RL9152D21`)
- [x] 2026-12-04: Store'daki 1.15.0 Google Drive'a bağlanamıyordu (GitHub sırlarının başında görünmez BOM); 1.15.1 düzeltiyor, zincir artık sırları denetliyor; 1.15.1 aynı gün Store'a gönderildi, sertifikada
- [x] Store'dan kurulan sürüm ile proje sahibinin telefonu arasında Drive denemesi (2026-12-08, proje sahibi)

### Faz 4 — Yeni tasarım

Arayüzün görünüşünün ve kullanımının baştan tasarlanması: ana sayfa, tek bir Kasa sekmesi, yüzen cam hap menü, renkli kayıtlar, Figtree yazı tipi. Sürüm 1.16.0. Tasarım: [Yeni tasarım](docs/yeni-tasarim.md); çizimler: [`design/yeni-tasarim/`](design/yeni-tasarim/); takip: #14. Faz 1-3'ün PR'ları o sırada Play'in herkese açılmasını beklediği için dal `main`'den değil `faz/3-windows`'tan açıldı; dört faz 2026-12-05'te 1 → 2 → 3 → 4 sırasıyla birleşti.

- [x] Yön seçimi ve çizimler (2026-12-04: A yönü; proje sahibinin şartları: yüzen hap menü, ekranların üstünde çip sırası yok, menüde ad yok ve "+" menünün içinde, kilit ekranının üstü boş değil)
- [x] Tasarım belgesinin onayı (proje sahibi, 2026-12-04)
- [x] Plan ([`planlar/2026-12-04-faz-4-yeni-tasarim.md`](planlar/2026-12-04-faz-4-yeni-tasarim.md); proje sahibinin isteğiyle uygulama alt ajansız, ana oturumda)
- [x] Görsel dil: renkler, yazı tipi, ortak bileşenler
- [x] Kabuk ve gezinme: dört sekme, cam hap menü, + paneli, geniş pencere
- [x] Ana sayfa, son kullanılanlar, kasa sağlığı, arama
- [x] Bütün ekranların yeni görünüme geçmesi
- [x] Testler; emülatörde uçtan uca testlerin tamamı ve görsel tur (2026-12-05)
- [x] Taze bir alt ajanla son inceleme (2026-12-05; ardından bütün projenin incelemesi: simgeli kayıtlar için senkron ve yedek dosya sürümleri, senkron sırasında eski kopyanın yazılması düzeltildi)
- [x] Proje sahibinin gece listesi (2026-12-05): kayıtta uygulamanın sitesi ve simgesi, doldurmada klavye titremesi, Windows görünümü ([`docs/windows-gorunumu.md`](docs/windows-gorunumu.md)), masaüstünde uygulama logoları
- [x] Mağaza ve kılavuz görselleri, belgeler
- [x] Proje sahibinin telefonunda deneme ve 1.16.0 yayını (2026-12-05: Play kapalı testte, Microsoft Store'da yayında)

**Bitti sayılması için:** 1.16.0 Play'in test kanalında ve Microsoft Store'da; her ekran yeni görünümde; bugünkü bütün özelliklere ulaşılıyor; kontroller ve CI yeşil.

### Faz 5 — Senkronu durdurma ve ayarlar

Proje sahibinin 2026-12-05'te istediği üç iş. Sürüm 1.17.0. Tasarım: [Senkronu öteki cihazlarda durdurmak](docs/senkron-durdurma.md) (ayarlar düzeni de orada); takip: #20.

- [x] Windows'ta metinli düğmeler (+ Yeni, koşulları onaylama, Parolayı kopyala, Kullanıcı adı) simge düğmeleriyle aynı boyda (masaüstünün sıkı yoğunluğu 32'yi 24'e düşürüyordu)
- [x] Tasarım ve onay (A yaklaşımı: şifreli dur notu; uzaktan silme sorusu; ayarlar düzeni)
- [x] Plan ([`2026-12-05-faz-5-senkron-durdurma.md`](planlar/2026-12-05-faz-5-senkron-durdurma.md))
- [x] Taşıyıcıların `keykey-` önekli dosyaları görmesi; dur notu, tazelik denetimi
- [x] Kaldır ve Bütün cihazlarda kapat (verileri koru / sil)
- [x] Duran cihaz: durma bilgisi, kasanın silinmesi
- [x] Ayarlar ekranının yeni bölümleri
- [x] Belgeler (güvenlik tasarımı, senkron, Google Drive, kılavuz), testler, son inceleme
- [x] Telefon ve Windows arasında Drive ile deneme (proje sahibi, 2026-12-06): Kaldır (koru), Kaldır (sil), Bütün cihazlarda kapat (koru), her birinden sonra yeniden açma
- [x] 1.17.0 yayını: GitHub ve Play kapalı test (2026-12-06); Microsoft Store'a gönderildi, Store 2026-12-07'de bekletmeye alındı

**Bitti sayılması için:** Kaldırılan ya da "hepsini kapat"la durdurulan cihaz bir sonraki eşitlemede kapanıyor, "sil" seçildiyse kasası siliniyor; eski not geri konunca hiçbir cihazın kasası silinmiyor, hedeflenen cihaz durmuyor; ayarlar yeni düzende; kontroller ve CI yeşil.

### Faz 6 — Otomatik doldurma isabeti

Proje sahibinin 2026-12-06'da bulduğu iki sorun: TikTok mesajlarında "KeyKey ile doldur" çıkıyor; Instagram'da yanıt yazarken klavye şeridinde boş bir öneri çıkıyor ve şerit kullanılamıyor. Sürüm 1.18.0 (yayımlanmamış 1.17.1 düzeltmeleriyle birlikte). Tasarım: [Otomatik doldurma isabeti](docs/doldurma-isabeti.md); takip: #25.

- [x] Tasarım ve onay (A yaklaşımı: kesin "hayır" işaretleri, tek başına duran kutuda güçlü kanıt, kelime sınırı, "Bu uygulamada önerme")
- [x] Proje sahibinin telefonunda tanı (2026-12-06: TikTok'ta "adlı kullanıcıya mesaj gönder" kutusu kullanıcı adı sanılıyor; boş şerit yeniden üretilemedi; HoYoLAB hâlâ alan bildirmiyor)
- [x] Plan ([2026-12-06](planlar/2026-12-06-faz-6-doldurma-isabeti.md))
- [x] Sınıflandırma: kesin "hayır" işaretleri, güçlü kanıt, kelime sınırı, olumsuz sözcükler
- [x] "Bu uygulamada önerme": uzun basma penceresi, doldurma penceresi, Ayarlar listesi
- [x] Belgeler (güvenlik tasarımı, kılavuz, değişiklik günlüğü), testler; sürüm `1.18.0+26`
- [x] Taze bir alt ajanla son inceleme ve bulguların düzeltilmesi (2026-12-06; inputType vermeyen eski giriş formları, birleşik kelimedeki olumsuz sözcük, Chrome'un görsel kabul işareti)
- [x] Emülatörde deneme (Android 17 ve 11, Chrome: mesaj ve yorum kutularında öneri yok, giriş formlarında var; uzun basma, doldurma penceresi, Ayarlar listesi; engellenen ekranda öneri o ekrandan çıkınca kayboluyor, bildirim bunu söylüyor)
- [x] Proje sahibinin telefonunda deneme (2026-12-06, Samsung klavyesi: TikTok ve Instagram kutularında öneri yok, banka ve Instagram girişinde var; uzun basma, doldurma penceresi, geri açma)
- [x] Bakım (`bakim/eksikler`, 2026-12-07, Store'u beklerken): `go_router` 18.1.5, Kotlin 2.5.0, Gradle 9.9.3, `androidx.biometric` 1.4.0 (`compileSdk` 36.1); son incelemenin ertelenen üç küçük bulgusu (büyük harfli yazıda noktasız ı, uzun basma penceresinde tarayıcı, engellenemeyince açık kalan pencere). `very_good_analysis` 11.1.0 Flutter 3.50'yi bekliyor.
- [x] 1.18.0 yayını: GitHub (2026-12-07; Store artık beklenmiyor)
- [x] Play kapalı testte: sonraki sürümlerle birlikte (1.24.1, 2026-12-20)

**Bitti sayılması için:** TikTok ve Instagram'ın mesaj, yorum ve yanıt kutularında öneri çıkmıyor, klavye şeridi serbest; bugünkü giriş formu testleri geçiyor; gerçek giriş ekranlarında öneri çıkıyor; engellenen uygulamada KeyKey hiç yanıt vermiyor ve Ayarlar'dan geri açılıyor; kontroller ve CI yeşil.

### Faz 7 — Windows'ta tarayıcı doldurma

Proje sahibi bilgisayarda KeyKey'i doldurma olmadığı için kullanamıyor (2026-12-07). Aynı gün kararlar: Windows'ta süreçler GitHub'daki kurulum dosyasıyla yürür, Microsoft Store şimdilik bekletilir (hesap ve sayfa durur, yeni sürüm gönderilmez); sitede Store'un yanında kurulum dosyasının bağlantısı var. Kurulum dosyasıyla güncelleme 1.18.0'a kadar elle (yeni kurucu eskisinin üstüne kurar, kasa yerinde kalır); 1.19.0'dan itibaren uygulamanın içinden. Takip: #36.

- [x] Tasarım ve onay ([masaüstü doldurma](docs/masaustu-doldurma.md), 2026-12-07): genel kısayol şimdi (A yolu), Zen eklentisi sonraki faz; uygulama içi güncelleme; kısayolla açılan kilitten sonra 2 dakika (proje sahibinin kararı)
- [x] Plan ([2026-12-07](planlar/2026-12-07-faz-7-masaustu-doldurma.md))
- [x] Kısayol, hedef pencere ve yazma (C++, `SendInput`, yönetici penceresi denetimi); gerçek kısayolla Windows entegrasyon testi
- [x] Seçim ekranı: öneri sıralaması, son seçim, Alt+U/P/K, 2 dakika
- [x] Bildirim alanı, X'in gizlemesi, Windows açılınca başlat; Ayarlar → Otomatik doldurma (Windows)
- [x] Güncelleme denetimi, indirme ve doğrulama, kurucuyu başlatıp yeniden açılma (bu bilgisayarda elle denendi)
- [x] Belgeler (güvenlik tasarımı, kılavuz, gizlilik, kullanım koşulları sürüm 7, değişiklik günlüğü); sürüm `1.19.0+27`
- [x] Taze bir alt ajanla son inceleme ve bulguların düzeltilmesi
- [x] Proje sahibinin bilgisayarında deneme (2026-12-07: Zen, Steam ve Discord'da kısayolla yazıyor; Discord'un pencere değişince kutuyu bırakması ve Steam'in UI Automation odağını klavyeye geçirmemesi düzeltildi)
- [x] Kutuyu göremeyen uygulamalar için ikinci basış ve kademeli girişte Enter'ın odaklı kutuya göre yazması ([plan](planlar/2026-12-07-ikinci-basis.md); Discord, Steam ve Zen'de denendi)
- [x] 1.19.0 yayını: GitHub (2026-12-08; ilk denemede GitHub'ın makinesi Android NDK'yı bozuk indirdi, iş yeniden çalıştırıldı)
- [x] Play kapalı testte: sonraki sürümlerle birlikte (1.24.1, 2026-12-20)

**Bitti sayılması için:** Zen'de, Steam'de ve Discord'da kısayolla giriş yapılabiliyor; yönetici penceresinde KeyKey yazmadığını söylüyor; X'ten sonra kısayol çalışıyor; kurulum dosyası sürümü bir sonraki sürümü uygulamanın içinden kuruyor; kontroller ve CI yeşil.

### Faz 8 — Zen eklentisi

Proje sahibi (2026-12-07): eklenti şimdilik yalnızca Zen için, Chrome sonra; öneriler kısayolsuz, kutunun altında çıksın; bilgisayarda sürekli Windows Hello istenmesin. Tasarım: [tarayıcı eklentisi](docs/tarayici-eklentisi.md); plan: [2026-12-08](planlar/2026-12-08-faz-8-zen-eklentisi.md). Takip: #38.

- [x] Tasarım ve plan (2026-12-07, proje sahibi uyurken; kararlar gerekçeleriyle belgede)
- [x] Bilgisayarda kilit: bilgisayar 15 dakika boşta kalınca (ayarlanabilir)
- [x] Kilit varsayılanı yeniden "KeyKey gizlenince" (proje sahibi, 2026-12-08: Hello yalnızca pencere açılınca ya da kısayolda); iki kilit ayarına açıklayıcı (i) (`bakim/kilit-varsayilani`)
- [x] Windows kilit hataları (proje sahibi, 2026-12-08): X ile tepsiye gizlemek kilitlemiyordu (Flutter `SW_HIDE`'ı `hidden` bildirmiyor), "gizlenince" kipinde Hello kullanırken soruluyordu; kendiliğinden kilitte Hello artık ekrana çıkmıyor (`bakim/kilit-varsayilani`, `bakim/hello-istegi`; 1.21.1)
- [x] Yerel köprü (`keykey-tarayici.exe`) ve boru sunucusu; Windows entegrasyon testi
- [x] Dart köprüsü: öneri, doldurma, seçim penceresi, kısayolda eklenti
- [x] Eklenti: öneri listesi, doldurma, köken denetimi
- [x] Ayarlar, kurulum, belgeler; uçtan uca deneme geçici profilli gerçek Zen'de (2026-12-08: bağlantı, öneri, köken reddi, doldurma)
- [x] Son inceleme (2026-12-08; bulgular düzeltildi: liste çerçevesi gölge kökte ve üst katmanda, tıklama tuzağı, ok tuşları, imza)
- [x] Eklentinin Mozilla imzası (proje sahibinin hesabı; yayın zinciri imzalatıyor)
- [x] Bağlanmama hatası: bildirim alanı ile boru iletilerinin kimliği çakışıyordu (`window_messages.h`; 1.21.2)
- [x] Kilitliyken: pencere açmadan yalnızca Hello, Hello her zaman önde (1.21.3, 1.22.0'a girdi)
- [x] Proje sahibinin kararı (2026-12-08, bedelleri anlatıldıktan sonra "İkisi de"): kilitliyken o sitedeki kayıtlar (DPAPI ile şifreli site listesi, seçince Hello) ve "Bilgisayar kilitlenince" kilidi; bağımsız gözden geçirme bulguları düzeltildi (1.22.0)
- [x] Kurucu güncellemeyi tanır: "1.21.2 → 1.22.0", Güncelle, açık KeyKey'i kendisi kapatır (proje sahibi; 1.22.0)
- [x] Proje sahibinin bilgisayarında deneme (2026-12-08: bağlantı, kilitliyken liste, Hello, kurucuyla güncelleme)

**Bitti sayılması için:** Zen'de giriş kutusuna tıklayınca sitenin kayıtları kutunun altında çıkıyor ve tıklayınca doluyor; sahte sitede kayıt adı görünmüyor; eklenti yokken kısayol Faz 7'deki gibi çalışıyor; bilgisayarda kullanırken Windows Hello tekrar tekrar sorulmuyor; kontroller ve CI yeşil.

### Faz 9 — Tarayıcıda şifre kaydetme

Proje sahibi (2026-12-11): "tarayıcıdan bir şifre giriyorsam kaydetmiyor, sadece doldurmayı soruyor"; aynı gün "eklenti kendini güncellemiyor". Sorunun yeri için şeridi seçti ("Şerit olsun"). Tasarım: [şifre kaydetme](docs/sifre-kaydetme.md); plan: [2026-12-11](planlar/2026-12-11-faz-9-sifre-kaydetme.md). Takip: #47. Yalnızca GitHub'daki kurucu sürümünü etkiler (Store paketinde Zen köprüsü yok, Android değişmedi): Store'a ve Play'e gönderim gerekmez.

- [x] Tasarım, plan ve proje sahibinin onayı (2026-12-11)
- [x] Eklenti: gönderimi yakalama (giriş, kayıt, şifre değiştirme, kademeli giriş), sekmedeki öneri, sağ üstte şerit
- [x] KeyKey: karar (yeni, güncelle, aynı, kilitli), kaydetme, Hello, "Bu sitede sorma" (DPAPI), "Düzenle" penceresi
- [x] Ayarlar: "Yeni şifreleri kaydetmeyi öner", "Sorulmayacak siteler", eski eklenti uyarısı
- [x] Eklentinin kendini güncellemesi (`update_url`, yayında `updates.json`)
- [x] Uçtan uca deneme geçici profilli gerçek Zen'de (kurulu KeyKey kapalıyken) (2026-12-12)
- [x] Son inceleme; bulgular düzeltildi (PR #48, 2026-12-12)
- [x] Yayın: `1.23.0` GitHub'da (2026-12-12)
- [x] Proje sahibinin bilgisayarında deneme: gerçek sitelerde kaydet, güncelle, sorma; 1.23.0 eklentisini bir kez elle kurma, sonraki sürümde kendiliğinden güncelleme

**Bitti sayılması için:** Zen'de yeni bir şifreyle giriş ya da kayıt sonrası şerit çıkıyor ve Kaydet kaydı ekliyor; aynı şifrede çıkmıyor; Güncelle yalnızca o sitenin aynı kullanıcı adlı kaydını değiştiriyor; "Bu sitede sorma" sonrası çıkmıyor; eklenti bir sonraki sürüme kendiliğinden geçiyor; kontroller ve CI yeşil.

### Bakım — Hareket, kilit ve denetim (2026-12-13)

- [x] Tepedeki sıcak ışık yavaşça salınır (14 sn'de bir tur, saniyede 20 kare; animasyon kapalı, ekran arkada, uygulama arka planda ya da ışık ekrandan çıkınca durur). Parmak iziyle açılışta kadran parolayla açılıştaki gibi döner. PR #57, birleşti.
- [x] Güvenlik ve başarım denetimi (Gemini taraması, iddialar kodda doğrulandı). Öncelikli düzeltmeler PR #58: kardeş alt alan adında sormadan doldurma kapandı (kaydın alt alan adında açık); Android'de çerçeve alan adı ve şemayla tanınır; 2FA saati ekran tazelemesine bağlı değil, çeyrek saniyede bir yenilenir (odak kaybında çalışır, arka planda durur); Windows'ta fare hareketi kilit zamanlayıcısını en çok saniyede bir kurar.
- [x] Başarım: büyük kasada listeler tembel kuruldu (arama sonuçları, klasör, favoriler, parola raporu, doldurma seçicisi; `SliverList.builder`).
- [x] Başarım: kilit açılışında kayıtların toplu şifre çözümü, JSON ve yedek kodlaması ana izolattan çıktı.
- [x] Başarım: tek kayıt değişince bütün kasanın yeniden indekslenmesi ve parola raporunun baştan hesaplanması azaltıldı; `AppShell`/`KasaScreen`/`VaultScreen` sağlayıcıları `select` ile izliyor.
- [x] Başarım: `Records(type)` indeksi (şema göçü, K1) alınmadı: `WITHOUT ROWID` tabloda ölçülen süre indeksle daha uzun (1000 kayıt: indekssiz 5,8 ms, indeksli 25,3 ms; 5000 kayıt: indekssiz 30,8 ms, indeksli 156 ms). İçe aktarma zaten tek işlemde.
- [x] Güvenlik (düşük): parmak izi açılırken kilitlenen kasa, iptal edilen kurulum, hata yolunda anahtar temizliği ve Windows panosunun yeniden denenmesi 1.24.2'de; kalanlar aşağıda "Bakım — Son kontrol" bölümünde.
- Bilerek kabul edilen: Windows boru köprüsü tarayıcıyı dosya adıyla tanır; aynı kullanıcının zararlı yazılımı tehdit modelinin dışında (güvenlik tasarımı, bilinen sınır 16).

### Bakım — Kullanıcı adı ve yeni bilgisayar (2026-12-20)

Proje sahibi bilgisayarı formatladı, projeyi `D:\Projeler\KeyKey`'e taşıdı, GitHub kullanıcı adını `aaudraa`'dan `audrq`'ya çevirdi. Eski site adresi (`aaudraa.github.io`) 404 veriyor; Windows'ta 1.19.0-1.24.0 uygulama içi güncellemesi yeni adresi tanımadığı için güncelleme görmüyor.

- [x] Geliştirme ortamı yeniden kuruldu ([geliştirme notları](docs/gelistirme-notlari.md), 2026-12-20); `flutter analyze` ve `flutter test` temiz.
- [x] Bütün adresler `audrq` oldu; kalıcı kimlikler (paket, eklenti, MSIX, veri klasörü) değişmedi. Sürüm `1.24.1+38`.
- [x] 1.24.1 yayını: GitHub ve Play kapalı test (2026-12-20). Play yüklemesi ilk denemede WIF koşulundaki eski depo adı yüzünden düştü; proje sahibi koşulu güncelledi ([api-yukleme](google-play/api-yukleme.md)), yeniden denemede geçti.
- [x] Proje sahibi: Play Console gizlilik ve web sitesi adresleri, Google Cloud izin ekranı ve yetkili alan adı, geliştirme istemcisinin yeni SHA-1'i (2026-12-20).
- [x] Proje sahibi: Microsoft Store'a 1.24.1 gönderimi, aynı gönderimde Properties'teki gizlilik, web sitesi ve destek adresleri (2026-12-20).
- [x] Format öncesi kaybolan yerel deneme betikleri (`it.sh`, `kur-kasa.sh`, `ui.sh`) `resources/scripts/cihaz/` altına [geliştirme notlarındaki](docs/gelistirme-notlari.md) açıklamalardan yeniden yazıldı.
- [ ] Proje sahibi: emülatörlere test Google hesabı.
- [ ] `xml` 7.2.0, Flutter'ın Dart 3.14'lü sürümünü bekliyor.

### Bakım — Son kontrol (2026-12-22)

Üretim başvurusu beklenirken bütün proje yeniden denetlendi: iki güvenlik denetimi (Opus 5.6), düzeltmeler Gemini 4 Neon ile. Yayını engelleyen bulgu yok.

- [x] Uygulamanın doğrulanmış sitesinde kardeş alt alan adı sormadan dolmuyor ([eşleştirme](docs/uygulama-site-eslestirme.md)); Zen eklentisi yalıtılmış (`sandbox`) çerçevede çalışmıyor.
- [x] Windows panosu meşgulse temizlik yeniden deneniyor; kilitlenen oturumda parmak izi yuvası yazılmıyor; hata ve iptal yollarında anahtar siliniyor.
- [x] Eski GitHub adı `aaudraa` organizasyon olarak geri alındı (proje sahibi): 1.19.0-1.24.0 güncellemeyi o adreste arıyor. Ad bırakılmaz, altında `KeyKey` adlı depo açılmaz.
- [x] Sekiz bağımlılık güncellemesi tek seferde; Dependabot küçük güncellemeleri artık tek PR'da topluyor.
- [x] İkinci tur: arayüz incelemesi (DeepSeek V4.1 Flash) ile veri kaybı ve yerel kod denetimi (Opus 5.6). Düzenlemenin senkronu ezmesi (dört kayıt türü), yükleme düşünce eski kalan liste, ekran kapanınca yarım kalan geri yükleme/katılma/içe aktarma, bozuk kayıt varken silinen eski yedekler kapandı.
- [x] 1.24.2 yayını: Play kapalı test ve GitHub (2026-12-22). Mozilla onayı beklenirken bağlantı koptuğu için eklenti taslağa girmedi; zincir artık imzalı dosyayı Mozilla'dan ayrıca alıyor, `eklenti-ekle.yml` taslağa sonradan ekliyor (PR #85).
- [x] Tanıtım sitesi yenilendi: kaydırınca açılan kasa kadranı ([plan](planlar/2026-12-22-site-kadran.md), PR #84).
- [ ] Proje sahibi: telefonda Chrome'da doldurma denemesi.
- [x] Microsoft Store'a son sürümün gönderimi (1.26.0, proje sahibi, 2026-12-24). Microsoft onayladı, sürüm herkese açık.
- [x] İçe aktarma artık önce 2FA sırasını, sonra işlemi alıyor; içe aktarma sürerken başka yoldan 2FA'ya dokunulunca ikisi birbirini beklemiyor.
- [x] İçe aktarmada alınmayan alanlar (Bitwarden parola geçmişi, bağlı özel alanlar) önizlemede söyleniyor.
- [x] Ayarlar: yazım tek işlem içinde ve kasa kimliği denetlenerek yapılıyor; açılışta ayar okunamazsa Ayarlar ve Senkron ekranları hata ve "Yeniden dene" gösteriyor.
- [x] Yalıtılmış çerçeve denetimi gerçek Zen'de tek sayfalık bir denemeyle doğrulandı (2026-12-23, geçici profilli gerçek Zen: yalıtılmış çerçevelerde köken (`origin`) "null" oluyor ve betik duruyor, normal çerçeveler çalışıyor).
- [x] Senkron istemcilerinde sıkıştırılmış yanıt istenmiyor (`Accept-Encoding: identity`) ve gelirse açılmadan reddediliyor; WebDAV gerçek bir sunucuyla (wsgidav) denendi, Google Drive yeni başlıkla gerçek serviste henüz denenmedi.
- Bilerek kabul edilen: Android 11'de yalnızca dokunulan noktayı örten pencere engellenir (güvenlik tasarımı, tapjacking satırları); kısmi örtmeyi de engellemek yüzen pencereler açıkken KeyKey'i kullanılmaz yapardı.

### Bakım — Firefox'ta eklenti (2026-12-22)

Proje sahibi: "firefox extension da ekleyebilirdik". Zen eklentisi zaten Firefox tabanlı ve köprü `firefox.exe`'yi tanıyor; yalnızca deneme, metinler ve belgeler eksikti. Yalnızca GitHub'daki kurucu sürümünü etkiler (Store paketinde köprü yok, Android değişmedi): Store'a gönderim gerekmez. Sürüm `1.25.0`.

- [x] Uçtan uca deneme geçici profilli gerçek Firefox 162'de ve Zen'de, kurulu KeyKey açıkken (`KEYKEY_TEST_INSTANCE=1` ayrı boru açar): bağlantı, öneri, köken reddi, doldurma, kaydetme sorusu.
- [x] İki tarayıcı bağlıysa kısayol yalnızca öndekine sorar.
- [x] Metinler ve belgeler Zen ile Firefox'u birlikte anlatır.
- [x] Yayın: `1.25.0` GitHub'da, Mozilla imzalı eklentiyle; Play'de yalnızca iç testte, kapalı test 1.24.2'de kaldı (2026-12-22).
- [ ] Firefox'ta elle: Ctrl+Shift+L, kilitliyken öneriler, gerçek siteler, imzalı eklentiyi kurma.
- [x] Karar: eklenti Mozilla'nın mağazasında listelenen kanala geçiriliyor (aşağıda Bakım — Mozilla mağazası).

### Bakım — Adsız kart formları (2026-12-22)

Proje sahibi: "kart doldurma olmadı hiçbir zaman kart tarafında oto öneri sunmadı" (Migros Yemek). Kutularının adını bildirmeyen formlar dizilişten tanınıyor; düzeltme tek uygulamaya özel değil ([kart doldurma](docs/kart-doldurma.md)). Sürüm `1.25.1`, PR #88.

- [x] CVV parola sanılmıyor; isim, numara ve CVV iki soruyla tek seferde doluyor; elle "Otomatik doldur" menüyü kutunun yanında açıyor.
- [x] Telefonda (Android 13) deneme derlemesiyle Migros'un kart ekleme ekranı ve sepeti; emülatörde (API 37) adsız form ve elle istek.
- [x] 1.25.1 yayını: Play iç test ve kapalı test, GitHub (2026-12-22).
- [ ] Play'den gelen 1.25.1 ile telefonda bir kart doldurma.
- [x] Doldurma sırasında köprü çağrısı hata verirse pencere boş kalmıyor (`_fill`, kasa önceden kilitleniyor): hata yakalanıp istek iptal edilerek pencere kapatılıyor; doldurma, kart doldurma ve passkey'de geçerli.
- [ ] Sırada, yeni sohbette (proje sahibi): derinlemesine hata ayıklama ve repo düzeni.
- Sınır: kart formunu `RecyclerView` içine koyan uygulamalarda (Migros sepeti) öneri kendiliğinden çıkmıyor, yalnızca elle istekte.

### Bakım — Bekleyen işler (2026-12-23)

Proje sahibi (2026-12-23): bakım bölümlerinde işaretsiz kalan bütün işler bitirilsin. Sürüm `1.25.2`.

- [x] Büyük kasada listeler tembel kuruluyor (arama sonuçları, klasör, favoriler, parola raporu, doldurma seçicisi; `SliverList.builder`); tek kayıt değişince bütün kasa yeniden indekslenmiyor, parola raporu kayıt başına önbellekleniyor; `AppShell`/`KasaScreen`/`VaultScreen` sağlayıcıları `select` ile izliyor.
- [x] Kilit açılışında toplu şifre çözme (200 ve daha fazla kayıt) ve yedek kodlama ana izolattan çıktı. Bilgisayarda test derlemesinde 3000 girişle ölçülen en uzun arayüz takılması 361 ms'den 12 ms'ye indi (1000 girişte 122 → 10 ms); toplam yükleme süresi 391 ms'den 544 ms'ye çıktı. Telefonda ölçülmedi.
- [x] `Records(type)` indeksi alınmadı: `WITHOUT ROWID` tabloda ölçülen süre indeksle daha uzun (1000 kayıt: indekssiz 5,8 ms, indeksli 25,3 ms; 5000 kayıt: indekssiz 30,8 ms, indeksli 156 ms).
- [x] İçe aktarma önce 2FA sırasını, sonra işlemi alıyor; içe aktarma sürerken 2FA'ya dokunmak ikisini kilitlemiyor. Bitwarden parola geçmişi ve bağlı özel alanların alınmayacağı önizlemede yazıyor.
- [x] Ayarlar tek işlemde ve yalnızca kendi kasasına yazılıyor; açılışta okunamazsa Ayarlar ve Senkron ekranları hata ve "Yeniden dene" gösteriyor.
- [x] Senkron sıkıştırılmış yanıtı istemiyor ve açmadan reddediyor (`Accept-Encoding: identity`); WebDAV gerçek bir sunucuyla (wsgidav) denendi.
- [x] Yalıtılmış çerçeve denetimi geçici profilli gerçek Zen'de doğrulandı (2026-12-23): yalıtılmış çerçevelerde köken "null" oluyor ve betik duruyor, normal çerçeveler çalışıyor.
- [x] Doldurma, kart doldurma ve passkey'de köprü çağrısı hata verirse pencere boş kalmıyor, kapanıyor.
- [ ] Geliştirme aracındaki üç `domutils` uyarısı açık kalıyor: düzeltilmiş sürümle çalışan `web-ext` yayımı yok ([bağımlılıklar](docs/bagimliliklar.md)).
- [ ] Google Drive senkronu yeni başlıkla gerçek bir hesapta denenmedi.
- [x] 1.25.2 yayını: Play iç test ve kapalı test, GitHub (2026-12-23, PR #91). Emülatörde (API 36) on cihaz testi geçti; bağımsız güvenlik ve arayüz incelemelerinin bulguları aynı sürümde kapandı.

### Bakım — Mozilla mağazası (2026-12-23)

Eklenti 1.26.0'dan itibaren Mozilla'nın eklenti sitesinde (addons.mozilla.org) listelenen kanala geçti. Aynı sürüm numarası iki kanala birden gönderilmez, iki ayrı derleme yapılmaz; eklenti kimliği `keykey@aaudraa.github.io` aynı kalır. Yalnızca GitHub'daki kurucu sürümünü etkiler (Store paketinde köprü yok, Android değişmedi).

- [x] `extension/manifest.json`: `update_url` çıkarıldı; `data_collection_permissions.required` `authenticationInfo` ve `browsingActivity` oldu.
- [x] Mağaza meta verisi `resources/firefox-eklenti/magaza.json`: ad, özet, açıklama, `privacy-security`, iki dil, `GPL-3.0-only`, Mozilla inceleyicisi notları.
- [x] Yayın zinciri listelenen kanalda (`--channel listed`, `--amo-metadata`); `web-ext lint`'ten `--self-hosted` çıkarıldı. `updates.json` ve `keykey-zen-<sürüm>.xpi` eski kurulumlar (1.25.2 ve öncesi) için yayında kalır.
- [x] Eklenti testleri: manifestte `update_url` yok ve veri bildirimi iki tür; `magaza.json` zorunlu alanları, iki dili ve 250 karakter sınırı.
- [x] 1.26.0 Mozilla'ya gönderildi (2026-12-24, kısa ad `keykey-password-manager`).
- [x] Mozilla incelemesi haftalar sürebildiği için GitHub'daki 1.26.0 onay beklenmeden, 1.25.2'nin Mozilla imzalı eklentisi ve `updates.json`'ıyla yayımlandı (proje sahibinin kararı, 2026-12-24). 1.25.2 eklentisi 1.26.0 ile geçici profilli gerçek Firefox ve Zen'de denendi: bağlantı, öneri isteği, doldurma ve kaydetme isteği geçti; şeride tıklama denenmedi.
- [x] Mozilla 1.26.0'ı onayladı (2026-12-27). Eklenti mağazada herkese açık.
- [ ] 1.25.2 ve öncesi kurulumların 1.26.1 yayınıyla mağaza sürümüne geçirilmesi (`updates.json`, [yayın](docs/yayin.md)).
- [x] [Mağaza bağlantısı](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) siteye, uygulamaya, README'ye ve kurulum belgelerine eklendi.

### Bakım — Uçtan uca denetim ve ortak sürüm (2026-12-24)

Proje sahibi (2026-12-23): Windows, eklenti ve Android baştan sona incelensin, bulunan hatalar düzelsin, hepsi ortak `1.26.0` sürümüyle yayımlansın. PR #93; düzeltmelerin listesi [CHANGELOG](CHANGELOG.md)'da.

- [x] İki tur inceleme; son turda (güvenlik, Windows, Android ve yedek, eklenti ve yayın zinciri) yayını engelleyen bulgu çıkmadı, 1.26.0'la gelen iki hata aynı sürümde kapandı.
- [x] Son halde bütün testler; Android 16 emülatöründe cihaz testleri (Android 11 ve 17'dekiler son iki düzeltmeden önce); geçici profille gerçek Firefox ve Zen'de öneri ve doldurma.
- [x] Üstüne kurma: Windows'ta 1.25.2 → 1.26.0 (GitHub makinesi, boş kasa); Android'de Play'e giden AAB, kasası olan 1.25.2'nin üstüne (emülatör, deneme imzası).
- [x] Play: iç test, kapalı test ve ilk herkese açık yayın (kademesiz; Google ilk yayında kademeye izin vermiyor).
- [x] Play sayfası 2026-12-24 05:39'da açıldı (Türkiye, ABD ve Almanya'dan bakıldı); README ve sitede Play bağlantısı.
- [x] Play'den güncellenen sürümle telefonda deneme: kasa, doldurma ve passkey (2026-12-24, proje sahibi); #4 ve #6 kapandı.
- [x] Tepsiden açınca beyaz kalan pencere: sürücü sıfırlanınca çizimin geri gelmediği doğrulandı. 1.26.1'de KeyKey kendini yeniden başlatıyor (aşağıda).
- [ ] Denenmedi: gerçek tarayıcıda kaydetme şeridi, gerçek Windows Hello penceresi.

Sonraya bırakılanlar (yayını engellemiyor):

- [ ] Eklenti: kaydetme şeridinde yer değiştirme koruması yok (öneri listesinde var); sayfa listeyi ekran dışına alıp geri getirerek 300 ms korumasını atlatabiliyor. Etki yalnızca o sitenin kendi kaydı.
- [ ] Eklenti: 3 saniyeden geç gelen `offer` yanıtının anahtarı bırakılmıyor; şifre KeyKey'in belleğinde yaklaşık 2 dakika kalıyor.
- [x] Windows: `NudgeSurface` artık on denemeden sonra kare gelmeden asıl boyuta dönmüyor. Pencere gizlenince denemeyi bırakıyor (1.26.1).
- [ ] Windows: "Hemen" kilitte, yazma sürerken pencere açılıp yazma başarısız olursa hata iletisi kilitle birlikte kayboluyor.
- [ ] Türü bozulmuş ayar satırı senkron dosyasına giriyor; öteki cihazlar o dosyayı reddedebilir.
- [ ] Eksik geri yüklemeden sonra eski yedekler olağan kurala göre budanıyor; uyarı yalnızca seçilen dosyayı saklamayı söylüyor.
- [ ] Android: eşleşmeler internetten doğrulanırken "Kaydet" en çok 5 saniye göstergesiz kapalı kalıyor.

### Bakım — Beyaz pencere (2026-12-27)

[Plan](planlar/2026-12-27-beyaz-pencere.md) · [Deneme ve ölçümler](docs/gelistirme-notlari.md) · `4e46b75`.

- [x] Windows'ta sürücü sıfırlanınca çizim geri gelmezse KeyKey kendini yeniden başlatıyor. Kasa kilitli açılıyor.
- [x] Intel UHD'yi yeniden başlatarak denendi. 1.26.0'da çizim geri gelmedi, 1.26.1 kendini 11 saniyede yeniden başlattı.
- [x] Opus güvenlik incelemesinde kasa verisi sızıntısı, kilit atlatma ya da kasanın iki kez açılması bulunmadı. İkinci incelemeyi Gemini Neon yaptı. Bulgular kapatıldı.
- [ ] MSIX paketinde yeniden başlatmayı dene.
- [ ] Kasası olan kurulumda, kilit ekranında ve pencere gizliyken sürücüyü sıfırlayarak dene.
- [ ] 10 dakikada iki yeniden başlatma sınırını ve Windows iletisini dene.

### Bakım — Ortak 1.26.1 sürümü (2026-12-27)

- [x] Uygulama `1.26.1+44`, eklenti `1.26.1`. Android ve Windows'ta Hakkında bağlantıları KeyKey'in sitesine gidiyor. Windows'ta beyaz pencere düzeltmesi, siteden güncelleme, kurucu sürümünde Mozilla bağlantısı ve eklentide PNG mağaza simgeleri hazır.
- [ ] 1.26.1 dahili teste yüklenir, `play-yukselt.yml` ile herkese %100 açılır (proje sahibinin bu sürüme özel kararı).
- [ ] Site `audrqq.com/keykey` adresine taşınır; 1.26.1 proje sahibi "gönder" deyince yayımlanır (2026-12-27).
- [ ] Mozilla mağazasında 1.26.1 eklentisini yayımla.
- [ ] GitHub'da Windows kurucusunu, imzalı `keykey-zen-1.26.1.xpi` ve `updates.json` ile birlikte yayımla.
- [ ] Ardından [siteyi güncelle](docs/yayin.md#sürüm-çıkarmak) ve `surum.json` ile kurucuyu doğrula.
- [ ] Microsoft Store'da 1.26.1'i yayımla.

## Riskler

| Risk | Etki | Önlem |
|---|---|---|
| Play kapalı testte 12 test kullanıcısının 14 gün kesintisiz kalmaması | Üretime erişim gecikir | Test kullanıcılarına önceden haber; sayı 12'nin üstünde tutulur. |
| Play bir izin ya da hassas API (otomatik doldurma, passkey) için ek açıklama ister | İnceleme gecikir | Gerekçeler [`izinler.md`](google-play/izinler.md)'de hazır. |
| Yükleme anahtarının kaybolması | Yeni sürüm yüklenemez | Şifreli arşiv iki yerde; kaybolursa Play Console'dan sıfırlanır. |
| Zayıf ana parola | Yedek ya da senkron dosyası ele geçerse kırılabilir | Güç ölçer, kurulumda uyarı, Argon2id. |
| Simgesi olmayan bir uygulamada ilk kaydın uygulamaya bağlanmaması | İlk doldurmada bir dokunuş fazla | Bilinen sınır olarak yazılı; uygulama ilk doldurmada bağlanır. |
| libsodium'un Windows'ta Android için derlenmesi kırılgan | Derleme bozulur | Gereken araçlar belgeli; CI Linux'ta derler; proje yolu kısa. |
| Yeni tasarımın aynı anda çok sayıda ekranı ve testi değiştirmesi | Bir özellik kaybolur ya da bozulur, faz uzar | Önce görsel dil ve ortak bileşenler, sonra ekranlar küçük adımlarla; her adımda bütün testler; taze bir alt ajanla son inceleme (modeli "Çalışma düzeni" bölümünde). |
| Windows kurucusunun imzasız olması | SmartScreen uyarısı çıkar. Cloudflare hesabını veya alan adını ele geçiren biri kurucu ile özeti birlikte değiştirebilir | Microsoft imzalı Store paketi de sunulur. SHA-256 denetimi bozuk indirmeyi saptar. |
