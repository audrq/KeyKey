# Faz 3: Windows sürümü, uygulama planı

> **Uygulayan için:** Görevler sırayla, her biri kendi test döngüsüyle yürür. Adımlar `- [ ]` ile işaretlenir. Takip: #9.

**Amaç:** KeyKey'in Windows 11 (x64) sürümü: kasa, kayıtlar, 2FA, yedek, Google Drive ve WebDAV senkronu, Windows Hello; Microsoft Store ve GitHub'dan dağıtım.

**Mimari:** Dart kodu ortak kalır. Platforma özgü her şey zaten bir arayüzün arkasında (`BiometricBridge`, `SensitiveClipboard`, `DriveAuth`, `BackupFolders`, `DocumentFiles`, `AppPackages`, `WebLinks`…) ve `bootstrap()`'ta sağlanıyor; Windows'ta `bootstrap()` bu arayüzlerin Windows karşılıklarını verir. Ekranlar neyi göstereceğini tek bir `PlatformCapabilities` nesnesinden okur. Windows'a özgü yerel kod, Pigeon'un C++ çıktısıyla `windows/runner/` altında C++'tır.

**Teknoloji:** Flutter 3.47.9, Dart 3.13.7, Pigeon (C++), C++/WinRT ve Win32 (Visual Studio 2026, "Desktop development with C++"), Windows CNG (`bcrypt`), `file_selector`, `dart:io` `HttpClient`/`HttpServer`, MakeAppx (Windows SDK), Inno Setup 6.

**Tasarım:** [`resources/docs/windows.md`](../docs/windows.md). Plan tasarımdan yola çıkar; ikisi birlikte okunur.

## Genel kurallar

- Uygulama sürümü `1.15.0+22` (Android ve Windows). Veritabanı şeması `3`. Ayar kaydı, yedek içerik ve senkron dosyası sürümleri değişmez.
- Desteklenen Windows: Windows 11, x64. MSIX `MinVersion` `10.0.22000.0`.
- Android davranışı değişmez: mevcut Android testleri değiştirilmeden geçer; `check-release-apk.sh` yeni izin ya da kütüphane görmez.
- Ekranlar `Platform.isWindows`/`Platform.isAndroid`'e bakmaz; yalnızca `platformCapabilitiesProvider`'a. (Ayrım `bootstrap()` ve `lock_clock.dart`'ta kalır.)
- Ağ kodu yalnızca `lib/core/network/` altındaki beş dosyada (yeni: `google_desktop_auth.dart`). C++ kodunda ağ yok.
- Yenileme jetonu, erişim jetonu, `client_secret`, yetkilendirme kodu ve e-posta günlüğe, hata mesajına, `toString`'e girmez.
- Google masaüstü istemcisinin kimliği ve sırrı depoya girmez: `--dart-define=KEYKEY_GOOGLE_DESKTOP_CLIENT_ID=…` ve `--dart-define=KEYKEY_GOOGLE_DESKTOP_CLIENT_SECRET=…`. Yerelde `resources/scripts/windows-calistir.ps1` bunları `D:\KeyKey-Desktop-Json\*.json`'dan okur; CI'da GitHub sırları `GOOGLE_DESKTOP_CLIENT_ID` ve `GOOGLE_DESKTOP_CLIENT_SECRET`.
- Kasa anahtarı ve Hello'dan türetilen anahtar C++'ta işi bitince `SecureZeroMemory` ile silinir.
- Bütün yeni metinler Türkçe ve İngilizce (`lib/l10n/`). Commit, yorum ve belgeler Türkçe, kod adları İngilizce; commit biçimi `<tür>(<alan>): <açıklama>`, sonunda `Refs #9`.
- Her görevin sonunda: `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` temiz; Windows'a dokunan görevlerde ayrıca `flutter build windows --debug` ve ilgili `flutter test integration_test/<dosya> -d windows`; gitleaks `git --pre-commit --staged`.
- Proje sahibinin elini isteyen adımdan (Hello PIN'i, tarayıcıda Google girişi, kapak kapatma) önce ona ne yapacağı ve ekranda ne açacağı tek mesajda söylenir.

## İnceleme odağı

Tasarımın ima ettiği, en çok can yakacak beş durum; her birinin testi sahibi olan göreve eklendi:

1. **KeyKey ikinci kez açılıyor** (kasa açıkken kısayola yeniden tıklamak) → yeni süreç açık pencereyi öne getirip kapanır; veritabanını iki süreç açmaz (Görev 3).
2. **Kullanıcı Google girişini tarayıcıda yarıda bırakıyor** (sekmeyi kapatıyor, hiç dönmüyor) ya da "Google hesabını seç"e ikinci kez basıyor → 5 dakikada zaman aşımı, port serbest kalır, ekran "vazgeçildi"ye döner; ikinci basış birinciyi iptal eder (Görev 9).
3. **30 saniye içinde kullanıcı başka bir şey kopyalıyor ya da KeyKey'i kapatıyor** → başkasının kopyası silinmez; kapanışta pano hâlâ bizimse silinir (Görev 2).
4. **Hello açıldıktan sonra Windows'ta PIN sıfırlanıyor ya da Hello kaldırılıyor** → Hello ile açma "anahtar geçersiz" olur, yuva silinir, ana parola istenir; çökme yok (Görev 7).
5. **Düzenleme formu açıkken pencere 840 piksel sınırından daraltılıyor ya da genişletiliyor** → formdaki yazılanlar kaybolmaz, ayrıntı tek bölmeye geçer (Görev 10).

---

### Görev 1: Windows projesi ve ilk derleme

**Dosyalar:**
- Oluştur: `windows/` (`flutter create --platforms=windows --org io.github.aaudraa .`; yalnızca `windows/` eklenir, başka dosya değişmez)
- Değiştir: `pubspec.yaml` (`hooks.user_defines.sqlite3.source` altına `windows: source`)
- Değiştir: `windows/runner/Runner.rc` (ürün adı `KeyKey`, şirket `aaudraa`, telif satırı), `windows/runner/main.cpp` (pencere başlığı `KeyKey`, ilk boyut 1100 × 760), `windows/runner/resources/app_icon.ico` (`resources/design/`'daki logodan 16–256 piksel)
- Değiştir: `windows/CMakeLists.txt` (`include(InstallRequiredSystemLibraries)` ile MSVC çalışma kitaplıkları kurulum klasörüne)
- Oluştur: `resources/scripts/windows-calistir.ps1` (JSON'dan istemci kimliğini okuyup `flutter run -d windows --dart-define=…` çalıştırır; JSON yoksa dart-define'sız)
- Değiştir: `.gitignore` (gerekirse `windows/flutter/ephemeral/`)

- [ ] **Adım 1:** `flutter create` ile `windows/` eklenir; `git status` yalnızca `windows/` ve `.metadata`'yı göstermeli. Başka bir dosya değiştiyse geri alınır.
- [ ] **Adım 2:** `pubspec.yaml`'da SQLite kaynaktan derlenir. `flutter build windows --release` çalışır.
  Beklenen: `build/windows/x64/runner/Release/` altında `keykey.exe` ve `sqlite3.dll` dahil DLL'ler. `sqlite3.dll`'in depodaki `android/third_party/sqlite/sqlite3.c`'den derlendiği derleme günlüğünden görülür.
- [ ] **Adım 3:** Uygulama açılır (`build\windows\x64\runner\Release\keykey.exe`). Beklenen: kullanım koşulları ekranı; libsodium yüklenir (hata ekranı yok).
- [ ] **Adım 4:** `Release/` klasöründeki DLL listesi yazılır: bu, Görev 11'deki yayın denetiminin beklenen listesinin ilk hâlidir. MSVC çalışma kitaplıkları (`vcruntime140.dll`, `vcruntime140_1.dll`, `msvcp140.dll`) klasörde olmalı.
- [ ] **Adım 5:** Commit: `altyapı(windows): Windows projesi ve ilk derleme`.

### Görev 2: Platform yetenekleri, Windows başlangıcı, pano ve bağlantılar

**Dosyalar:**
- Oluştur: `lib/core/platform/platform_capabilities.dart`
- Oluştur: `lib/app/bootstrap_windows.dart` (Windows'un sağlayıcı listesi); değiştir: `lib/app/bootstrap.dart` (platforma göre listeyi seçer, `platformCapabilitiesProvider`'ı doldurur)
- Değiştir: `pigeons/platform_api.dart` (`cppOptions`: `windows/runner/platform_api.g.h` ve `.cpp`, namespace `keykey`; `ClipboardApi`'ye `Uint8List? readImagePng();`)
- Oluştur: `windows/runner/clipboard_api.{h,cpp}`, `windows/runner/web_link_api.{h,cpp}`, `windows/runner/app_packages_api.{h,cpp}`; değiştir: `windows/runner/flutter_window.cpp` (arayüzleri kaydeder), `windows/runner/CMakeLists.txt`
- Değiştir: `android/.../SecureClipboard.kt` (`readImagePng` her zaman `null`)
- Değiştir: `lib/features/settings/presentation/settings_screen.dart`, otomatik doldurma, passkey ve kamera düğmelerinin bulunduğu ekranlar (yetenek kapalıysa gizli)
- Test: `test/core/platform/platform_capabilities_test.dart`, `test/features/settings/settings_capabilities_test.dart`, `integration_test/clipboard_test.dart`

**Arayüzler:**
- Üretir: `final class PlatformCapabilities { autofill, passkeys, cameraQr, appMatching, plainKeyboardSetting, playServices, windowsHello, wideLayout, clipboardImage }` (hepsi `bool`); `static const android`, `static const windows`; `final platformCapabilitiesProvider = Provider<PlatformCapabilities>(…)` (varsayılan `android`, testler kolayca değiştirir).
- Üretir: `List<Override> windowsPlatformOverrides({required SodiumSumo sodium, required Directory directory})`. Sonraki görevler kendi Windows uygulamalarını buraya ekler. Bu görevde: `PigeonSensitiveClipboard`, `PigeonWebLinks` ve `PigeonAppPackages` (aynı Dart sınıfları, C++ karşılıklarıyla). C++ `AppPackagesApi`: `versionName` → exe'nin sürüm kaynağı (`GetFileVersionInfoW`, `ProductVersion`), `deviceModel` → `GetComputerNameExW(ComputerNamePhysicalDnsHostname)`, en çok 64 karakter; `appIcon` → `null`. Henüz Windows karşılığı olmayan arayüzlere (doldurma, passkey, belge, yedek klasörü, Drive) "yok" uygulamaları verilir (ör. `DriveAuth.isAvailable` → `false`).

- [ ] **Adım 1: Başarısız testler.** `platform_capabilities_test.dart`: `PlatformCapabilities.windows` için `autofill`, `passkeys`, `cameraQr`, `appMatching`, `plainKeyboardSetting`, `playServices` `false`; `windowsHello`, `wideLayout`, `clipboardImage` `true`. `android` için tersi (`windowsHello`, `wideLayout`, `clipboardImage` `false`). `settings_capabilities_test.dart`: Windows yetenekleriyle ayarlar ekranında `l10n.settingsPlainKeyboard`, otomatik doldurma bölümü ve passkey satırı yok; Android yetenekleriyle hepsi var.
- [ ] **Adım 2:** `flutter test test/core/platform test/features/settings` → BAŞARISIZ (sınıf yok).
- [ ] **Adım 3:** `PlatformCapabilities`, sağlayıcı ve ekranlardaki koşullar. Kamera düğmesi `cameraQr` kapalıysa gizlenir; "görselden" yolu kalır.
- [ ] **Adım 4:** Testler geçer; Android ekranlarını sabitleyen mevcut testler değişmeden geçer.
- [ ] **Adım 5: Pigeon C++ ve korunan pano.** `ClipboardApi.copySensitive(text, clearAfterMillis)` C++'ta: `CF_UNICODETEXT` ile birlikte `ExcludeClipboardContentFromMonitorProcessing` (1 bayt), `CanIncludeInClipboardHistory` (DWORD 0), `CanUploadToCloudClipboard` (DWORD 0); `GetClipboardSequenceNumber()` saklanır; `clearAfterMillis` sonra (Win32 zamanlayıcı, pencere iş parçacığında) sıra numarası aynıysa `EmptyClipboard`. Pencere kapanırken (`WM_DESTROY`) aynı denetimle silinir. Yeni kopyalama öncekinin süresini sıfırlar. Metnin UTF-16 tamponu kopyalandıktan sonra `SecureZeroMemory`.
- [ ] **Adım 6:** `WebLinkApi.openWebPage(url)`: yalnızca `http`/`https` (Dart tarafındaki denetim zaten var), `ShellExecuteW(nullptr, L"open", url, …)`; sonuç > 32 ise `true`.
- [ ] **Adım 7: Cihazda test.** `integration_test/clipboard_test.dart` Windows'ta koşar ve şunları doğrular: kopyalanan metin panoda; süre dolunca pano boş; süre dolmadan başka metin kopyalanırsa o metin kalır (İnceleme odağı 3). Pano geçmişinde görünmediği elle denetlenir (Görev 13; tasarım öncesi denemede doğrulandı).
  Çalıştır: `flutter test integration_test/clipboard_test.dart -d windows` → GEÇER. Android'de de aynı dosya geçer (emülatör, `-d emulator-5554`).
- [ ] **Adım 8:** Commit: `özellik(windows): platform yetenekleri, korunan pano ve bağlantılar`.

### Görev 3: Pencere koruması, oturum olayları, tek örnek ve kilit saati

**Dosyalar:**
- Değiştir: `pigeons/platform_api.dart` (yeni `@HostApi() WindowApi { void setCaptureProtection(bool enabled); }`, yeni `@FlutterApi() WindowEventsApi { void onSessionLocked(); void onDisplayOff(); void onSuspend(); }`)
- Oluştur: `windows/runner/window_protection.{h,cpp}`; değiştir: `windows/runner/main.cpp` (tek örnek), `windows/runner/flutter_window.cpp`
- Oluştur: `lib/core/platform/window_events.dart`
- Değiştir: `lib/features/lock/presentation/auto_lock_scope.dart`, `lib/features/lock/application/lock_clock.dart`
- Test: `test/features/lock/auto_lock_windows_test.dart`, `test/features/lock/lock_clock_test.dart` (varsa genişletilir), `integration_test/lock_clock_test.dart`

**Arayüzler:**
- Üretir: `abstract interface class WindowEvents { Stream<WindowEvent> get events; }`, `enum WindowEvent { sessionLocked, displayOff, suspend }`; `final windowEventsProvider = Provider<WindowEvents>(…)` (Android'de boş akış).

- [ ] **Adım 1: Başarısız test.** `auto_lock_windows_test.dart` (sahte `WindowEvents` ile, kasa açık, "Arka planda kilitlenme" 1 dakika): `sessionLocked`, `displayOff` ve `suspend` her biri kasayı hemen kilitler; `AppLifecycleState.inactive` kilitlemez; `hidden` 1 dakikalık ayara uyar (süre dolmadan kilitli değil, dolunca kilitli).
- [ ] **Adım 2:** `flutter test test/features/lock/auto_lock_windows_test.dart` → BAŞARISIZ.
- [ ] **Adım 3:** `AutoLockScope` `windowEventsProvider` akışını dinler ve olaylarda `_lock()` çağırır.
- [ ] **Adım 4:** Test geçer.
- [ ] **Adım 5: C++.** Pencere oluşunca `SetWindowDisplayAffinity(hwnd, WDA_EXCLUDEFROMCAPTURE)` (Dart'tan `setCaptureProtection` ile de açılıp kapanabilir, varsayılan açık). `WTSRegisterSessionNotification` → `WM_WTSSESSION_CHANGE`/`WTS_SESSION_LOCK` → `onSessionLocked`. `RegisterPowerSettingNotification(GUID_CONSOLE_DISPLAY_STATE)` → değer 0 → `onDisplayOff`. `RegisterSuspendResumeNotification(hwnd, DEVICE_NOTIFY_WINDOW_HANDLE)` → `PBT_APMSUSPEND` → `onSuspend`. Pencere kapanınca kayıtlar kaldırılır.
- [ ] **Adım 6: Tek örnek** (`main.cpp`): `CreateMutexW(nullptr, TRUE, L"Local\\KeyKey-io.github.aaudraa.keykey")`; `ERROR_ALREADY_EXISTS` ise `FindWindowW` ile var olan pencere bulunur, `ShowWindow(SW_RESTORE)` + `SetForegroundWindow`, süreç `0` ile çıkar.
- [ ] **Adım 7: Kilit saati.** `lock_clock.dart`: Windows'ta `kernel32.dll` `GetTickCount64` FFI ile (uykuda da ilerler); Android'deki `CLOCK_BOOTTIME` yolu değişmez. `integration_test/lock_clock_test.dart` Windows'ta saatin `GetTickCount64`'ten okunduğunu ve ilerlediğini doğrular.
- [ ] **Adım 8: Elle doğrulama (proje sahibi gerekmez).** Uygulama açıkken PrintScreen ve Ekran Alıntısı Aracı: pencere siyah. Alt+Tab ve görev çubuğu önizlemesi: sonuç tasarım belgesinin Ekran koruması bölümüne yazılır (görünüyorsa bilinen sınır). İkinci `keykey.exe`: ilk pencere öne gelir, ikinci süreç `tasklist`'te yok (İnceleme odağı 1).
- [ ] **Adım 9: Elle doğrulama (proje sahibi).** Win+L ve ekranın kapanması, kapak kapatma (Modern Standby): kasa her birinde kilitli. Hangi olayın geldiği hata ayıklama çıktısından not edilir ve tasarım belgesinin Doğrulanacaklar 6'sına yazılır.
- [ ] **Adım 10:** Commit: `güvenlik(windows): ekran koruması, oturum ve uyku kilidi, tek örnek`.

### Görev 4: İçe aktarma kriptosu (C++)

**Dosyalar:**
- Oluştur: `windows/runner/import_crypto_api.{h,cpp}`; değiştir: `windows/runner/CMakeLists.txt` (`android/third_party/argon2/` kaynağı, `bcrypt.lib`)
- Değiştir: `lib/app/bootstrap_windows.dart` (`aesGcmProvider`, `kdbxKdfProvider` aynı Pigeon sınıflarıyla)
- Test: `integration_test/import_test.dart`, `integration_test/kdbx_test.dart`, `integration_test/crypto_test.dart` (Windows'ta da koşar)

- [ ] **Adım 1:** `flutter test integration_test/kdbx_test.dart -d windows` → BAŞARISIZ (kanal yok).
- [ ] **Adım 2:** `aesGcmDecrypt`: `BCRYPT_AES_ALGORITHM`, `BCRYPT_CHAIN_MODE_GCM`, 16 baytlık etiket sondan; etiket tutmazsa `null`. `kdbxAesKdf`: `BCRYPT_CHAIN_MODE_ECB`, aynı 32 baytlık bloğa `rounds` kez, sonuç `BCryptHash` SHA-256. `kdbxArgon2`: Android'deki C kaynağıyla aynı parametre eşlemesi; bellek ayrılamazsa `out-of-memory`, başka hata `failed`. Arka plan iş parçacığı Pigeon'un C++ `TaskQueue` desteği yoksa `std::thread` + sonuç ana iş parçacığına `PostMessage` ile.
- [ ] **Adım 3:** Üç entegrasyon dosyası Windows'ta GEÇER (mevcut test vektörleri: Bitwarden, Aegis, 2FAS, KeePass AES-KDF ve Argon2 dosyaları).
- [ ] **Adım 4:** Commit: `özellik(windows): içe aktarma kriptosu`.

### Görev 5: Dosyalar ve otomatik yedek klasörü

**Dosyalar:**
- Oluştur: `lib/core/platform/desktop_document_files.dart` (`DocumentFiles`'ı `file_selector`'ın `getSaveLocation`/`openFile`'ı ve `dart:io` ile), `lib/core/platform/desktop_backup_folders.dart` (`BackupFolders`'ı `getDirectoryPath` ve `dart:io` ile)
- Değiştir: `lib/features/settings/data/app_settings.dart` (`AutoBackupFolder.fromJson` `content://` ya da `file:///` kabul eder), `lib/app/bootstrap_windows.dart`
- Test: `test/core/platform/desktop_backup_folders_test.dart`, `test/core/platform/desktop_document_files_test.dart`, `test/features/settings/app_settings_test.dart` (genişletilir), `integration_test/auto_backup_test.dart`, `integration_test/backup_test.dart`

**Arayüzler:** `DesktopBackupFolders` klasörü `Uri.file(path).toString()` (`file:///C:/…`) olarak verir; `name` klasörün adı. `hasAccess`: klasör var ve yazılabilir. `release`: hiçbir şey yapmaz.

- [ ] **Adım 1: Başarısız testler** (geçici klasörde): `write` dosyayı yazar, `list` yalnızca dosya adlarını verir, `delete` verilen adları siler ve silinen sayısını döner, var olmayan klasörde `hasAccess` `false` ve `list` `null`; `AutoBackupFolder.fromJson` `file:///C:/Yedek` kabul eder, `http://`, göreli yol ve boş adı reddeder; Android'den gelen `content://` Windows'ta `hasAccess` `false` döner ve ekran "klasörü yeniden seç" der.
- [ ] **Adım 2:** Testler BAŞARISIZ → uygulama → GEÇER.
- [ ] **Adım 3:** `auto_backup_test.dart` ve `backup_test.dart` Windows'ta GEÇER (klasör seçici testte sahte; yazma gerçek).
- [ ] **Adım 4:** Commit: `özellik(windows): dosyalar ve otomatik yedek klasörü`.

### Görev 6: Panodan QR

**Dosyalar:**
- Değiştir: `windows/runner/clipboard_api.cpp` (`readImagePng`), `lib/core/platform/qr_image_reader.dart` (`Future<QrImageResult> readClipboard();`), `lib/features/authenticator/presentation/otp_import_screen.dart` ya da QR'ın eklendiği ekran (düğme ve Ctrl+V, `clipboardImage` açıkken)
- Değiştir: `lib/l10n/app_tr.arb`, `app_en.arb` (`otpPasteQrImage`: "Panodaki görseli kullan" / "Use image from clipboard"; `otpPasteQrHint`: "Win+Shift+S ile ekrandaki QR kodunu seç, sonra buraya yapıştır." / "Select the QR code on screen with Win+Shift+S, then paste it here.")
- Test: `test/features/authenticator/qr_clipboard_test.dart`, `integration_test/qr_test.dart`

- [ ] **Adım 1: Başarısız test** (sahte `QrImageReader`): `clipboardImage` açıkken düğme ve ipucu görünür, Ctrl+V `readClipboard`'ı çağırır, `QrImageText` sonucu normal QR akışına gider; panoda görsel yoksa "Panoda görsel yok" bildirimi; Android yeteneklerinde düğme yok.
- [ ] **Adım 2:** BAŞARISIZ → uygulama → GEÇER.
- [ ] **Adım 3: C++.** `readImagePng`: panoda `PNG` biçimi varsa o bayt dizisi; yoksa `CF_DIBV5`/`CF_DIB` → WIC ile PNG'ye çevrilir; görsel yoksa `null`. Dart tarafı baytları zxing'e verir, okuduktan sonra diziyi sıfırlar.
- [ ] **Adım 4:** `qr_test.dart` Windows'ta: testin koyduğu QR görseli panodan okunur → GEÇER.
- [ ] **Adım 5:** Commit: `özellik(windows): panodaki görselden QR`.

### Görev 7: Windows Hello

**Önkoşul (proje sahibi):** Bilgisayarın başında olmalı; Hello PIN'i ya da yüzü birkaç kez istenecek. Önce tek mesajda söylenir.

**Dosyalar:**
- Oluştur: `windows/runner/biometric_api.{h,cpp}` (C++/WinRT: `Windows.Security.Credentials`, `Windows.Security.Cryptography`); değiştir: `windows/runner/CMakeLists.txt` (C++17, `windowsapp.lib`)
- Değiştir: `lib/app/bootstrap_windows.dart` (`PigeonBiometricBridge`)
- Değiştir: `lib/l10n/app_tr.arb`, `app_en.arb` ("parmak izi" geçen 12 metnin her birine `…Hello` eşi: ör. `settingsBiometric` → `settingsBiometricHello` "Windows Hello ile aç" / "Unlock with Windows Hello"); ekranlar `windowsHello` yeteneğine göre seçer
- Test: `test/features/lock/biometric_texts_test.dart`, `integration_test/biometric_test.dart` (Windows'ta elle onaylı, `--dart-define=KEYKEY_MANUAL_HELLO=true` ile)

**Algoritma** (tasarımdaki gibi):

```text
c   = SHA-256("keykey/v1/windows-hello" ‖ vaultId)            // associatedData'daki vaultId
sig = KeyCredential("KeyKey-" ‖ hex(vaultId)).RequestSignAsync(c)  // RSA-2048 PKCS#1 v1.5 SHA-256
k   = HKDF-SHA256(ikm = sig, salt = c, info = "keykey/v1/windows-hello-wrap", 32 bayt)
slot = AES-256-GCM(k, iv = rastgele 12 bayt, kasa anahtarı, AD)  // Android'le aynı AD
```

`vaultId` için Pigeon arayüzü değişmez: C++ Dart'ın gönderdiği `associatedData`'yı (`buildAssociatedData`: her alan 4 baytlık büyük uçlu uzunluk ve bayt) çözer, üç alan bekler — `keykey/v1/wrap`, `vaultId`, `biometric` — ve ikincisini `vaultId` olarak kullanır. Biçim tutmazsa `failed`.

- [ ] **Adım 1: Belirlenimcilik denemesi** (proje sahibiyle). Hello anahtarı oluşturulur, aynı `c` iki ayrı doğrulamayla imzalanır; imzalar bayt bayt aynı olmalı. Değilse dur, proje sahibine söyle, tasarım değişir.
- [ ] **Adım 2: Başarısız test.** `biometric_texts_test.dart`: `windowsHello` yeteneğiyle kilit ekranı ve ayarlar "Windows Hello" metinlerini, Android'de "parmak izi" metinlerini gösterir.
- [ ] **Adım 3:** BAŞARISIZ → metinler → GEÇER.
- [ ] **Adım 4: C++.** `availability`: `KeyCredentialManager::IsSupportedAsync` → `available`/`notEnrolled` (Hello kurulu değil)/`unavailable`. `wrap`: `RequestCreateAsync(name, ReplaceExisting)` → imza → `k` → `BCrypt` AES-GCM → `iv` + şifreli metin (48 bayt); `k`, `sig` ve düz metin `SecureZeroMemory`. `unwrap`: `OpenAsync(name)`; `NotFound` → `invalidated`; kullanıcı vazgeçerse `cancelled`; Hello art arda hatalı denemeyle kilitliyse `lockedOut`; imza → `k` → çöz; etiket tutmazsa `invalidated`. `deleteKey`: `DeleteAsync(name)`; anahtar yoksa sessiz. İstem metinleri (`BiometricPromptTexts`) Hello penceresinde gösterilemez (Windows kendi metnini kullanır); yok sayılır.
- [ ] **Adım 5: Elle, proje sahibiyle.** Hello'yu aç → kilitle → Hello ile aç; yanlış yüz/PIN; vazgeç → ana parola ekranı; Hello'yu kapat. Windows Ayarlar'dan PIN'i "Unuttum" ile sıfırla (ya da `certutil -DeleteHelloContainer` sonrası yeniden kur) → Hello ile açma → yuva silinir, ana parola istenir, çökme yok (İnceleme odağı 4).
- [ ] **Adım 6:** Commit: `güvenlik(windows): Windows Hello ile açma`.

### Görev 8: Cihaza özel sırlar (`device_secrets`, şema 3)

**Dosyalar:**
- Oluştur: `lib/core/crypto/device_secret_cipher.dart`
- Değiştir: `lib/core/storage/vault_database.dart` (tablo `DeviceSecrets`, `currentSchemaVersion = 3`, 2 → 3 göçü; `build_runner` ile `.g.dart`), `lib/core/storage/vault_store.dart`
- Değiştir: kasaya katılma akışı (`lib/features/sync/application/sync_join.dart`): satırların silinmesi (senkron kapatılınca silme Görev 9'daki `forget`'tadır)
- Test: `test/core/crypto/device_secret_cipher_test.dart`, `test/core/storage/vault_store_device_secrets_test.dart`, `test/core/storage/migration_test.dart` (genişletilir), `integration_test/storage_test.dart`

**Arayüzler:**
- Üretir: `final class DeviceSecretCipher { factory(SodiumSumo, SecureKey vaultKey, Uint8List vaultId); Uint8List encrypt(String name, Uint8List plainText); Uint8List? decrypt(String name, Uint8List blob); void dispose(); }` — HKDF bağlamı `keykey/v1/device-secrets`, XChaCha20-Poly1305, AD `buildAssociatedData(['keykey/v1/device-secret', vaultId, name])`, blob = sürüm baytı `1` ‖ nonce ‖ şifreli metin; çözülemezse `null`.
- Üretir: `VaultStore.readDeviceSecret(String name) → Future<Uint8List?>`, `writeDeviceSecret(String name, Uint8List blob)`, `deleteDeviceSecret(String name)`, `deleteAllDeviceSecrets()`. `static const driveRefreshToken = 'driveRefreshToken'`.

- [ ] **Adım 1: Başarısız testler.** Şifre çözme gidiş-dönüşü; başka `name` ya da başka `vaultId` ile çözülemez (`null`); bozuk blob `null`. Depo: yaz/oku/sil; `replaceVault` satırları siler; şema 2 dosyası açılınca 3'e göçer ve tablo boştur; yedek (`BackupService`) ve senkron dosyası (`SyncService`) içeriğinde `device_secrets` yok (yedek çözülüp alanlar sayılır).
- [ ] **Adım 2:** BAŞARISIZ → uygulama → GEÇER. Katılmada satırlar silinir (katılma akış testine bir beklenti).
- [ ] **Adım 3:** `integration_test/storage_test.dart` Android emülatöründe ve Windows'ta GEÇER.
- [ ] **Adım 4:** Güvenlik tasarımının Depolama tablosuna `device_secrets` satırı.
- [ ] **Adım 5:** Commit: `özellik(kasa): cihaza özel şifreli sırlar, şema 3`.

### Görev 9: Masaüstü Google Drive yetkilendirmesi

**Önkoşul (proje sahibi, adım 6'da):** Bilgisayarın başında, tarayıcıda deneme Google hesabıyla giriş.

**Dosyalar:**
- Oluştur: `lib/core/network/google_desktop_auth.dart` (geri dönüş dinleyicisi, PKCE, jeton alma, yenileme)
- Oluştur: `lib/core/platform/desktop_drive_auth.dart` (`DriveAuth`'u uygular)
- Değiştir: `lib/core/platform/drive_auth.dart` (arayüze `Future<void> forget(String account);` — Android'de boş), `lib/features/sync/application/sync_controller.dart` (kapatırken `forget`), `lib/features/sync/presentation/drive_connect.dart` (Windows'ta "Tarayıcıda Google'a giriş yapılacak" açıklaması; istemci kimliği yoksa "Bu derlemede Google Drive yok")
- Değiştir: `lib/core/network/drive_client.dart` (`static Future<String?> accountEmail(String accessToken)`: mevcut `_verifyAccount` isteğinin tek başına hâli)
- Değiştir: `test/core/network/network_audit_test.dart` (beşinci dosya; `windows/runner/**/*.{cpp,h}` taranır, kalıplar: `WinHttp`, `InternetOpen`, `URLDownloadToFile`, `WSAStartup`, `winsock`)
- Test: `test/core/network/google_desktop_auth_test.dart`, `test/core/platform/desktop_drive_auth_test.dart`, `test/features/sync/drive_sync_desktop_test.dart`

**Arayüzler:**
- Üretir: `final class GoogleDesktopAuth { new({required String clientId, required String clientSecret, required Future<bool> Function(Uri) openBrowser, Uri tokenEndpoint = …, Uri authEndpoint = …, Duration timeout = const Duration(minutes: 5)}); Future<DesktopGrant?> signIn({String? loginHint}); Future<DesktopAccessToken> refresh(String refreshToken); void cancel(); }`. `DesktopGrant { String refreshToken; String accessToken; DateTime expiresAt; }`, `DesktopAccessToken { String accessToken; DateTime expiresAt; }`; `toString` gizler. `refresh` `invalid_grant`'te `DesktopAuthRevoked` fırlatır, ağ hatasında `SyncTransportException(offline)`.
- Üretir: `DesktopDriveAuth implements DriveAuth` (`VaultStore`, açık oturumdan `DeviceSecretCipher` ve `GoogleDesktopAuth` ile): `isAvailable` → istemci kimliği derlemede varsa `true`. `chooseAccount` → `signIn()`; `accountEmail` ile e-posta; jeton bekleyen bellekte, e-posta döner. `authorize(account, interactive)` → bekleyen jeton bu hesabınsa `device_secrets`'a yazılır ve erişim jetonu döner; değilse kayıtlı yenileme jetonuyla `refresh`; jeton yoksa ya da `DesktopAuthRevoked` → satır silinir, `interactive` ise `signIn(loginHint: account)` + e-posta denetimi, değilse `DriveConsentRequired`. E-posta uyuşmazsa jeton silinir, `DriveAuthFailed` (ekran Android'deki hesap uyuşmazlığı metnini gösterir). `clearToken` → bellekteki erişim jetonu atılır. `forget` → satır silinir, Google'da iptal yok.

**`prompt`:** `loginHint` yoksa `select_account consent` (her seferinde hesap listesi), varsa `consent` ve `login_hint` (Google yenileme jetonunu yalnızca izin ekranından sonra verir).

**Sabitler:** `authEndpoint = https://accounts.google.com/o/oauth2/v2/auth`, `tokenEndpoint = https://oauth2.googleapis.com/token`, kapsam `https://www.googleapis.com/auth/drive.appdata`, `access_type=offline`, `code_challenge_method=S256`, dönüş `http://127.0.0.1:<port>/` (`HttpServer.bind(InternetAddress.loopbackIPv4, 0)`). Tarayıcıya dönen sayfa kısa bir "KeyKey'e dönebilirsin" metni (Türkçe/İngilizce), dış kaynak yüklemez.

- [ ] **Adım 1: Başarısız testler** (yerel test sunucusu Google'ın yanıtlarını taklit eder; `openBrowser` sahte, adresi okuyup dönüş isteğini kendisi yapar): adreste `code_challenge`, `state`, `login_hint`, `prompt` doğru; yanlış `state` → reddedilir, jeton isteği yapılmaz; `error=access_denied` → `null`; 5 dakika zaman aşımı (sahte zaman) → `null` ve port kapalı; ikinci `signIn` birinciyi iptal eder (İnceleme odağı 2); jeton yanıtı `refresh_token` içermiyorsa hata; `invalid_grant` → `DesktopAuthRevoked`; 5xx ve bağlantı hatası → `offline`; hiçbir hata mesajında jeton, kod, sır ya da e-posta yok. `DesktopDriveAuth`: Drive'ın İnceleme odağındaki Android senaryolarının masaüstü eşleri (hesap uyuşmazlığında dosya isteği yok ve jeton silinir; otomatik eşitlemede tarayıcı açılmaz, durum "Yeniden bağlan"; kapatmada `forget`).
- [ ] **Adım 2:** BAŞARISIZ → uygulama → GEÇER. Ağ denetimi beş dosyayla GEÇER; C++ kalıplarından biri bir test dosyasına konunca kırılır.
- [ ] **Adım 3:** `bootstrap_windows.dart`: `driveAuthProvider` `DesktopDriveAuth` (istemci kimliği `String.fromEnvironment`), senkron taşıyıcıları aynı `syncTransports(driveAuth)` ile.
- [ ] **Adım 4:** `drive_connect.dart` Windows metinleri; erişilebilirlik testi 320 dp ve %200 yazı.
- [ ] **Adım 5:** Güvenlik tasarımına Senkron eklemesi (masaüstü yetkilendirmesi, yenileme jetonu, `forget` kuralı), ağ bölümü beş dosya.
- [ ] **Adım 6: Elle, proje sahibiyle** (`resources/scripts/windows-calistir.ps1`, `KeyKey masaüstü deneme` istemcisi): Google hesabını seç → tarayıcı → izin → KeyKey "bağlandı"; uygulamayı kapat, aç, kilidi aç → tarayıcı açılmadan eşitleniyor; Google hesabından KeyKey'in erişimini kaldır → "Yeniden bağlan". Sonuçlar tasarımın Doğrulanacaklar 4'üne yazılır.
- [ ] **Adım 7:** Commit: `özellik(senkron): Windows'ta Google Drive yetkilendirmesi`.

### Görev 10: Geniş pencere düzeni ve kısayollar

**Dosyalar:**
- Değiştir: `lib/app/app_shell.dart` (`wideLayout` ve genişlik ≥ 840 ise `NavigationRail`, değilse mevcut `GlassNavBar`)
- Oluştur: `lib/app/ui/kk_split_view.dart` (liste + ayrıntı; seçili kayıt kimliği yönlendirmede tutulur)
- Değiştir: kasa ve 2FA liste ekranları ile `lib/app/router.dart` (geniş düzende ayrıntı sağ bölmede)
- Oluştur: `lib/app/desktop_shortcuts.dart` (`Shortcuts`/`Actions`: Ctrl+F, Ctrl+N, Ctrl+L, Esc, seçili kayıtta Ctrl+C parola ve Ctrl+B kullanıcı adı korunan panoyla)
- Oluştur: `windows/runner/window_geometry.{h,cpp}` (pencere boyutu ve konumu, `path_provider`'ın verdiği uygulama klasöründeki `window_geometry` dosyasında, yalnızca dört tamsayı; açılışta okunur, ekran dışındaysa varsayılana döner, kapanışta yazılır). En küçük boyut 360 × 600 (`WM_GETMINMAXINFO`).
- Test: `test/app/wide_layout_test.dart`, `test/app/desktop_shortcuts_test.dart`, `test/accessibility/accessibility_test.dart` (geniş düzen)

- [ ] **Adım 1: Başarısız testler.** Windows yetenekleri, 1200 × 800: gezinme rayı var, alt çubuk yok; kayda dokununca ayrıntı sağda, liste görünür kalır. 800 × 800: Android düzeni. Android yetenekleri, 1200 × 800 (tablet): Android düzeni değişmez. Düzenleme formu açıkken genişlik 1200 → 800 → 1200: yazılan metin korunur (İnceleme odağı 5). Kısayollar: Ctrl+L kasayı kilitler; Ctrl+C seçili kaydın parolasını `SensitiveClipboard.copy` ile kopyalar (sahte); Ctrl+F arama kutusuna odaklanır; metin kutusu odaktayken Ctrl+C kutunun kendi kopyalamasıdır (kısayol çalışmaz). Tab sırası liste → ayrıntı.
- [ ] **Adım 2:** BAŞARISIZ → uygulama → GEÇER. Android ekran testleri değişmeden geçer.
- [ ] **Adım 3:** Elle: Windows'ta pencereyi daralt/genişlet, Ekran Okuyucusu ile listeyi ve ayrıntıyı gez.
- [ ] **Adım 4:** Commit: `özellik(arayüz): Windows'ta geniş pencere düzeni ve kısayollar`.

### Görev 11: Paketleme, yayın denetimi ve CI

**Dosyalar:**
- Oluştur: `windows/packaging/AppxManifest.xml.in` (kimlik adı, yayıncı ve görünen yayıncı yer tutucu; `MinVersion="10.0.22000.0"`; tek yetenek `runFullTrust`; `Windows.FullTrustApplication`), `windows/packaging/keykey.iss` (Inno Setup: `PrivilegesRequired=lowest`, `{localappdata}\Programs\KeyKey`, Başlat menüsü kısayolu, Türkçe ve İngilizce kurulum dili, kaldırıcı kullanıcı verisini silmez)
- Oluştur: `resources/scripts/windows-paketle.ps1` (Release çıktısından MSIX `MakeAppx pack` ve `ISCC` ile kurucu; SHA-256 özetleri), `resources/scripts/check-windows-release.ps1` (beklenen DLL listesi ve manifest yetenekleri; fazlası/eksiği hata), `resources/scripts/windows-msix-deneme-imza.ps1` (yalnızca yerel deneme: kendinden imzalı sertifikayla `SignTool`, sertifika `CurrentUser\TrustedPeople`'a)
- Değiştir: `.github/workflows/ci.yml` (yeni iş `Windows`: `windows-2025`, biçim/analiz/test, `flutter build windows --release`, `check-windows-release.ps1`, Windows'ta koşan entegrasyon testleri), yayın zinciri iş akışı (Windows işi: MSIX ve kurucu taslak yayına, SHA-256'lar yayın notuna; Google istemci sırları dart-define ile)
- Test: `resources/scripts/tests/` altındaki betik testlerine `check-windows-release` için beklenen/fazla DLL vakaları

- [ ] **Adım 1: Başarısız betik testi:** fazladan bir DLL ve `internetClient` yeteneği eklenmiş sahte paket → denetim hata verir; doğru paket → geçer.
- [ ] **Adım 2:** Betikler → test GEÇER.
- [ ] **Adım 3: MSIX denemesi (tasarımın Doğrulanacaklar 5'i).** Deneme imzalı MSIX kurulur (`Add-AppxPackage`), açılır: libsodium, SQLite, zxing yüklü; Hello ve pano çalışır; veri klasörü `%LOCALAPPDATA%\Packages\<paket>\LocalCache\Roaming\…` altında. Sonuç tasarım belgesine yazılır. Paket kaldırılır, deneme sertifikası silinir.
- [ ] **Adım 4:** Kurucu: kur → aç → kaldır; kaldırınca `%APPDATA%\aaudraa\KeyKey` (ya da `path_provider`'ın verdiği yol) kalır, kurulum klasörü gider.
- [ ] **Adım 5:** CI ve yayın zinciri; `actionlint` temiz; dalı push'la, Windows işi yeşil. GitHub sırları (`gh secret set GOOGLE_DESKTOP_CLIENT_ID/SECRET`) masaüstü istemci JSON'ından girilir.
- [ ] **Adım 6:** Commit: `altyapı(windows): MSIX, kurucu, yayın denetimi ve CI`.

### Görev 12: Belgeler, metinler ve Store sayfası

**Dosyalar:**
- Değiştir: `resources/docs/guvenlik-tasarimi.md` (tasarımın Güvenlik bölümündeki her madde), `resources/yol-haritasi.md` (Temel kararlar: Platform ve Dağıtım satırları; Teknoloji: C++, Windows Hello, CNG; Geliştirme ortamı: Inno Setup; Mimari: `windows/`; Faz 3 maddeleri; Riskler: imzasız GitHub sürümü, Store adı), `resources/docs/bagimliliklar.md`, `resources/docs/kullanim.md` (Windows bölümü), `resources/docs/yayin.md` (Windows yayını), `README.md` (Windows indirme, SmartScreen açıklaması, Store bağlantısı yer tutucu), `resources/CHANGELOG.md` (1.15.0), `pubspec.yaml` (`1.15.0+22`)
- Değiştir: `resources/site/gizlilik.md`, `resources/site/kosullar.md` (Windows ve cihazdaki şifreli jeton; koşullar sürümü 6), uygulamadaki koşul sürümü sabiti
- Oluştur: `resources/microsoft-store/` (`aciklama-tr.md`, `aciklama-en.md`, `formlar.md`: yaş derecelendirmesi ve gizlilik cevapları, `ekran-goruntuleri/`: geniş düzende TR ve EN, örnek adlar "furkan"/"keykey")
- Test: mevcut belge ve sürüm uyumu denetimleri (CI'daki "Sürüm uyumu" ve "Mağaza açıklamaları" adımları), `test/l10n/`

- [ ] **Adım 1:** Belgeler ve sürüm; koşul sürümü 6 → ilk açılışta koşullar yeniden sorulur (mevcut test sabiti güncellenir).
- [ ] **Adım 2:** `flutter test` ve CI'daki uyum adımları yerelde GEÇER.
- [ ] **Adım 3:** Commit: `belge(windows): güvenlik tasarımı, kılavuz, Store sayfası ve 1.15.0`.

### Görev 13: Gerçek kullanıcı yolu ve son inceleme

**Önkoşul (proje sahibi):** bilgisayarın başında; Android emülatörü (Medium_Phone_API_37.0) deneme Google hesabıyla açık.

- [x] **Adım 1: Android ve Windows arasında gerçek Drive.** (2026-12-01: proje sahibiyle tamamlandı; Windows'ta eklenen ve silinen kayıt emülatöre geçti, emülatörde ana parola değişince Windows bir kez söyledi ve yeni parolayla açıldı. 2026-11-30, kısmen: Windows'ta "Senkrondan kur" → Google Drive → tarayıcıda izin → kasa geldi, emülatörde eklenen kayıt görünüyor. İlk denemede izin sessizce atılıyordu: kasa yokken masaüstü izni saklanamıyordu, düzeltildi (`f43cc61`). Emülatörde eklenen kayıt Windows'a geçti; Windows'un dosyası emülatörün cihaz listesinde. Kalan, proje sahibiyle: Windows'ta kayıt ekleme ve silme, emülatörde parola değişikliği.) Emülatörde 1.15.0, Drive senkronu açık. Windows'ta yeni kurulum → "Senkrondan kur" → Google Drive → aynı hesap → kasa ana parolayla gelir. Windows'ta kayıt ekle → emülatörde görünür; emülatörde değiştir → Windows'ta görünür; Windows'ta sil → emülatörde geri gelmez; emülatörde ana parolayı değiştir → Windows bir kez söyler, yeni parolayla açılır.
- [x] **Adım 1b: MSIX denemesi** (2026-11-30, sonuç [windows.md Doğrulanacaklar 5](../docs/windows.md#doğrulanacaklar); 2026-12-01 son kodla proje sahibiyle yinelendi: aynı sonuç, ardından `-Kaldir`) (Görev 11 Adım 3'ten taşındı; UAC onayı ister): `windows-paketle.ps1`, sonra `windows-msix-deneme-imza.ps1 <msix>` → kur, aç: libsodium, SQLite, zxing yüklü; Hello ve pano çalışıyor; veri klasörü `%LOCALAPPDATA%\Packages\<paket>\LocalCache\Roaming\…`. Sonuç tasarımın Doğrulanacaklar 5'ine; ardından `-Kaldir`.
- [x] **Adım 1c: Store ekran görüntüleri** (2026-11-30, `d07f13b`; nasıl çekildiği [README](../microsoft-store/ekran-goruntuleri/README.md)) (Görev 12'den taşındı): ekran korumasını kapatan bir deneme derlemesiyle geniş pencerede TR ve EN görüntüler, örnek adlar "furkan"/"keykey" → `resources/microsoft-store/ekran-goruntuleri/`.
- [x] **Adım 2: Güvenlik elle.** (2026-12-01: Win+L ve kapak kilidi tamam. Ekran Okuyucusu denetiminde proje sahibi klavye ve okuma hatalarını buldu, düzeltildi: `8f308af`, `a2dea54`, `0153b23`, `892e9b3`, `ac130f3`; sonuç [windows.md](../docs/windows.md#geniş-pencere-düzeni).) Win+V'de kopyalanan parola yok; Teams/Discord ya da Xbox Game Bar kaydında pencere siyah; Hello açılışı; Win+L kilidi.
- [x] **Adım 3:** (2026-11-30: veri klasöründe ve profil çalıştırmasının çıktısında jeton öneki `1//0`, `ya29.`, deneme parolaları, ana parola ve e-posta yok; yenileme jetonu yalnızca `device_secrets`'te şifreli.) Bellek ve günlük taraması: `flutter run --release` çıktısında ve `%APPDATA%` altındaki dosyalarda jeton, e-posta, parola yok (`Select-String` ile deneme kaydının parolası ve jeton öneki `1//` aranır).
- [x] **Adım 4:** (2026-11-30: Windows'ta 20 dosya, Android 37'de bütün dosyalar ve cihaz betikleri geçti.) Bütün entegrasyon testleri Windows'ta ve Android 37 emülatöründe GEÇER.
- [x] **Adım 5:** (2026-11-30: 12 bulgu düzeltildi, `4181b88` ve öncesi.) Taze, yüksek çabalı bir alt ajanla bütün dalın son incelemesi (proje sahibine önceden söylenir); bulgular düzeltilir, ilgili testler eklenir.
- [ ] **Adım 6:** #9 güncellenir; commit: `test(windows): gerçek kullanıcı yolu ve son inceleme`.

### Görev 14: Store'a gönderme ve birleştirme (Faz 1 ve 2'den sonra)

- [x] **Adım 1 (proje sahibi):** Partner Center bireysel hesabı ve "KeyKey" adının ayrılması; Store'un verdiği paket kimliği ve yayıncı `AppxManifest.xml.in`'e işlenir (bu kimlikler gizli değildir). 2026-12-01: ad ayrıldı (Store ID `9N6RL9152D21`); kimlik `KEYKEY_MSIX_*` değişkenlerinde.
- [x] **Adım 2 (proje sahibi):** Google Cloud'da `KeyKey Windows` masaüstü istemcisi (ya da denemenin adı değişir); sırlar `gh secret set` ile.
- [ ] **Adım 3:** Faz 2 `main`'e birleşince `main` bu dala alınır; PR "Faz 3: Windows sürümü", gövdede `Closes #9`; bütün kontroller (bekleyen yok) yeşilse `gh pr merge --merge --author-email 184309740+audrq@users.noreply.github.com`.
- [x] **Adım 4:** `v1.15.0` etiketi, taslak yayında AAB, MSIX ve kurucu; proje sahibi MSIX'i Partner Center'a yükler, Store sayfasını `resources/microsoft-store/`'dan doldurur. 2026-12-01: ilk gönderim sertifikaya gönderildi (onaydan hemen sonra yayın). 2026-12-03: sertifikadan geçti, Store'da yayında. 2026-12-04: Store'daki 1.15.0 Drive'a bağlanamadı (sırlarda BOM); `v1.15.1` aynı gün çıktı, MSIX Partner Center'a yüklendi ve sertifikaya gönderildi.
- [ ] **Adım 5:** Store'dan kurulan sürümle proje sahibinin telefonu arasında Drive eşitlemesi (fazın bitiş koşulu); faz sonu temizliği.
