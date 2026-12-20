# Faz 7: Windows'ta kısayolla doldurma — uygulama planı

> **Ajanlar için:** Bu plan proje sahibinin isteğiyle ana oturumda, görev görev uygulanır. Adımlar `- [ ]` ile işaretlenir.

**Amaç:** Windows'ta Ctrl+Shift+L ile her penceredeki giriş kutusuna KeyKey'den kullanıcı adı, parola ya da 2FA kodu yazmak; bildirim alanı, başlangıç ve kurulum dosyası için uygulama içi güncelleme.

**Mimari:** C++ çalıştırıcı kısayolu, hedef pencereyi, yazmayı, bildirim alanını ve kurucuyu yönetir; Dart'la tek bir Pigeon köprüsüyle (`DesktopApi`/`DesktopEventsApi`) konuşur. Seçim ekranı ana Flutter penceresinin geçici "hızlı doldurma" kipinde, yönlendiricinin üstünde bir katman olarak açılır; kasa kilitliyse altındaki kilit ekranı görünür. Öneri sıralaması, son seçim deposu, masaüstü ayarları ve güncelleme denetimi saf Dart'tır ve testlidir.

**Teknoloji:** Flutter 3.4x, Riverpod 3, Pigeon 30, Win32 (C++17), Inno Setup 6, `dart:io` `HttpClient`.

**Tasarım:** [`resources/docs/masaustu-doldurma.md`](../docs/masaustu-doldurma.md) (onay 2026-12-07). Kripto ve kilit kuralları [`guvenlik-tasarimi.md`](../docs/guvenlik-tasarimi.md) ile çelişemez.

## Genel kısıtlar

- Dal `faz/7-masaustu-doldurma`; commit biçimi `<tür>(<alan>): <açıklama>`, Türkçe; kod adları İngilizce.
- Sürüm `1.19.0+27`.
- Varsayılan kısayol Ctrl+Shift+L; Ctrl+Alt'lı kısayollar kabul edilmez (Türkçe klavyede AltGr).
- KeyKey Enter'a basmaz; seçimsiz yazmaz; ön pencere değiştiyse yazmaz.
- Kısayol kilit açtıktan sonra kasa en çok 2 dakika açık kalır, uzamaz; Win+L, ekran kapanması, uyku her zaman hemen kilitler.
- Son seçim deposu cihaza özel sır (`device_secrets`, ad `quick_fill_choices`), en çok 200 girdi; yedeğe ve senkrona girmez.
- Kayıt biçimi, ayar kaydı sürümü (9), yedek ve senkron dosyası sürümleri değişmez.
- Güncelleme yalnızca paketsiz kurulumda; varlık adı `KeyKey-<sürüm>-windows-x64-kurulum.exe`, adres öneki `https://github.com/audrq/KeyKey/releases/download/`, en çok 100 MB, `digest` `sha256:` ile tutmalı.
- Android'de davranış değişmez; `PlatformCapabilities.android` testleri değişmeden geçer.
- Her görevin sonunda: `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, ilgili `flutter test`; C++ değiştiyse `flutter build windows --debug`.

## Gözden geçirmede bakılacaklar

1. Kısayola basıldığında ön pencere KeyKey'in kendisi ya da masaüstüyse (hedef yok): kip açılmaz, hiçbir şey yazılmaz. Test Görev 6'da.
2. Kayıtta kullanıcı adı ya da parola boşsa: Enter yalnızca dolu olanı yazar, boş alan için Tab da gönderilmez; ikisi de boşsa düğme kapalı. Test Görev 6'da.
3. Kip açıkken kasa kilitlenirse (Win+L, uyku): kip kapanır, bekleyen yazma iptal olur. Test Görev 6'da.
4. Kısayol arka arkaya iki kez basılırsa: ikinci basış hedefi değiştirmez, açık kip öne gelir. Test Görev 6'da.
5. Güncelleme yanıtında etiket bugünkü sürümle aynı ya da küçükse, ön sürüm biçimindeyse (`v1.19.0-beta`), varlık yoksa: şerit çıkmaz. Test Görev 10'da.

---

### Görev 1: Hedef ve öneri sıralaması

**Dosyalar:**
- Oluştur: `lib/features/autofill/domain/quick_fill_target.dart`, `lib/features/autofill/domain/quick_fill_ranking.dart`
- Test: `test/features/autofill/domain/quick_fill_ranking_test.dart`

**Arayüzler:**
- Kullanır: `foldForSearch(String)` (`lib/features/vault/application/login_search.dart`), `PublicSuffixList.registrableDomain(String host)`, `LoginItem`.
- Üretir:
  - `final class QuickFillTarget { const new({required String exeName, required String title, required bool isBrowser}); String get choiceKey; }` — `exeName` küçük harfli dosya adı (`steam.exe`). `choiceKey`: uygulamada `exeName`; tarayıcıda `'$exeName|${siteTitle(title)}'`, `siteTitle` sonundaki tarayıcı ekini (` — Zen Browser`, ` - Mozilla Firefox`, ` - Google Chrome`, ` - Microsoft​ Edge`, ` - Brave`, ` - Opera`, ` - Vivaldi`; hem `-` hem `—`) atar ve `foldForSearch` uygular.
  - `const browserExeNames = {'zen.exe','firefox.exe','chrome.exe','msedge.exe','brave.exe','opera.exe','vivaldi.exe'};`
  - `final class RankedLogins { final List<LoginItem> suggested; final List<LoginItem> others; }`
  - `RankedLogins rankLogins({required QuickFillTarget target, required Iterable<LoginItem> items, required PublicSuffixList suffixes, Uint8List? lastChoiceId})` — çöp kutusundakiler hariç. `suggested`: önce `lastChoiceId`, sonra hedef sözcükleriyle (başlık ve uygulamada `.exe`'siz dosya adı; `foldForSearch`, harf-rakam dışı her şeyle bölünmüş, 3 harften kısa sözcükler atılır) kaydın adının sözcüklerinden biri ya da adreslerinin kayıt edilebilir alan adının ilk etiketi tam tutan kayıtlar, ada göre. `others`: geri kalanlar, ada göre.

- [ ] **Adım 1: Başarısız testleri yaz**

```dart
test('Zen başlığından tarayıcı eki atılır', () {
  const t = QuickFillTarget(exeName: 'zen.exe', title: 'GitHub giriş — Zen Browser', isBrowser: true);
  expect(t.choiceKey, 'zen.exe|github giris');
});
test('uygulamada anahtar dosya adıdır', () {
  expect(const QuickFillTarget(exeName: 'steam.exe', title: "Steam'de oturum aç", isBrowser: false).choiceKey, 'steam.exe');
});
test('son seçim en üstte, sonra ad ve alan adı eşleşmesi', () {
  // kayıtlar: 'Steam' (store.steampowered.com), 'Discord', 'Valve' (steampowered.com), 'Banka'
  final r = rankLogins(target: steamTarget, items: items, suffixes: psl, lastChoiceId: banka.id);
  expect(r.suggested.map(name), ['Banka', 'Steam', 'Valve']);
  expect(r.others.map(name), ['Discord']);
});
test('İ/ı farkı ve kısa sözcükler', () { /* başlık 'İNSTAGRAM' → 'Instagram' önerilir; 'ac' sözcüğü eşleşme üretmez */ });
test('çöp kutusundaki kayıt hiç gelmez', () { /* ... */ });
test('lastChoiceId kasada yoksa yok sayılır', () { /* ... */ });
```

- [ ] **Adım 2:** `flutter test test/features/autofill/domain/quick_fill_ranking_test.dart` → derleme hatasıyla düşer.
- [ ] **Adım 3:** İki dosyayı yukarıdaki imzalarla yaz.
- [ ] **Adım 4:** Aynı komut → geçer.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): hedef ve öneri sıralaması"`

### Görev 2: Son seçim deposu ve masaüstü ayarları

**Dosyalar:**
- Oluştur: `lib/features/autofill/data/quick_fill_choices.dart`, `lib/core/platform/desktop_settings.dart`
- Test: `test/features/autofill/data/quick_fill_choices_test.dart`, `test/core/platform/desktop_settings_test.dart`

**Arayüzler:**
- Kullanır: `VaultStore.readDeviceSecret/writeDeviceSecret/deleteDeviceSecret`, `DeviceSecretCipher(sodium, vaultKey, vaultId)` (`desktop_drive_auth.dart`'taki gibi; düz metin işten sonra sıfırlanır).
- Üretir:
  - `final class QuickFillChoices { new(VaultStore store, SodiumSumo sodium); Future<Uint8List?> lastFor(VaultSession s, String key); Future<void> remember(VaultSession s, String key, Uint8List loginId); Future<void> forgetLogin(VaultSession s, Uint8List loginId); static const maxEntries = 200; }` — JSON `{"v":1,"e":[{"k":..., "id": base64, "t": ms}]}`; `remember` aynı anahtarı başa taşır, 200'ü geçince en eski (`t`) düşer; okunamayan içerik boş sayılır ve üstüne yazılır.
  - `final quickFillChoicesProvider = Provider<QuickFillChoices>`.
  - `enum TypingSpeed { fast, slow }` (`slow` → 20 ms).
  - `final class DesktopSettings { const new({this.hotkey = Hotkey.defaults, this.quickFill = true, this.closeToTray = true, this.runAtStartup = false, this.typingSpeed = TypingSpeed.fast, this.checkUpdates = true, this.lastUpdateCheck, this.skippedVersion}); copyWith(...); Map<String,Object?> toJson(); static DesktopSettings fromJson(Object? json); }` — bozuk ya da eksik alan varsayılan olur (gizli değil, katı değil).
  - `final class Hotkey { const new({required int modifiers, required int virtualKey}); static const defaults = Hotkey(modifiers: ctrl|shift, virtualKey: 0x4C); static const ctrl = 0x2, alt = 0x1, shift = 0x4, win = 0x8; bool get isAllowed; String label(); }` — `isAllowed`: en az bir değiştirici, Ctrl+Alt birlikte değil, yalnız Shift değil, `virtualKey` harf/rakam/F1-F12.
  - `final class DesktopSettingsStore { new(File file); Future<DesktopSettings> load(); Future<void> save(DesktopSettings s); }` — dosya `<getApplicationSupportDirectory>/desktop_settings.json`, geçici dosyaya yazıp yeniden adlandırarak.
  - `final desktopSettingsProvider = AsyncNotifierProvider<DesktopSettingsController, DesktopSettings>` — `update(DesktopSettings Function(DesktopSettings))`.

- [ ] **Adım 1: Başarısız testleri yaz:** `remember` sonra `lastFor` aynı kimliği döner; 201. anahtarda en eski düşer; `forgetLogin` o kimliğin bütün girdilerini siler; yanlış kasa anahtarıyla okunan depo boş döner; `DesktopSettings.fromJson({'hotkey': 'bozuk'})` varsayılan kısayolu verir; `Hotkey(modifiers: ctrl|alt, virtualKey: 0x4B).isAllowed == false`; `Hotkey.defaults.label() == 'Ctrl+Shift+L'`; store kaydedip yeniden okuyunca aynı ayarlar.
- [ ] **Adım 2:** Testler düşer.
- [ ] **Adım 3:** Yaz. Kayıt kalıcı silinince (`LoginsController`'ın kalıcı silme yolu) `forgetLogin` çağrılır.
- [ ] **Adım 4:** Testler geçer.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): son seçim deposu ve masaüstü ayarları"`

### Görev 3: Masaüstü köprüsü, kısayol ve hedef (C++)

**Dosyalar:**
- Değiştir: `pigeons/platform_api.dart` (sona), `windows/runner/flutter_window.{h,cpp}`, `windows/runner/CMakeLists.txt`
- Oluştur: `windows/runner/desktop_api.{h,cpp}`, `lib/core/platform/desktop_bridge.dart`
- Üret: `dart run pigeon --input pigeons/platform_api.dart` ve `dart format lib/core/platform/platform_api.g.dart`
- Test: `test/core/platform/desktop_bridge_test.dart` (sahte `DesktopApi` ile)

**Arayüzler (Pigeon):**

```dart
class QuickFillTargetInfo { String exeName; String title; }
enum TypeResult { ok, windowChanged, elevated, keysHeld, blocked }
enum QuickFillStep { username, tab, password, text }
class TypeRequest { List<QuickFillStep> steps; String username; String password; String text; int charDelayMillis; }

@HostApi()
abstract class DesktopApi {
  bool registerHotkey(int modifiers, int virtualKey);   // false: Windows kaydetmedi
  void unregisterHotkey();
  void enterQuickFill();                                // Görev 5
  void exitQuickFill();                                 // Görev 5: pencereyi önceki durumuna döndürür
  @async TypeResult type(TypeRequest request);         // Görev 4
  void setCloseToTray(bool enabled);                    // Görev 7
  void setRunAtStartup(bool enabled);                   // Görev 7
  bool isRunAtStartup();                                // Görev 7
  bool isPackaged();                                    // GetCurrentPackageFullName
  void launchInstallerAndExit(String path);             // Görev 10
  void quit();                                          // Görev 7
}

@FlutterApi()
abstract class DesktopEventsApi {
  void onHotkey(QuickFillTargetInfo target);
  void onQuickFillFocusLost();                          // Görev 5
  void onShowRequested();                               // Görev 7: bildirim alanı "Aç" ya da ikinci açılış
  void onLockRequested();                               // Görev 7: bildirim alanı "Kilitle"
}
```

- `DesktopBridge` (Dart): `DesktopApi`'yi ve olayları saran ince sınıf; `Stream<QuickFillTarget> hotkeys`, `Stream<void> focusLost/showRequested/lockRequested`, `QuickFillTarget` Görev 1'deki türe `isBrowser = browserExeNames.contains(exeName)` ile çevrilir. `final desktopBridgeProvider = Provider<DesktopBridge?>` — Android'de `null`. `PlatformServices`'a `desktop` alanı eklenir.
- C++ `DesktopApiImpl : DesktopApi`: `RegisterHotKey(window, kHotkeyId = 0x4B4B, mods | MOD_NOREPEAT, vk)`; `OnMessage(WM_HOTKEY)`: `GetForegroundWindow`; KeyKey'in kendisi, `GetShellWindow()` ya da masaüstü (`Progman`, `WorkerW`) ise yok sayılır; kip zaten açıksa yalnızca pencere öne gelir; değilse `target_hwnd_`, `target_pid_` saklanır, `QueryFullProcessImageNameW` → dosya adı (küçük harf), `GetWindowTextW` → başlık (en çok 512) `onHotkey`'e gider.

- [ ] **Adım 1:** Sahte `DesktopApi` ile köprü testi: `onHotkey(QuickFillTargetInfo(exeName: 'zen.exe', title: 'x'))` → `hotkeys` akışında `isBrowser == true`.
- [ ] **Adım 2:** Pigeon'u çalıştır, C++ sınıfını yaz, `FlutterWindow::RegisterPlatformApis`'te kur, `MessageHandler`'da `OnMessage`'a yönlendir.
- [ ] **Adım 3:** `flutter test test/core/platform/desktop_bridge_test.dart` geçer; `flutter build windows --debug` hatasız.
- [ ] **Adım 4:** Elle: uygulamayı çalıştır, Zen ya da Notepad önde iken Ctrl+Shift+L → hata ayıklama günlüğünde hedef dosya adı ve başlık.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): kısayol ve hedef pencere köprüsü"`

### Görev 4: Yazma (C++)

**Dosyalar:** Değiştir `windows/runner/desktop_api.{h,cpp}`.

`Type(request, result)` bir iş parçacığında çalışır, sonucu ana iş parçacığına `PostMessage` ile döndürür (Windows Hello köprüsündeki gibi). Sıra (tasarım "Yazma"):
1. `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, target_pid_)` + `GetTokenInformation(TokenIntegrityLevel)`; hedefin RID'i KeyKey'inkinden büyükse `elevated`.
2. `GetAsyncKeyState` ile `VK_CONTROL`, `VK_SHIFT`, `VK_MENU`, `VK_LWIN`, `VK_RWIN` 2 saniye içinde bırakılmazsa `keysHeld` (10 ms aralıkla).
3. Ana iş parçacığında `exitQuickFill`'in yaptığı dönüş (Görev 5) ve `SetForegroundWindow(target_hwnd_)`; tutmazsa `AttachThreadInput` ile bir kez daha. 100 ms içinde `GetForegroundWindow() != target_hwnd_` ya da süreç kimliği farklıysa `windowChanged`.
4. Adımlar sırayla: `username`/`password`/`text` için her UTF-16 birimi `KEYEVENTF_UNICODE` iniş+çıkış (vekil çiftler iki birim olarak); `tab` için `VK_TAB`. Her birimden önce ön pencere denetimi (değiştiyse `windowChanged`); `SendInput` beklenenden az döndürürse `blocked`; `charDelayMillis > 0` ise aralarda `Sleep`.
5. Bitince bütün `std::wstring` tamponları `SecureZeroMemory`.

Boş alan kuralı Dart'ta (Görev 6): boş kullanıcı adı ya da parola için adım ve araya giren `tab` eklenmez.

- [ ] **Adım 1:** Yaz; `flutter build windows --debug`.
- [ ] **Adım 2: Elle deneme (bu bilgisayar):** `resources/scripts/yazma-deneme-penceresi.ps1` (yeni; WinForms'ta iki `TextBox`, kapanınca içeriği konsola yazar) aç; KeyKey'de deneme kaydı (`furkan` / `Şifre-ığüİ1!`); ilk kutuya tıklayıp kısayol + Enter → konsolda iki kutu doğru. Yönetici PowerShell'de açılan pencerede `elevated` uyarısı.
- [ ] **Adım 3:** `git commit -m "özellik(masaüstü-doldurma): hedef pencereye yazma"`

### Görev 5: Hızlı doldurma kipi ve seçim ekranı

**Dosyalar:**
- Değiştir: `windows/runner/desktop_api.cpp`, `lib/app/app.dart` (`MaterialApp.router` `builder`'ı)
- Oluştur: `lib/features/autofill/application/quick_fill_controller.dart`, `lib/features/autofill/presentation/quick_fill_overlay.dart`
- Test: `test/features/autofill/presentation/quick_fill_overlay_test.dart`, `test/features/autofill/application/quick_fill_controller_test.dart`

**Arayüzler:**
- Kullanır: `DesktopBridge`, `rankLogins`, `QuickFillChoices`, `loginsControllerProvider`, `vaultControllerProvider`.
- Üretir:
  - `sealed class QuickFillState`; `QuickFillIdle`, `QuickFillActive(QuickFillTarget target)`, `QuickFillFailed(QuickFillTarget target, TypeResult reason)`.
  - `final quickFillControllerProvider = NotifierProvider<QuickFillController, QuickFillState>`; `Future<void> fill(LoginItem item, QuickFillAction action)`, `void cancel()`.
  - `enum QuickFillAction { both, username, password, otp }`.
  - `List<QuickFillStep> stepsFor(LoginContent c, QuickFillAction a)` (saf; boş alan kuralı).
- C++ `EnterQuickFill`: `GetWindowPlacement` + görünürlük saklanır; pencere 480×420 (DPI'ya göre), çalışma alanının ortası, `HWND_TOPMOST`, `SW_SHOW` + `SetForegroundWindow`. `ExitQuickFill`: `HWND_NOTOPMOST`, saklanan yerleşim geri; önceden gizliyse `SW_HIDE`, simge durumundaysa `SW_MINIMIZE`. `WM_ACTIVATE(WA_INACTIVE)` kipteyken: yeni ön pencere KeyKey sürecine aitse ya da sınıfı Windows Hello'nunkiyse (`Credential Dialog Xaml Host`) yok sayılır, değilse `onQuickFillFocusLost`.
- Katman: `QuickFillActive` ve kasa `VaultOpen` ise yönlendiricinin üstünde tam pencere seçim ekranı; kasa kilitliyse katman çizilmez (alttaki kilit ekranı görünür), kilit açılınca katman gelir. Ekran: başlık (`l10n.quickFillTitle(appName)`), alt satır `exeName · "title"`, tarayıcıda uyarı satırı, arama kutusu (odaklı), "Önerilen" ve "Bütün kayıtlar" listeleri, ilk öneri seçili; ok tuşları, Enter (`both`), Alt+U, Alt+P, Alt+K (kayda bağlı TOTP yoksa düğme yok), Esc (`cancel`). Alt satırda düğmeler aynı işler için.
- Denetleyici kuralları: `onHotkey` → `QuickFillActive` + `enterQuickFill`; kip açıkken yeni `onHotkey` yok sayılır (C++ zaten öne getirir); kasa kilitlenince ya da `focusLost` → `cancel` (`exitQuickFill`, `QuickFillIdle`); `fill` → `remember(choiceKey, id)`, sonra `type`; sonuç `ok` değilse `QuickFillFailed` (katman kısa bir hata satırıyla yeniden görünür: `windowChanged` → "Pencere değişti, yazılmadı", `elevated`, `keysHeld`, `blocked` için ayrı metinler).

- [ ] **Adım 1: Başarısız testleri yaz:** `stepsFor` (iki alan dolu → `[username, tab, password]`; kullanıcı adı boş → `[password]`; ikisi boş → `[]` ve Enter düğmesi kapalı); denetleyici: hedefsiz kısayol yok; kip açıkken ikinci `onHotkey` durumu değiştirmez; kip açıkken kasa kilitlenince `QuickFillIdle` ve `exitQuickFill` çağrıldı; `fill` önce `remember`, sonra `type`; `windowChanged` → `QuickFillFailed`. Katman: Enter ilk öneriyi `both` ile doldurur; Alt+P `password`; Esc `cancel`; kilitli kasada katman yok.
- [ ] **Adım 2:** Testler düşer.
- [ ] **Adım 3:** Yaz; l10n anahtarları `app_tr.arb` ve `app_en.arb`'ye (`quickFill*`).
- [ ] **Adım 4:** Testler geçer; `flutter build windows --debug`; elle: Steam benzeri bir pencerede (deneme penceresi) kısayol → küçük pencere ortada, Esc → KeyKey önceki durumuna (gizli/simge/açık üçü de) döner.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): hızlı doldurma kipi ve seçim ekranı"`

### Görev 6: 2 dakikalık süre ve 2FA kodu

**Dosyalar:**
- Oluştur: `lib/features/lock/application/quick_fill_grace.dart`
- Değiştir: `lib/features/lock/presentation/auto_lock_scope.dart`, `lib/features/autofill/application/autofill_otp.dart`, `quick_fill_controller.dart`
- Test: `test/features/lock/application/quick_fill_grace_test.dart`, `test/features/lock/presentation/auto_lock_scope_test.dart` (varsa ekle), `test/features/autofill/application/autofill_otp_test.dart`

**Arayüzler:**
- `final quickFillGraceProvider = NotifierProvider<QuickFillGrace, LockInstant?>`; `static const duration = Duration(minutes: 2)`; `void start()` (zaten başlamışsa ve süresi geçmemişse dokunmaz), `bool get active` (iki saatle `LockClock.hasPassed`), `void clear()`; kasa kilitlenince `clear`.
- Denetleyici: kip açılırken kasa kilitliyse kilit açılınca `start()`; kasa açıksa ilk `fill`'de `start()`.
- `AutoLockScope`: `hidden/paused`'da `quickFillGrace.active` ise bekleme `max(ayar, kalan süre)` (kalan = 2 dk − geçen); `onShowRequested` geldiğinde (Görev 7) süre etkin, ayar `immediately` ve kip kapalıysa önce `lock()`. Oturum kilidi, ekran, uyku yolları değişmez.
- `Future<String?> linkedTotpCode({required OtpRepository otps, required Uint8List loginId, required DateTime now})` — `linkedOtpCodeForFill`'in ayardan bağımsız çekirdeği; `linkedOtpCodeForFill` bunu çağırır. Alt+K: `AppSettings.otpRequireAuth` açıksa önce bugünkü kod gösterme onayı (Windows Hello ya da ana parola) istenir; kip bu sırada kapanmaz (Görev 5'teki Hello istisnası).

- [ ] **Adım 1: Başarısız testleri yaz:** süre 1:59'da etkin, 2:01'de değil; ikinci `start()` süreyi uzatmaz; kilitlenince temizlenir; duvar saati geri alınınca etkin değil; `AutoLockScope` ayar `immediately` + süre etkin + `hidden` → kilitlenmez, kalan sürenin sonunda kilitlenir; süre etkinken `onShowRequested` → kilitlenir; `linkedTotpCode` ayar kapalıyken de kod döner, HOTP için `null`.
- [ ] **Adım 2–4:** Düşer → yaz → geçer.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): kısayoldan sonra 2 dakika ve 2FA kodu"`

### Görev 7: Bildirim alanı, X'in gizlemesi, başlangıç

**Dosyalar:**
- Oluştur: `windows/runner/tray_icon.{h,cpp}`
- Değiştir: `windows/runner/desktop_api.cpp`, `flutter_window.cpp`, `main.cpp`, `windows/packaging/keykey.iss`, `lib/core/platform/desktop_bridge.dart`, `lib/app/app.dart` (olay dinleyicileri)

- `TrayIcon`: `Shell_NotifyIconW(NIM_ADD)` uygulama simgesiyle, ipucu "KeyKey"; sağ tık menüsü Aç / Kilitle / Çık (Türkçe ya da İngilizce, Dart'ın `setTrayTexts(String open, String lock, String quit)` ile verdiği metinler — `DesktopApi`'ye eklenir); sol çift tık = Aç. `TaskbarCreated` iletisinde simge yeniden eklenir.
- `WM_CLOSE`: `close_to_tray_` ve `quitting_` değilse `SW_HIDE`, `0` döner. `WM_QUERYENDSESSION`/`WM_ENDSESSION`, `Quit()`, `LaunchInstallerAndExit` `quitting_ = true` yapar ve `DestroyWindow`.
- Aç: `onShowRequested` gönderilir, sonra `SW_SHOW`/`SW_RESTORE` + öne getirme. İkinci açılış (`main.cpp`): var olan pencereye `WM_APP + 0x4B` gönderilir, pencere bunu "Aç" gibi işler (gizli pencere de bulunur).
- `--background` (`main.cpp` komut satırı): `FlutterWindow`'a bayrak; `SetNextFrameCallback`'te `Show()` çağrılmaz.
- `SetRunAtStartup`: `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`, değer adı `KeyKey`, veri `"<GetModuleFileNameW>" --background`; paketliyse hiçbir şey yapmaz. `keykey.iss` `[Registry]`: aynı değer `Flags: uninsdeletevalue dontcreatekey` (kaldırınca silinir).
- Dart: `desktopSettingsProvider` değişince `registerHotkey`/`unregisterHotkey`, `setCloseToTray`, `setRunAtStartup` uygulanır; açılışta da. `onLockRequested` → `vaultController.lock()`.

- [ ] **Adım 1:** Köprü testi: `onLockRequested` → kasa kilitlenir; ayar değişince sahte API'de doğru çağrılar.
- [ ] **Adım 2:** Yaz; `flutter build windows --debug`.
- [ ] **Adım 3: Elle:** X → pencere gizlenir, bildirim alanında simge; kısayol hâlâ çalışır; "Aç" → (ayar Hemen) kilit ekranı; "Çık" → süreç biter; ikinci açılış gizli pencereyi gösterir; `keykey.exe --background` penceresiz başlar; başlangıç ayarı açılınca `reg query HKCU\...\Run /v KeyKey` değeri gösterir, kapatınca silinir; Windows'tan oturumu kapatma KeyKey'i bekletmez.
- [ ] **Adım 4:** `git commit -m "özellik(masaüstü-doldurma): bildirim alanı ve Windows açılınca başlama"`

### Görev 8: Ayarlar → Otomatik doldurma (Windows)

**Dosyalar:**
- Oluştur: `lib/features/autofill/presentation/desktop_quick_fill_section.dart`, `lib/features/autofill/presentation/hotkey_record_dialog.dart`
- Değiştir: `lib/features/settings/presentation/settings_screen.dart` (Android `AutofillSetupSection`'ın yanına `capabilities.quickFill` koşulu), `lib/core/platform/platform_capabilities.dart` (`quickFill`, `updateCheck` alanları; Android `false`, Windows `true`; `updateCheck` ayrıca `!isPackaged` ile)
- Test: `test/features/autofill/presentation/desktop_quick_fill_section_test.dart`, platform yetenek testleri

- Bölüm: Kısayolla doldurma anahtarı; Kısayol satırı (etiket, dokununca kayıt penceresi: basılan bileşimi gösterir, `isAllowed` değilse açıklama, kaydet → `registerHotkey` false dönerse "Windows bu kısayolu kaydedemedi, başka bir program kullanıyor olabilir"); Kapatınca bildirim alanında çalış; Windows açılınca başlat (paketliyse yok); Yazma hızı (Hızlı/Yavaş); açıklama kartı (kullanım, tahmin sınırı, yönetici pencereleri, çakışma uyarısı — tasarımdaki metin).
- [ ] **Adım 1:** Testler: Windows yeteneğinde bölüm görünür, Android'de görünmez; Ctrl+Alt+K kaydı reddedilir; `registerHotkey` false → hata metni ve eski kısayol korunur; anahtarlar ayarı değiştirir.
- [ ] **Adım 2–4:** Düşer → yaz (l10n iki dil) → geçer.
- [ ] **Adım 5:** `git commit -m "özellik(masaüstü-doldurma): Windows ayarları"`

### Görev 9: Kurulum dosyası için güncelleme denetimi

**Dosyalar:**
- Oluştur: `lib/core/network/release_client.dart`, `lib/features/settings/application/update_controller.dart`, `lib/features/home/presentation/update_banner.dart`
- Değiştir: `settings_screen.dart` (Hakkında: "Güncellemeleri denetle" anahtarı, "Şimdi denetle"), `home_screen.dart` (şerit)
- Test: `test/core/network/release_client_test.dart`, `test/features/settings/application/update_controller_test.dart`, `test/features/home/presentation/update_banner_test.dart`

**Arayüzler:**
- `final class ReleaseInfo { final String version; final Uri page; final Uri installerUrl; final String sha256; final int size; }`
- `ReleaseInfo? parseLatestRelease(Object? json, {required String currentVersion})` — `tag_name` `^v(\d+)\.(\d+)\.(\d+)$`, sürüm büyük değilse `null`; varlık adı `KeyKey-<sürüm>-windows-x64-kurulum.exe`, `browser_download_url` önek kuralı, `size <= 100*1024*1024`, `digest` `^sha256:[0-9a-f]{64}$`; biri tutmazsa `null`.
- `final class ReleaseClient { new(HttpClient Function() client); Future<ReleaseInfo?> latest(String currentVersion); Future<File> download(ReleaseInfo r, Directory dir, {void Function(double)? progress}); }` — `User-Agent: KeyKey/<sürüm>`, 15 sn zaman aşımı; indirme yönlendirmeyi yalnızca `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com` alanlarında izler; boyut aşılırsa keser; SHA-256 (`crypto`) tutmazsa ya da ilk iki bayt `MZ` değilse dosyayı siler, `UpdateVerificationException` atar.
- `UpdateController` (`AsyncNotifier<ReleaseInfo?>`): açılıştan 1 dk sonra ve 24 saatte bir (`DesktopSettings.lastUpdateCheck`), ayar kapalı ya da paketliyse hiç; `skip(version)` → `skippedVersion`; `install()` → indir, doğrula, kasayı kilitle, `launchInstallerAndExit(path)`.
- Şerit: "KeyKey {version} çıktı" · Yenilikler (yayın sayfası) · Kur · kapat (= `skip`). Kur önce onay penceresi "KeyKey kapanıp yeniden açılacak".

- [ ] **Adım 1: Başarısız testleri yaz:** 1.18.0'ın gerçek yanıtından alınmış bir fikstür (`test/fixtures/release_latest.json`) `currentVersion: '1.17.0'` ile `ReleaseInfo` verir, `'1.18.0'` ile `null`; `v1.19.0-beta`, eksik `digest`, yabancı adres, 101 MB → `null`; indirmede özet tutmazsa dosya yok ve istisna; `MZ` olmayan dosya reddedilir; denetleyici ayar kapalıyken istek atmaz, 24 saat dolmadan atmaz, atlanan sürümde şerit yok.
- [ ] **Adım 2–4:** Düşer → yaz → geçer.
- [ ] **Adım 5:** `git commit -m "özellik(güncelleme): kurulum dosyası için güncelleme denetimi"`

### Görev 10: Kurucuyu başlatma ve yeniden açılma

**Dosyalar:** Değiştir `windows/runner/desktop_api.cpp`, `windows/runner/main.cpp` (mutex tutamacı dışarıdan bırakılabilir olsun), `windows/packaging/keykey.iss`.

- `LaunchInstallerAndExit(path)`: dosyanın `%TEMP%\KeyKey-guncelleme\` altında olduğu denetlenir; tek örnek mutex'i `ReleaseMutex` + `CloseHandle`; `CreateProcessW("<path>" /SILENT /SUPPRESSMSGBOXES /NORESTART /relaunch)`; başarılıysa `quitting_ = true`, `DestroyWindow`.
- `keykey.iss`: `[Code] function InitializeSetup` — `CheckForMutexes('Local\KeyKey-io.github.aaudraa.keykey')` 10 sn boyunca 250 ms aralıkla; hâlâ açıksa sessizde `False` (kurulum yapılmaz). `[Run] Filename: "{app}\keykey.exe"; Flags: nowait; Check: IsRelaunch` (`/relaunch` parametresi varsa), ve var olan etkileşimli `postinstall` satırı aynen kalır.
- [ ] **Adım 1:** Yaz; `resources/scripts/windows-paketle.ps1` ile yerel kurucu üret.
- [ ] **Adım 2: Elle (bu bilgisayar), yayın akışına deneme kapısı eklemeden:**
  1. Yerel kurucuyu (`AppVersion=1.19.0`) kur, KeyKey'i aç.
  2. Aynı derlemeden `AppVersion=1.19.1` ile ikinci kurucu üret, `%TEMP%\KeyKey-guncelleme\` altına koy.
  3. KeyKey açıkken PowerShell'den ikinci kurucuyu `/SILENT /SUPPRESSMSGBOXES /NORESTART /relaunch` ile çalıştır: 10 saniye bekleyip kurmadan çıkmalı (Programlar listesinde sürüm 1.19.0 kalır).
  4. `integration_test/update_launch_test.dart` (CI listesine girmez, yalnızca elle): açık uygulamada `DesktopApi.launchInstallerAndExit(<ikinci kurucu>)` çağırır. Uygulama kapanır, kurulum biter, KeyKey kendiliğinden açılır; Programlar listesinde 1.19.1; kasa yerinde ve kilitli.
- [ ] **Adım 3:** `git commit -m "özellik(güncelleme): kurucuyu başlatma ve yeniden açılma"`

### Görev 11: Belgeler, sürüm ve yayın notu

**Dosyalar:** `resources/docs/guvenlik-tasarimi.md` (Windows: olmayanlar listesinden doldurma çıkar; yeni "Kısayolla doldurma" ve "Güncelleme" alt bölümleri; Otomatik kilit'e 2 dakika istisnası; bilinen sınırlar: başlıktan tahmin, kısayol çakışması, imzasız güncelleme), `resources/docs/windows.md` (olmayanlar), `resources/docs/kullanim.md` (+ EN karşılığı varsa), `resources/site/gizlilik.md` ve `privacy.md` (GitHub'a giden güncelleme isteği; sürüm ve tarih), `resources/CHANGELOG.md` (`## 1.19.0`), `resources/scripts/surum-notu.sh` (Store satırı: "Microsoft Store şimdilik güncellenmiyor" + güncelleme cümlesi), `pubspec.yaml` `version: 1.19.0+27`, `fastlane/metadata/android/{tr-TR,en-US}/changelogs/27.txt` (Android'de değişiklik yok: "Hata düzeltmeleri ve iyileştirmeler" yerine Windows'u anmayan kısa, sıcak bir metin), `resources/docs/masaustu-doldurma.md` durum satırı, yol haritası Faz 7 maddeleri.

- [ ] **Adım 1:** Yaz; `python resources/scripts/check-fastlane.py` (CI'daki) geçer.
- [ ] **Adım 2:** Bütün kontroller: biçim, `flutter analyze`, `flutter test`, `flutter build windows --release`, `resources/scripts/check-windows-release.ps1 build\windows\x64\runner\Release`.
- [ ] **Adım 3:** `git commit -m "belge(masaüstü-doldurma): güvenlik tasarımı, kılavuz, gizlilik ve 1.19.0"`

### Görev 12: Uçtan uca deneme, son inceleme, PR

- [ ] **Adım 1: Bu bilgisayarda elle tur:** Zen'de bir giriş sayfası (örnek hesap "furkan"), Steam ve Discord giriş pencereleri (yazma, Alt+U/P, Steam Guard için Alt+K), iki sayfalı giriş tek Hello ile, 2 dakika sonra yeniden Hello, Win+L'den sonra hemen kilit, yönetici penceresi uyarısı, X → bildirim alanı → kısayol, başlangıç ayarı.
- [ ] **Adım 2:** Windows'ta entegrasyon testleri (CI listesindekiler) yerelde.
- [ ] **Adım 3:** Taze bir alt ajanla (opus) bütün dalın son incelemesi; bulgular düzeltilir.
- [ ] **Adım 4:** PR (`Closes #36` yok: proje sahibinin bilgisayarında deneme ve yayın kalır), CI yeşil olunca birleştir; `v1.19.0` etiketi, onay, taslak denetimi, yayın. Proje sahibine: bu sürüme geçişi elle kurması, sonra 1.18.0 ve 1.19.0'ı Play kapalı teste yüklemesi.
