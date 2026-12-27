# Windows sürümü

Faz 3'ün tasarımı. Kasa biçimi, kayıt biçimi, yedek ve [senkron](senkron.md) (WebDAV ve [Google Drive](google-drive.md)) olduğu gibi kalır; bu belge Windows'ta neyin farklı çalıştığını, Windows'a özgü kodu ve dağıtımı anlatır. Kripto kuralları [güvenlik tasarımındadır](guvenlik-tasarimi.md); bu belge onlarla çelişemez, eklenenler aşağıdaki [Güvenlik](#güvenlik) bölümünde.

## Neden

Kullanıcı parolalarını yalnızca telefonda değil bilgisayarda da kullanıyor: bilgisayardaki tarayıcıda giriş yaparken parolayı telefondan okuyup elle yazmak zahmetli ve hataya açık. Hedef: telefondaki kasa bilgisayarda da açılsın, iki yönlü eşitlensin. Eşitleme Faz 2'nin Google Drive senkronuyla olur; aynı Cloud projesinin masaüstü istemcisinin telefonun yazdığı dosyayı gördüğü Faz 2'de denendi ([Drive, Doğrulanacaklar 4](google-drive.md#doğrulanacaklar)).

## Hedefler

- KeyKey Windows 11'de (x64) çalışır: kasa, parola, kart ve not kayıtları, klasörler, çöp kutusu, parola üretici, parola raporu, sızıntı kontrolü, 2FA kodları, yedek, içe ve dışa aktarma, ayarlar.
- **Senkron:** Google Drive ve WebDAV, Android'deki dosya biçimi ve kurallarıyla. Kullanıcı Google'a o bilgisayarda bir kez girer; sonra her açılışta kendiliğinden eşitlenir.
- **Kurulum:** "Senkrondan kur" (telefondaki kasayı bilgisayara getirme) ve yeni kasa oluşturma, ikisi de Android'deki gibi.
- **Windows Hello** ile açma; anahtar Hello'ya bağlı (yalnızca onay penceresi değil).
- **Korunan pano:** kopyalanan parola Windows pano geçmişine ve buluta gitmez, 30 saniye sonra silinir.
- **Ekran koruması:** KeyKey penceresi ekran görüntüsünde, ekran kaydında ve ekran paylaşımında görünmez. AnyDesk gibi uzaktan bağlanma araçları da ekranı yakalayarak gönderdiğinden, uzaktan bağlanan kişi KeyKey penceresini göremez (görev çubuğu önizlemesi siyahtır); bilgisayarın başındaki kişi pencereyi görür.
- **Geniş pencere düzeni:** liste ve ayrıntı yan yana, klavye kısayolları.
- **2FA eklemek için QR:** görsel dosyasından ve panodaki görselden (Win+Shift+S ile ekranın bir parçasını kesip Ctrl+V).
- **Dağıtım:** Microsoft Store (Store'un imzaladığı paket, kendiliğinden güncellenir) ve GitHub yayınında imzasız kurulum dosyası. 2026-12-07'den beri Store güncellenmiyor; süreçler kurulum dosyasıyla yürür ve 1.19.0'dan itibaren kurulum dosyası sürümü kendini uygulamanın içinden günceller ([masaüstü doldurma](masaustu-doldurma.md), "Güncelleme").
- Türkçe ve İngilizce, açık ve koyu tema, erişilebilirlik (Ekran Okuyucusu, büyük yazı, yalnızca klavyeyle kullanım).

## Hedef olmayanlar

- **Otomatik doldurma ve tarayıcı eklentisi.** Bilgisayarda parola kopyala-yapıştırla kullanılır. Eklenti ayrı ve büyük bir iştir; bu fazda yok. (Faz 7, 1.19.0: genel kısayolla doldurma geldi, [masaüstü doldurma](masaustu-doldurma.md); tarayıcı eklentisi sonraki faz.)
- **Passkey sağlayıcısı.** Windows'un passkey sağlayıcı arayüzü yeni ve sınırlı; bu fazda yok.
- **Kameradan QR.** Bilgisayarların çoğunda arka kamera yok; görsel ve pano yeterli.
- **Windows 10 ve ARM64.** Test edemediğimiz sürümü desteklemiyoruz (yol haritasındaki Android kuralının aynısı); Windows 10'un desteği Ekim 2025'te bitti.
- **Arka planda çalışma, bildirim alanı simgesi, Windows ile başlama.** Pencere kapanınca uygulama kapanır.
- **GitHub sürümünde kendiliğinden güncelleme ve güncelleme denetimi.** KeyKey kullanıcının açmadığı hiçbir ağ işi yapmaz (yol haritası, İnternet kararı). Güncelleme isteyen Store sürümünü kullanır; README ve yayın notu bunu söyler. (2026-11-19'da internet kararı değişti; Faz 7, 1.19.0: güncelleme denetimi geldi, varsayılan açık, [masaüstü doldurma](masaustu-doldurma.md).)
- **Store ve GitHub sürümünün aynı kasayı paylaşmasını tasarlamak.** Windows'un kuralı kendiliğinden belirler (Doğrulanacaklar 5): `%APPDATA%\aaudraa` önceden yoksa Store paketinin verisi Windows'un ona ayırdığı klasörde durur, varsa (GitHub sürümü önce kullanıldıysa) Store sürümü de aynı klasörü kullanır. İkisi aynı anda açılmaz (aynı adlı mutex). Kullanıcıya söylenen: biri kaldırılıp öteki kurulursa kasa yedekle ya da senkronla taşınır.
- **Taşınabilir (USB) sürüm, birden çok pencere, macOS ve Linux.**

## Karşı hedefler

Çalışsa bile başarısızlık sayılacaklar:

- Windows Hello doğrulaması olmadan Hello yuvasının açılabilmesi (örneğin Hello'yu yalnızca "evet/hayır" sorusu olarak kullanıp anahtarı diskte açıkta tutmak).
- Google yenileme jetonunun yedeğe, senkron dosyasına, günlüğe, hata mesajına ya da kasa kilitliyken okunabilecek bir yere girmesi.
- Bir eşitlemenin kullanıcı fark etmeden başka bir Google hesabına yazması ya da okuması.
- Kopyalanan parolanın Windows pano geçmişinde (Win+V) ya da bulut panosunda görünmesi.
- KeyKey'in kullanıcının açmadığı bir ağ isteği yapması (güncelleme denetimi, istatistik).
- Android sürümünün davranışının değişmesi: Android'de görünen her ekran ve her özellik aynı kalır; yayın APK denetimi yeni izin ya da kütüphane görmez.
- Windows'ta görünmeyen bir Android özelliğinin (doldurma, passkey) Windows'ta çağrılıp çökmesi.

## Yaklaşımlar

### Bilgisayarda Google'a giriş

Android'de Google girişini sistem yönetir, KeyKey hiçbir jeton saklamaz ([Drive, Yetkilendirme köprüsü](google-drive.md#yetkilendirme-köprüsü)). Windows'ta böyle bir sistem yok: Google'ın masaüstü uygulamaları için yolu, tarayıcıda giriş ve uygulamanın sakladığı bir yenileme jetonudur.

| Yaklaşım | Kazanç | Bedel |
|---|---|---|
| **1. Yenileme jetonu kasanın içinde, yalnızca bu cihazda** (seçilen) | Kullanıcı bir kez girer. Jeton kasa anahtarıyla şifreli; kasa kilitliyken kimse kullanamaz. Yedeğe ve senkron dosyasına girmez. | Veritabanına yeni bir tablo (şema 3). |
| 2. Hiçbir şey saklamamak | Saklanan kimlik bilgisi yok. | Her eşitlemede ya da her açılışta tarayıcı açılır; otomatik eşitleme imkânsız. |
| 3. Jetonu Windows'un kullanıcı şifrelemesiyle (DPAPI) saklamak | Kasadan bağımsız, basit. | Aynı Windows oturumunda çalışan her program kasa kilitliyken de jetonu çözebilir. |

**Seçim 1.** Proje sahibinin isteği "kullanıcı bir kez girsin ve hep kullansın"; 1. yol bunu kasa kilidinin arkasında yapar. Eşitleme zaten yalnızca kasa açıkken çalışıyor ([senkron, hedef olmayanlar](senkron.md#hedef-olmayanlar)).

### Windows Hello

| Yaklaşım | Kazanç | Bedel |
|---|---|---|
| **1. Hello'nun cihaz anahtarı (`KeyCredentialManager`) ile türetilen anahtarla sarmalama** (seçilen) | Kasa anahtarı ancak Hello doğrulamasından sonra çözülür; anahtar TPM'de durur. KeePassXC de Windows'ta bu yolu kullanıyor. Android'deki Keystore yuvasıyla aynı mantık. | C++ ile Windows'a özgü kod. |
| 2. `UserConsentVerifier` (yalnızca "sen misin?" penceresi) ve anahtarı DPAPI ile saklamak | Kolay. | Doğrulama anahtarın şartı değil; dosyayı okuyan biri pencereyi atlar. Android'de `local_auth`'u aynı nedenle reddettik. |

**Seçim 1.**

### Windows'a özgü kod

| Yaklaşım | Kazanç | Bedel |
|---|---|---|
| **1. Pigeon'un C++ çıktısı, Windows çalıştırıcısında C++** (seçilen) | Android'deki Kotlin köprüleriyle aynı yapı ve aynı tanım dosyası. Hello, pano, pencere ve oturum olayları zaten C++/Win32 arayüzleri. | C++ kodu yazılır ve gözden geçirilir. |
| 2. Dart'tan FFI ile doğrudan Win32 ve WinRT | C++ yok. | Hello'nun WinRT arayüzleri FFI'dan kırılgan; köprü düzeni ikiye bölünür. |

**Seçim 1.**

### Dağıtım

Proje sahibinin kararı (2026-11-30): **ikisi birden.** Store'daki sürüm kaynağın Microsoft'ça imzalandığını gösterir ve kendiliğinden güncellenir; GitHub'daki imzasız sürümü isteyen bilerek kurar.

- **Microsoft Store:** MSIX paketi, Store imzalar. Bireysel geliştirici hesabı ücretsiz.
- **GitHub:** İmzasız MSIX ancak geliştirici komutlarıyla kurulabildiği için (sıradan kullanıcıya göre değil) kullanıcı başına kurulan (yönetici izni istemeyen) bir `.exe` kurucu (Inno Setup, açık kaynak). Windows'un SmartScreen uyarısı çıkar; yayın notu "Ek bilgi → Yine de çalıştır" adımını ve dosyanın SHA-256 özetini verir. İmza sertifikası alınmaz (yıllık ücret).
  - **Elle güncelleme (1.22.0):** kurucu kurulu sürümü (`HKCU\...\Uninstall\{AppId}_is1` → `DisplayVersion`) okur. Varsa sihirbaz "KeyKey güncellemesi" olur: görev sayfası atlanır (önceki seçim kalır), tek sayfada "1.21.2 → 1.22.0", verinin yerinde kaldığı ve düğme **Güncelle** yazar; kuruluş ve bitiş sayfaları da "güncelleniyor/güncellendi" der. Aynı sürüm "Yeniden kur", daha eski sürüm önce sorulur. Açık KeyKey için `AppMutex`'in "kapatın" kutusu yerine kurucu "Güncelle"ye basılınca onu Windows'un oturum kapanışındaki gibi (`WM_QUERYENDSESSION` + `WM_ENDSESSION`) kapatır, 10 saniye bekler; kapanmazsa nasıl kapatılacağını söyler. Kurucunun dili Windows'un dilinden seçilir (`ShowLanguageDialog=auto`). Proje sahibi (2026-12-08): "sıfırdan kuruluyormuş gibi ilerliyor, güncellediğini fark ettirmemiz lazım".

## Tasarım

### Platform ayrımı

- Dart tarafında tek bir yerden okunan bir **platform yetenekleri** nesnesi (ör. `PlatformCapabilities`: `autofill`, `passkeys`, `cameraQr`, `playServices`, `windowsHello`, `desktopLockRules`…) ekranların neyi göstereceğine karar verir. Ekranlar `Platform.isWindows` diye kendisi bakmaz.
- Windows'ta görünmeyenler: otomatik doldurma kurulumu ve ayarları, passkey, kameradan QR, "normal klavye" ayarı, Android sistem ayarlarına giden bağlantılar, Google Play hizmetleri açıklaması. Android'de doldurmayla bir kayda bağlanan uygulamalar (paket adı ve imza) eşitlenen kayıtta Windows'ta da görünür ve formda kaldırılabilir; Windows'ta yeni uygulama bağlanmaz.
- Android'e özgü Pigeon arayüzleri (`AutofillApi`, `AutofillSetupApi`, `AppPackagesApi`, `PasskeyApi`, `PasskeyCryptoApi`, `DocumentApi`, `BackupFolderApi`, `DriveAuthApi`) Windows'ta hiç çağrılmaz; bunların yerine Dart'ta Windows karşılıkları ya da yetenek kapalıdır.

### Windows'a özgü kod (C++)

`windows/runner` altında, Pigeon'un C++ çıktısıyla. Her arayüz Android'dekinin aynı Dart sözleşmesini (`BiometricBridge`, `SensitiveClipboard`…) Windows'ta karşılar.

| Arayüz | Windows'ta |
|---|---|
| `BiometricApi` | Windows Hello, aşağıda. |
| `ClipboardApi` | Korunan pano, aşağıda. |
| `ImportCryptoApi` | AES-GCM ve KeePass AES-KDF Windows'un CNG'siyle (`BCrypt`), Argon2 Android'de kullanılan başvuru C kodunun aynısıyla. |
| `WebLinkApi` | `ShellExecuteW` ile yalnızca `http`/`https`. |
| Yeni: pencere ve oturum | Ekran koruması, oturum kilidi ve uyku olayları, tek örnek, panodaki görseli okuma. |
| `BrowserApi` (1.20.0) | Zen eklentisinin boru sunucusu (`browser_pipe.cpp`); köprü ayrı bir programdır: `windows/browser_host` → `keykey-tarayici.exe`, `keykey.exe`'nin yanına kurulur. Tasarım: [Zen eklentisi](tarayici-eklentisi.md). |

Dosya seçme, kaydetme ve klasör seçme `file_selector`'ın Windows uygulamasıyla (Windows'un kendi pencereleri). Otomatik yedek klasörü düz bir yol olarak (ayar kaydında, şifreli) saklanır; Android'deki kalıcı klasör izni Windows'ta gerekmez.

### Windows Hello

- **Destek:** `KeyCredentialManager::IsSupportedAsync`. Hello kurulu değilse ayar "Windows Hello bu bilgisayarda kurulu değil" açıklamasıyla kapalı görünür.
- **Açma (kasa açıkken):** `RequestCreateAsync("KeyKey-kasa", ReplaceExisting)` Hello'nun TPM'deki RSA anahtarını oluşturur (Hello doğrulaması ister). Ad sabittir: kapatırken (`deleteKey`) kasa kimliği bilinmez; kasa kimliği imzalanan veriye girer. Bedeli: aynı Windows kullanıcısında iki KeyKey kurulumu Hello'yu birlikte kullanamaz, sonra açılan öncekinin yuvasını geçersiz kılar (ana parola istenir).
- **Anahtar türetme:** Sabit meydan okuma `c = SHA-256("keykey/v1/windows-hello" ‖ vaultId)` Hello anahtarıyla imzalanır (`RequestSignAsync`, RSA PKCS#1 v1.5, SHA-256; bu imza belirlenimcidir, aynı anahtar ve aynı `c` hep aynı imzayı verir). `k = HKDF-SHA256(imza, salt = c, info = "keykey/v1/windows-hello-wrap")`, 32 bayt.
- **Sarmalama:** Android'deki gibi `AES-256-GCM(k, iv, kasa anahtarı, AD)`, AD alanları aynı (`keykey/v1/wrap`, `vaultId`, `biometric`). Sonuç mevcut `biometric_slot` tablosuna yazılır (iv 12 bayt, şifreli metin 48 bayt); veritabanı değişmez. Türetme ve AES C++'ta yapılır; Dart'a Android'deki gibi yalnızca `iv` ve şifreli metin döner, açarken kasa anahtarı.
- **Açarken:** Aynı imza yeniden istenir (Hello doğrulaması), `k` türetilir, yuva çözülür. İmza ve `k` kullanıldıktan sonra `SecureZeroMemory` ile silinir.
- **Kapatma:** Önce yuva satırı, sonra `KeyCredentialManager::DeleteAsync`. Ana parola değişince yuva değişmez (Android'deki gibi).
- **Android'den farklar** (güvenlik tasarımına yazılır):
  1. Hello her zaman **PIN'i de** kabul eder; yalnızca biyometriye sınırlanamaz. Hello PIN'i cihazın TPM'ine bağlıdır, başka cihazda işe yaramaz ve TPM art arda hatalı denemeleri kilitler. Android'deki "cihaz PIN'i kabul edilmez" kuralı Windows'ta bu yüzden geçerli değildir.
  2. Yeni parmak izi ya da yüz eklenince anahtar geçersiz olmaz (Windows'ta böyle bir ayar yok). Hello'ya yüz ekleyebilen biri zaten PIN'i biliyordur.
  3. Hello anahtarı silinir ya da Hello sıfırlanırsa yuva açılamaz: yuva silinir, ana parola istenir (Android'deki geçersiz anahtar davranışı).
  4. **Sarmalama anahtarı belleğe çıkar.** Android'de sarmalama anahtarı Keystore'dan hiç çıkmaz. Windows'ta imza ve ondan türetilen `k` her açılışta süreç belleğinde kısa süre durur ve Hello kapatılıp açılana kadar değişmez. Bir açılış sırasında belleği okuyan biri (aynı kullanıcıyla çalışan zararlı yazılım) `k`'yi alırsa, sonra Hello olmadan yuvayı açabilir. Bu, ele geçirilmiş bilgisayarın zaten tehdit modelinin dışında olmasıyla aynı sınırdır; Hello'yu kapatıp açmak `k`'yi yeniler.

### Google Drive (masaüstü)

- **Akış:** OAuth 2.0 "yüklü uygulama" yolu: tarayıcıda Google'ın giriş ve izin ekranı, dönüş `http://127.0.0.1:<rastgele port>` (yalnızca geri dönüş adresi dinlenir), PKCE (S256) ve `state`. İstenen tek kapsam yine `drive.appdata`; `access_type=offline`.
- **Hesap seçimi:** "Google hesabını seç" her seferinde `prompt=select_account consent` ile hesap listesini gösterir. "Yeniden bağlan" `login_hint` olarak kayıtlı e-postayı verir. Hesap denetimi Android'deki gibi Drive'ın `about` çağrısıyla yapılır; e-posta uyuşmazsa hiçbir dosya isteği yapılmaz ve jeton silinir.
- **Jetonlar:** Erişim jetonu yalnızca bellekte. Yenileme jetonu yeni `device_secrets` tablosunda kasa anahtarıyla şifreli (aşağıda). Her eşitleme başında erişim jetonu yoksa ya da süresi geçtiyse yenileme jetonuyla alınır. Google yenileme jetonunu reddederse (`invalid_grant`) jeton silinir, durum "Yeniden bağlan" olur; otomatik eşitleme tarayıcı açmaz.
- **Bağlantıyı kesme:** Yenileme jetonu yalnızca bu bilgisayarda silinir; Google'da iptal edilmez (`revoke` yok). Android'deki kuralın aynısı ([Drive](google-drive.md)): Android ve Windows istemcileri aynı Cloud projesinde olduğundan iptal, aynı hesabı kullanan telefonları da "Yeniden bağlan"a düşürürdü. Bütün cihazların erişimini kaldırmak isteyen kullanıcı bunu Google hesabından yapar; ekran bunu söyler.
- **İstemci kimliği:** Google Cloud'daki "Desktop app" istemcisi. Google masaüstü istemcilerinde de bir `client_secret` verir ve onun gizli sayılmadığını söyler; yine de depoya girmez (GitHub'ın gizli bilgi taraması ve gitleaks onu engeller). Derlemede `--dart-define` ile verilir: CI'da GitHub sırrından, yerelde depoya girmeyen bir dosyadan. İstemci kimliği olmadan derlenen sürümde Drive seçeneği "Bu derlemede Google Drive yok" açıklamasıyla kapalı görünür, WebDAV kalır.
- **Ağ kodu:** Masaüstü yetkilendirmesi (geri dönüş dinleyicisi, jeton ve iptal istekleri) `lib/core/network` altında tek yeni dosyada. Ağ denetim testinin izin listesine eklenir; dinleyici yalnızca `127.0.0.1`'e bağlanır, `state` değerini tutan tek dönüşü alıp kapanır (tutmayan isteğe 400 döner), 5 dakikada zaman aşımına uğrar.
- **Kilit:** Tarayıcı açılınca KeyKey yalnızca odağı kaybeder (`inactive`), kilitlenmez; Android'deki 3 dakikalık istisna gerekmez.

### Cihaza özel sırlar: `device_secrets` (şema 3)

| Alan | Not |
|---|---|
| `name` | Birincil anahtar. Şimdilik yalnızca `driveRefreshToken`. |
| `nonce`, `cipher_text` | XChaCha20-Poly1305, kasa anahtarından HKDF ile türetilen alt anahtarla; AD: `keykey/v1/device-secret`, `vaultId`, `name`. |

- Yedeğe, senkron dosyasına ve dışa aktarmaya girmez. Yedekten geri yüklemede, kasaya katılmada (kasa anahtarı değişir) ve senkron kapatılınca silinir.
- Şema 3 Android'de de gelir (tablo boş kalır); şema 2'den göç testlerle doğrulanır.

### Korunan pano

- Kopyalanan metinle birlikte panoya üç işaret yazılır: `ExcludeClipboardContentFromMonitorProcessing`, `CanIncludeInClipboardHistory = 0`, `CanUploadToCloudClipboard = 0`. Böylece metin pano geçmişine (Win+V) ve bulut panosuna girmez.
- 30 saniye sonra, pano hâlâ bizim kopyamızı taşıyorsa (`GetClipboardSequenceNumber` değişmediyse) temizlenir. Uygulama kapanırken de aynı denetimle temizlenir.
- **Sınır:** Aynı Windows oturumunda çalışan bir program panoyu o 30 saniyede okuyabilir (Android'deki "kısmen" maddesiyle aynı).

### Ekran koruması

- Pencereye `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)`: ekran görüntüsünde, ekran kaydında ve ekran paylaşımında KeyKey penceresi görünmez. Alt+Tab ve görev çubuğu önizlemesinin de gizlenip gizlenmediği denenir (Doğrulanacaklar 2); gizlenmiyorsa bilinen sınırlara yazılır.
- **Sınır:** Telefonla ekranın fotoğrafını çekmeyi ve yönetici yetkili programları engellemez.

### Kilit

- Kasa durumları, hatalı parola beklemesi ve "Arka planda kilitlenme" ayarı Android'deki gibi.
- **Windows oturumu kilitlenince** (Win+L, `WTS_SESSION_LOCK`), **ekran kapanınca** (`GUID_CONSOLE_DISPLAY_STATE`) ve **bilgisayar uykuya geçince** (`RegisterSuspendResumeNotification`) kasa her ayarda hemen kilitlenir. Bu bilgisayar gibi Modern Standby kullanan makinelerde kapak kapanınca uyku olayı gelmeyebilir; ekran ve oturum olayları bunu karşılar (Doğrulanacaklar 6).
- **Otomatik kilit (1.20.0; varsayılan 1.21.0'da değişti):** varsayılan "KeyKey gizlenince": aşağıdaki iki kural geçerlidir. "Gizlendikten 5, 15, 30 ya da 60 dakika sonra" seçilirse kasa gizlendikten o kadar sonra kilitlenir, bilgisayar kullanılsa da; pencere açıkken bilgisayar o süre kullanılmazsa (`GetLastInputInfo`) da kilitlenir ([güvenlik tasarımı](guvenlik-tasarimi.md#otomatik-kilit)). 1.20.0'da bu seçenek yalnızca bilgisayarın boşta süresini sayıyordu. Ayarın ve "Arka planda kilitlenme"nin (i) düğmesi seçenekleri anlatır.
- **Pencere simge durumuna küçültülünce** (`hidden`) "Arka planda kilitlenme" ayarı uygulanır (varsayılan: hemen).
- **Odak kaybı** (`inactive`: başka pencereye geçmek) kilitlemez; parolayı kopyalayıp tarayıcıya yapıştırmak bunu gerektirir.
- **Boşta kilidi** ("KeyKey gizlenince" kipinde, pencere açıkken): bilgisayar (yalnızca KeyKey değil) 5 dakika boşta kalınca kilitlenir (`GetLastInputInfo`, 30 saniyede bir). 1.21.0'dan önce yalnızca KeyKey penceresindeki fare ve klavye sayılıyordu; KeyKey arkada açık dururken başka programda çalışan kullanıcıya her 5 dakikada Windows Hello soruluyordu.
- **Gizlemenin bildirilmesi (1.21.0):** Flutter'ın Windows motoru X'in gizlemesini (`SW_HIDE`) `hidden` olarak bildirmiyor, yalnızca `inactive` diyor (2026-12-08, gerçek Windows'ta ölçüldü; küçültme `hidden` der). KeyKey `inactive`'de kilitlemez (Windows Hello penceresi de onu tetikler), bu yüzden 1.20.0'a kadar X ile tepsiye gizlemek kasayı hiç kilitlemiyordu. C++ pencereyi gizlediğinde (X, küçültme, kısayol kipinin bitip pencerenin gizli hâline dönmesi) `DesktopEventsApi.onWindowHidden` gönderir; arka plan kilidi buna bağlıdır, yaşam döngüsünün `hidden`'ı ile aynı gizleme tek sayılır. Sınama: `integration_test/window_hide_test.dart` (elle).
- **Hello isteği (1.21.1):** kendiliğinden kilitte Hello ekrana çıkmaz; açılışta, pencere açılınca (bildirim alanından "Aç", ikinci açılış, simge durumundan geri açma: C++ `onShowRequested`) ve kısayolla doldurma başlayınca sorulur ([güvenlik tasarımı](guvenlik-tasarimi.md#otomatik-kilit)). `--background` ile başlayan KeyKey sormaz; Dart bunu `main`'in argümanlarından öğrenir.
- Pencere kapanınca uygulama kapanır (`detached`), kasa kapanır.
- Bekleme süresinin saatleri: duvar saati ve Android'deki `CLOCK_BOOTTIME`'ın yerine uykuda da ilerleyen `GetTickCount64`.
- **Tek örnek:** İkinci kez açılırsa yeni süreç açık olan pencereyi öne getirip kapanır (adlı mutex); aynı veritabanını iki süreç kullanmaz.

### Beyaz pencere (1.26.1)

Ekran kartı sürücüsü sıfırlanınca pencere beyaz kalabilir. Pencere görünürken üst üste en az 20 denemede kare gelmezse ve ilk başarısız denemeden bu yana en az 10 saniye geçmişse KeyKey kendini yeniden başlatır. Kasa kilitli açılır. Formdaki kaydedilmemiş değişiklikler kaybolur.

KeyKey 10 dakikada en çok iki kez kendini yeniden başlatır. Sorun bu süre içinde yine olursa Windows iletisi gösterir. Oturum kilitliyken, ekran kapalıyken ya da uzak masaüstünde kendini yeniden başlatmaz.

### Geniş pencere düzeni

- **Dar pencere** (840 mantıksal pikselin altı): liste ve ayrıntı Android'deki gibi üst üste; solda 48 piksellik gezinme bölmesi kalır (1.16.0'dan beri, [windows-gorunumu.md](windows-gorunumu.md)).
- **Yalnızca Windows'ta** (platform yeteneği `wideLayout`, genişlikle birlikte): Android'de tablet ya da katlanabilir telefon 840'ın üstünde olsa da düzen değişmez; karşı hedef "Android aynı kalır" bu yüzden. Android tabletler için geniş düzen ayrı bir iştir.
- **Geniş pencere:** soldaki gezinme bölmesi (1.16.0'a kadar dar bir rayıydı; bölmenin tasarımı [windows-gorunumu.md](windows-gorunumu.md)'de); kasa ve 2FA listelerinde liste solda, seçilen kaydın ayrıntısı ve düzenleme formu sağda.
- **Klavye:** Ctrl+F arama, Ctrl+N yeni kayıt, Ctrl+L kilitle, Esc geri ya da kapat; seçili kayıtta Ctrl+C parolayı, Ctrl+B kullanıcı adını korunan panoyla kopyalar. Bütün ekranlar Tab ile gezilebilir.
- En küçük pencere boyutu 360 × 600. Pencere boyutu ve konumu kasanın dışında küçük bir dosyada (tema dosyası gibi, yalnızca sayılar) hatırlanır.

Uygulamada verilen kararlar (Görev 10):

- **Liste ve ayrıntı:** parola, kart ve not sekmelerinde. Listeden kayda tıklamak sağdaki ayrıntının yerini alır, geri yığını büyümez. Kayıt seçilmemişken sağda "Soldaki listeden bir kayıt seç." yazar.
- **Düzenleme ve yeni kayıt formları bütün pencereyi kaplar** (Android'deki gibi), sağ bölmeye açılmaz. Sağ bölmede açılsalardı listeden başka bir kayda tıklamak kaydedilmemiş değişiklikleri sormadan atardı. Form açıkken pencere daralıp genişlese de yazılanlar kalır.
- **2FA sekmesi tek bölme:** 2FA'da ayrıntı sayfası yok, kodlar zaten listede görünüyor.
- **Pencere geometrisi:** `%APPDATA%\aaudraa\KeyKey\window_geometry` (MSIX'te kasa nereye düşüyorsa oraya, Doğrulanacaklar 5) dosyasında dört tamsayı: pencerenin büyütülmemiş hâlinin sol, üst, sağ ve alt kenarı (ekran pikseli). Dosya bozuksa ya da başlık çubuğu artık hiçbir ekranda görünmüyorsa (ekran çıkarıldıysa) varsayılan boyut ve konum kullanılır. Bu bilgisayarda denendi: konum yeniden açılışta korunuyor, ekran dışı ve bozuk kayıt varsayılana dönüyor, pencere 360 × 600'ün altına küçülmüyor.
- **Klavye:** Tab sırası gezinme bölmesi (yukarıdan aşağı: ☰, + Yeni, sekmeler, Kilitle, Ayarlar), liste, sonra ayrıntı; listenin sonundan Tab başa, bölmeye döner. Fareyle bir bölmeye basmak klavye odağını oraya taşır. Esc, odak nerede olursa olsun açık ayrıntıyı kapatır. Klavyeyle gezilirken odaktaki öğe ekranda tutulur.
- **Ekran Okuyucusu** (2026-12-01, proje sahibiyle denendi): kilit ekranı, liste, ayrıntı, ray ve Ayarlar okunuyor; anahtarlar "onay kutusu, işaretli/işaretsiz" diye okunuyor ve Boşluk'la değişiyor. Bilinen sınır: Flutter'ın Windows motoru `header` işaretini başlık olarak değil "özel yer işareti" olarak iletiyor, başlık düzeyini hiç iletmiyor; başlıklar tarama modunda H ile bulunmuyor, oklarla gezerken "başlık, özel" diye okunuyor. Uygulama kodundan düzeltilemez (motor: `accessibility_bridge.cc`, `kHeader` → UIA grup).

### QR ile 2FA ekleme

- **Görselden:** `file_selector` ile PNG/JPG seçilir, mevcut görselden QR okuma yolu (`flutter_zxing`) kullanılır.
- **Panodan:** 2FA ekleme ekranında "Panodaki görseli kullan" düğmesi ve Ctrl+V. Açıklama: "Win+Shift+S ile ekrandaki QR kodunu seç, sonra buraya yapıştır." Panodaki görsel C++ köprüsüyle (`CF_DIB`/PNG) bayt olarak okunur; C++'taki ve Dart'taki kopyalar okununca silinir (Pigeon'un kendi ara kopyaları hariç). QR okununca pano, o arada değişmediyse (`GetClipboardSequenceNumber`) temizlenir. Kesilen görsel pano geçmişi açıksa Win+V'de kalır; KeyKey'in yazmadığı bir girdiyi geçmişten silemez. Açıklama metni bunu söyler (Görev 13'teki son inceleme).

### Veri yeri

- `path_provider`'ın uygulama destek klasörü: GitHub sürümünde `%APPDATA%\aaudraa\KeyKey\` (`Runner.rc`'deki şirket ve ürün adı), Store sürümünde Windows'un pakete ayırdığı klasör. Kasa (`keykey.db`), tema, koşul kabulü ve pencere dosyaları orada.
- Klasör Windows kullanıcı profilinde durur; aynı kullanıcının başka programları okuyabilir (Android'in uygulama yalıtımı yok). Koruma Android'deki gibi kayıt düzeyindeki şifrelemedir ([tehdit modeli](#güvenlik) eklemesi).

### Paketleme ve yayın

- **Sürüm:** Windows ilk kez `1.15.0` ile çıkar; Android de aynı numarayı alır (tek kod tabanı, tek değişiklik günlüğü).
- **Sıra:** Kod şimdi yazılır, ama Windows ancak Faz 1 ve Faz 2 `main`'e birleştikten sonra yayımlanır: telefonla eşitleme Android'in Play'deki 1.14.0'ına (Drive senkronu) dayanıyor; o çıkmadan Windows'un asıl işi olan eşitleme kullanıcıya ulaşmaz. Dal Faz 2'nin üstünde kalır, PR'lar 1 → 2 → 3 sırasıyla açılır. Play adımları uzarsa Windows'un erken yayımlanması ayrıca konuşulur.
- **CI:** Windows çalıştırıcısında `flutter build windows --release`; çıktıdan MSIX (Store için, imzasız yüklenir, Store imzalar) ve Inno Setup kurucusu (`KeyKey-<sürüm>-windows-x64-kurulum.exe`). İkisi de SHA-256 özetleriyle taslak GitHub yayınına girer; Store'a MSIX'i proje sahibi Partner Center'dan yükler (Android'deki AAB düzeninin aynısı).
- **MSIX kimliği:** Partner Center'da ad ayrıldıktan sonra Store'un verdiği paket adı ve yayıncı kimliği. Tam güven (`runFullTrust`) masaüstü uygulamaları için Store'un standart yetkisi; başka yetki istenmez.
- **Yayın denetimi:** Android'deki `check-release-apk.sh`'in Windows karşılığı: paketteki DLL listesi beklenen listeyle karşılaştırılır (Flutter motoru, C++ kodu olan eklentilerin `*_plugin.dll` dosyaları, libsodium, SQLite, zxing, MSVC çalışma kitaplıkları, 1.20.0'dan beri Zen eklentisinin köprüsü `keykey-tarayici.exe`; Argon2 ayrı bir DLL değil, çalıştırıcının içinde), MSIX yetkileri yalnızca `runFullTrust`.
- **MSVC çalışma kitaplıkları** (`vcruntime140.dll`, `vcruntime140_1.dll`, `msvcp140.dll`): Flutter bunları paketlemez. Kurucu bunları uygulamanın yanına koyar; MSIX'e de pakete eklenir ya da Store'un VCLibs bağımlılığıyla gelir (plan seçer).
- **SQLite** Windows'ta da depodaki kaynaktan derlenir (`pubspec.yaml`'da `windows: source`); hazır indirilen kütüphane uygulamaya girmez.
- **Store sayfası:** Türkçe ve İngilizce metinler, ekran görüntüleri, gizlilik bildirimi adresi, yaş derecelendirmesi formu cevapları `resources/microsoft-store/` altında (Play'deki `google-play/` gibi).
- **Gizlilik bildirimi ve kullanım koşulları:** Windows sürümü ve Windows'ta Google girişinin cihazda sakladığı şifreli jeton eklenir; koşullar sürümü artar.

Uygulamada verilen kararlar (Görev 11):

- **Dosyalar:** `windows/packaging/` (MSIX manifest şablonu, logolar, Inno Setup betiği), `resources/scripts/windows-paketle.ps1` (ikisini de üretir, denetler, `SHA256SUMS-windows.txt` yazar), `check-windows-release.ps1` ve testi, `windows-surum-notu.sh` (yayın notunun Windows bölümü) ve testi, `windows-msix-deneme-imza.ps1` (yalnızca yerel deneme).
- **MSVC çalışma kitaplıkları** hem kurucuda hem MSIX'te uygulamanın yanında (`InstallRequiredSystemLibraries`); Store'un VCLibs bağımlılığı kullanılmıyor, iki paket aynı dosyaları taşıyor.
- **Beklenen dosyalar:** `keykey.exe`, `flutter_windows.dll`, `libsodium.dll`, `sqlite3.dll`, `fzx.dll` (zxing), `file_selector_windows_plugin.dll`, `dartjni.dll` ve MSVC kitaplıkları. `dartjni.dll`, Android'deki `path_provider_android`'in bağımlılığı `jni` paketinden geliyor; Flutter'ın derleme kancası onu her hedefte derliyor, Windows'ta yüklenmiyor. Çıkarmak Flutter'ın yerel kütüphane listesiyle oynamak demek olduğundan pakette kalıyor, denetim listesinde açıklamasıyla duruyor. Derleme artıkları (`keykey.exp`, `keykey.lib`) pakete girmiyor.
- **Store kimliği** GitHub değişkenlerinde: `KEYKEY_MSIX_IDENTITY_NAME`, `KEYKEY_MSIX_PUBLISHER`, `KEYKEY_MSIX_PUBLISHER_DISPLAY_NAME` (Partner Center'dan sonra girilir). Yayında yoksa ya da Google masaüstü istemcisinin sırları (`GOOGLE_DESKTOP_CLIENT_ID`, `GOOGLE_DESKTOP_CLIENT_SECRET`) yoksa zincir durur; provada deneme kimliğiyle ve Drive'sız derlenir. Sırlar 2026-11-30'da `KeyKey masaüstü deneme` istemcisinden girildi; Görev 14'te `KeyKey Windows` istemcisine geçilirse yenilenir. **2026-12-04:** iki sırrın da başında U+FEFF (BOM) çıktı (Store paketindeki `app.so`'da kimlik iki baytlık metin olarak duruyordu). Store'daki 1.15.0 bu yüzden Google'a bağlanamadı; 1 Aralık'taki Drive denemesi JSON'dan yerelde derlenen sürümle yapıldığı için görülmedi. 1.15.1'de zincir sırları kırpıp biçimini denetliyor, uygulama da kırpıyor. Ders: Drive denemesi yayın zincirinin ürettiği paketle yapılır.
- **MSIX denemesi için sertifika:** kendinden imzalı sertifika kullanıcının deposundayken Windows paketi reddetti (0x800B0109, kök güvenilmiyor); imzasız paket yolu (`-AllowUnsigned`) çalıştırılabilir dosyası olan pakete izin vermiyor (0x80073D2B). Kalan tek yol sertifikayı makinenin güvenilen kişiler deposuna koymak; `windows-msix-deneme-imza.ps1` bunu bir UAC onayıyla yapar, `-Kaldir` geri alır. Deneme Görev 13'te proje sahibi başındayken yapıldı (sonucu Doğrulanacaklar 5'te).
- **Kurucu denemesi (bu bilgisayarda, 2026-11-30):** sessiz kurulum yönetici izni istemeden `%LOCALAPPDATA%\Programs\KeyKey`'e kurdu, Başlat menüsüne ekledi, uygulama açıldı; kaldırınca kurulum klasörü ve kısayol gitti, `%APPDATA%\aaudraa\KeyKey` (kasa) kaldı.

Görev 13'te verilen kararlar:

- **Metinler cihaza göre:** Uygulamada "bu telefon" diyen metinlerden iki platformda da görünenler "bu cihaz" oldu (EN "this device"): kurulum ve tanıtım, yedek, içe aktarma, sızıntı kontrolü ve senkron ekranlarının hepsi; ayarlardaki grup "Cihazlar arası". Bilgisayar da eşitlemeye katıldığından "telefonların arasında" Android'de de artık yanlıştı. Yalnızca Android'de görünen metinler (parmak izi, root, Google Play hizmetleri, otomatik doldurmada uygulama imzası) telefon demeye devam eder; kullanım koşulları zaten "telefon ya da bilgisayar" diyor, sürümü değişmedi.
- **Arka plan kilidinin açıklaması** Windows'ta ayrı (`desktopLockRules` yeteneği): süre yalnızca pencere simge durumuna küçültülünce işler, başka pencereye geçmek kilitlemez; Android metni "başka uygulamaya geçip" diyordu. Senkrona katıldıktan sonraki ileti Windows'ta parmak izi yerine Windows Hello'yu yeniden açtırır.
- **Geniş düzenin zemini:** Kabuk `Scaffold`'u saydam olduğundan ray ve ayırıcıların arkası boyanmıyordu; Windows'ta orada pencerenin temizleme rengi (siyah) görünür, açık temada ray yazıları okunmazdı. Ekran görüntüsü PNG'lerinde saydam piksel olarak yakalandı. Geniş düzen artık zemin rengiyle (`KkGlass.ground`) sarılı.
- **Son incelemeden (taze alt ajan, yüksek çaba) gelen düzeltmeler:**
  - Otomatik yedek için ağ klasörü (`\\sunucu\paylaşım`) seçilemez; ayar kaydı yalnızca sürücü harfli klasörü okur. Okunamayacak bir adres ayara hiç yazılmaz, yoksa kaydın tamamı (senkron ayarı dahil) okunamaz olurdu.
  - Ctrl+N açık bir formda çalışmaz; `go` formun "değişiklikler atılsın mı" sorusunu atlıyordu.
  - Panodan QR okununca pano, o arada değişmediyse temizlenir; DIB'in piksel uzunluğu denetlenir.
  - `ExternalActivityGate` Windows'ta erteleme yapmaz (tarayıcı ve seçici pencereyi küçültmez); 3 dakikalık sınır Google girişini kesiyordu. Giriş sürerken kasa kilitlenirse alınan izin bekletilmez ve yazılmaz; `invalid_grant` kullanıcıya hata olarak döner.
  - Klavye tuşu ve fare hareketinin dokunmama süresini yenilemesi yalnızca Windows'ta; Android'in davranışı değişmedi.
  - Senkron dosyasındaki cihaz adı Windows'ta bilgisayarın adıdır; gizlilik bildirimi bunu söyler.
  - Uzak Masaüstü oturumunda Hello "kullanılamıyor" sayılır, yuva silinmez.
  - Yayın denetimi gizli öznitelikli dosyaları da görür; ağ denetimi testi C kaynağını da tarar; yayın zinciri Inno Setup'ı imajdan alır, yoksa durur.
  - Kullanılmayan `appMatching` yeteneği kaldırıldı: Android'den gelen bağlı uygulamalar Windows'ta da görünür.
- **"Senkrondan kur"da Drive izni:** Kurulum ekranında henüz kasa yok, masaüstü izni ise kasa anahtarıyla saklanıyordu: tarayıcıda verilen izin sessizce atılıyordu (gerçek Drive denemesinde yakalandı). Kasa yokken alınan izin bellekte tutulur, klasör ve senkron dosyası onunla okunur; kasa kurulup açılınca ilk eşitlemede şifrelenip saklanır. Kasa açıkken başlayan girişte kasa kilitlenirse izin yine bekletilmez.
- **Kilit ekranında odak:** Masaüstünde "Aç"a fareyle tıklamak odağı parola kutusundan alıyordu; yanlış paroladan sonra yazılanlar kutuya girmiyordu. Odak geri verilir. Windows'ta ilk kez koşan `vault_flow_test` yakaladı.
- **Store ekran görüntüleri** ekrandan değil, uygulamanın kendi katmanından (`OffsetLayer.toImage`) bir entegrasyon testiyle çekildi: ekran korumasını kapatan ayrı bir derleme gerekmedi, görüntüler örnek verilerle 1920 × 1080.

## Proje sahibinin adımları

Her biri zamanı gelince komutları ve ekran adlarıyla ayrıca anlatılır.

1. **Google Cloud:** "Desktop app" türünde `KeyKey Windows` istemcisi (ya da mevcut `KeyKey masaüstü deneme` istemcisinin adı değiştirilir) ve JSON dosyasının bilgisayardaki yeri. Sır GitHub'a CI tarafından `gh secret set` ile girilir.
2. **Microsoft Partner Center:** bireysel geliştirici hesabı ve "KeyKey" adının ayrılması. Ad alınmışsa yeni ad o gün birlikte seçilir.
3. **Bu bilgisayarda Windows Hello** (PIN ya da yüz/parmak izi) kurulu olmalı; denemeler için.
4. **Store'a gönderme:** MSIX'in yüklenmesi ve sayfanın doldurulması. 2026-12-01'de gönderildi; sertifikadan geçti ve 2026-12-03'te [yayına girdi](https://apps.microsoft.com/detail/9N6RL9152D21).

## Doğrulanacaklar

Kod yazılmadan önce scratchpad'de atılan küçük denemelerle, bu bilgisayarda:

**2026-11-30, plan öncesi denemelerin sonucu** (PowerShell ve C# ile, atılan kod):

- Windows Hello bu bilgisayarda kurulu (`IsSupportedAsync` → `true`). Bilgisayar Modern Standby kullanıyor (`powercfg /a`: yalnızca S0 Low Power Idle).
- **2: tutuyor (yakalama kısmı).** `WDA_EXCLUDEFROMCAPTURE` verilen pencere ekran yakalamasında siyah (12,12,12) çıktı, korumasız aynı pencere kendi rengiyle (macenta) çıktı. Alt+Tab ve görev çubuğu önizlemesi Flutter penceresiyle Görev 3'te denenir.
- **3: tutuyor.** Pano geçmişi açıkken korumasız kopyalanan metin `Clipboard.GetHistoryItemsAsync` listesinde göründü, üç işaretle kopyalanan görünmedi. Denemenin geçmişte kalan metni silindi.
- 1, 4, 5 ve 6 proje sahibinin elini ya da Flutter projesini istediği için ilgili plan görevlerinde yapılır.

1. **Hello imzası belirlenimci mi:** Aynı Hello anahtarıyla aynı `c` iki kez imzalanınca (iki ayrı Hello doğrulamasıyla) aynı bayt dizisi geliyor mu. Gelmezse sarmalama tasarımı değişir ve proje sahibine söylenir.
2. **Ekran koruması:** Flutter penceresinde `WDA_EXCLUDEFROMCAPTURE`; Ekran Alıntısı Aracı, PrintScreen, Alt+Tab ve görev çubuğu önizlemesinde pencere görünmüyor mu.
3. **Pano geçmişi:** Üç işaretle kopyalanan metin Win+V'de görünmüyor mu.
4. **Yenileme jetonu:** Masaüstü istemcisiyle alınan yenileme jetonu ertesi çalıştırmada tarayıcı açmadan erişim jetonu veriyor mu; `revoke` sonrası `invalid_grant` geliyor mu.
5. **MSIX:** libsodium, SQLite ve zxing'in yerel kütüphaneleriyle derlenen uygulama MSIX içinden (deneme sertifikasıyla yerel kurulum) açılıyor mu; veri klasörü nereye düşüyor.
   **2026-11-30, Görev 13: tutuyor.** 1.15.0 MSIX'i deneme sertifikasıyla kuruldu, Başlat menüsünden açıldı. `libsodium.dll`, `sqlite3.dll` ve (görselden QR okununca) `fzx.dll` paketin klasöründen (`C:\Program Files\WindowsApps\aaudraa.KeyKey_…`) yüklendi. Proje sahibi kasa kurdu, kayıt ekledi; kopyalanan parola Win+V'de görünmedi ama yapıştırıldı; Ayarlar'dan açılan Windows Hello yeniden açılışta kasayı açtı. **Veri klasörü:** `%APPDATA%\aaudraa` önceden yoksa veri paketin klasörüne düşüyor (`%LOCALAPPDATA%\Packages\aaudraa.KeyKey_…\LocalCache\Roaming\aaudraa\KeyKey`); varsa (kurucu denemesinden kalmıştı) Store sürümü de gerçek `%APPDATA%\aaudraa\KeyKey`'i kullanıyor, yeni dosyaları da oraya yazıyor. Kılavuz ve gizlilik bildirimi buna göre düzeltildi: Store sürümünü kaldırmak kasayı yalnızca ilk durumda siler. Ardından `-Kaldir` paketi ve iki sertifikayı sildi.
6. **Uyku ve ekran olayları:** Bu bilgisayar Modern Standby kullanıyor. Kapak kapanınca, ekran kapanınca ve uykuda hangi olaylar uygulamaya geliyor; kasa her durumda kilitleniyor mu.

## Güvenlik

[Güvenlik tasarımına](guvenlik-tasarimi.md) gelecekler:

- **Tehdit modeli, Windows:** Aynı Windows kullanıcısıyla çalışan programlar kasa dosyasını okuyabilir, açıkken KeyKey'in belleğini okuyabilir ve klavyeyi dinleyebilir. Dosyanın kendisi Android'deki gibi kayıt düzeyinde şifreli olduğu için kilitliyken kopyalanan dosya ana parola olmadan açılamaz. Ele geçirilmiş bir bilgisayar (yönetici yetkili ya da aynı kullanıcıyla çalışan zararlı yazılım) kasa açıkken veya parola yazılırken korunamaz; Android'deki root yetkili cihaz maddesinin karşılığı.
- **Biyometri:** Windows Hello bölümü ve yukarıdaki üç fark.
- **Pano ve arayüz koruması:** Windows satırları.
- **Kilit:** Oturum kilidi, uyku, küçültme ve odak kaybı kuralları.
- **Senkron:** Masaüstü yetkilendirmesi, yenileme jetonu ve `device_secrets`; ağ kodu beş dosyada.
- **Bilinen sınırlar:** Hello'nun sarmalama anahtarı açılışta belleğe çıkar (yukarıdaki 4. fark); GitHub sürümü imzasız (kurulan dosyanın bizim olduğunu yalnızca SHA-256 özeti ve Store sürümü gösterir); Hello PIN'i kabul eder.

## Sürümler

- Uygulama 1.15.0 (Android ve Windows).
- Veritabanı şeması 3 (`device_secrets`). Ayar kaydı, yedek içerik sürümü ve senkron dosyası sürümü değişmez (otomatik yedek klasörünün Windows yolu ayar kaydında mevcut alanla taşınamıyorsa ayar kaydı sürümü artar; plan bunu kesinleştirir).
- Yeni Dart bağımlılıkları en aza indirilir: dosya seçici zaten var; MSIX için bir geliştirme aracı. Her yeni bağımlılık [bağımlılıklar](bagimliliklar.md) belgesine lisansıyla girer.
- Yeni araç: Inno Setup (yalnızca CI'da ve bu bilgisayarda; uygulamaya girmez).

## Testler

Cihazsız (`flutter test`, zaten bu bilgisayarda Windows'ta çalışıyor):

- **Platform yetenekleri:** Windows yeteneklerinde doldurma, passkey, kamera ve eşleştirme ekranları ve ayarları görünmüyor; Android'de hepsi görünüyor (Android görünümünü sabitleyen testler değişmeden geçer).
- **Masaüstü yetkilendirmesi** (yerel HTTP test sunucusuyla): PKCE ve `state` denetimi; yanlış `state` ve hata dönüşü; zaman aşımı; jeton yenileme; `invalid_grant` → jetonun silinmesi ve "Yeniden bağlan"; e-posta uyuşmazlığında dosya isteği yapılmaması ve jetonun silinmesi; iptal; hata mesajlarında jeton ve e-posta yok.
- **`device_secrets`:** şifreleme ve AD; yedeğe ve senkron dosyasına girmemesi; geri yüklemede, katılmada ve senkron kapatılınca silinmesi; şema 2 → 3 göçü.
- **Kilit:** oturum kilidi ve uyku olaylarının her ayarda kilitlemesi; `inactive`'in kilitlememesi; küçültmenin ayara uyması.
- **Geniş düzen:** 840 pikselin üstünde ve altında ekranlar; klavye kısayolları; Tab sırası.
- **Ağ denetimi:** beş dosya izinli.

Bilgisayarda (`flutter test integration_test -d windows`):

- Android'e özgü olmayan mevcut entegrasyon testleri Windows'ta da koşar (kurulum, kayıtlar, 2FA, yedek, WebDAV senkronu); Android'e özgü olanlar Windows'ta atlanır.
- CI'a Windows işi: biçim, analiz, birim testleri, entegrasyon testleri ve paketleme.

Elle, gerçek kullanıcı yoluyla (bu bilgisayarda):

- Windows Hello'yu açma, Hello ile açma, Hello'yu kapatma.
- Ekran görüntüsü ve ekran paylaşımında pencerenin görünmemesi; Win+V'de parolanın görünmemesi.
- **Gerçek Drive ile iki yönlü eşitleme:** Android emülatörü ve Windows uygulaması aynı deneme Google hesabıyla: Windows'ta senkrondan kurma; iki yönde kayıt ekleme, değiştirme, silme; parola değişikliği; Google hesabından izni kaldırınca "Yeniden bağlan".
- MSIX'in deneme sertifikasıyla ve `.exe` kurucunun kurulması, açılması, kaldırılması.

**Bitti sayılması için:** Store'dan kurulan KeyKey 1.15.0 bu bilgisayarda Windows Hello ile açılıyor ve proje sahibinin telefonuyla Google Drive üzerinden iki yönlü eşitleniyor; GitHub yayınındaki kurucu aynı şeyi yapıyor.
