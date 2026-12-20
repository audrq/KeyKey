# KeyKey güvenlik denetimi

KeyKey'in [OWASP MASVS](https://mas.owasp.org/MASVS/) v2 kontrolleriyle karşılaştırılması. Tasarımın kendisi [güvenlik tasarımında](guvenlik-tasarimi.md), neyi kimden koruduğumuz [tehdit modelinde](guvenlik-tasarimi.md#tehdit-modeli).

Bu, projenin kendi denetimidir; bağımsız bir denetim değildir.

**Durumlar:** *Karşılanıyor*: kontrolün istediği yapılıyor ve kanıtı var. *Kısmen*: yapılıyor, ama kabul edilmiş bir sınırı var. *Kapsam dışı*: kontrol KeyKey'e uymuyor ya da bilinçli olarak uygulanmıyor; gerekçe yanında.

## Özet

| Kontrol | Konu | Durum | Gerekçe ve kanıt |
|---|---|---|---|
| MASVS-STORAGE-1 | Hassas verinin güvenli saklanması | Karşılanıyor | Kayıtlar tek tek şifreli; diskte düz metin yok. Android'in bulut yedeği kapalı. [Depolama](guvenlik-tasarimi.md#depolama) |
| MASVS-STORAGE-2 | Hassas verinin sızmasının önlenmesi | Kısmen | Günlük kaydı, bulut yedeği, pano, ekran görüntüsü ve klavye öğrenmesi kapalı ya da sınırlı. Sınır: kilitten sonra Dart belleğinde kalabilen dizeler. [Bellek](guvenlik-tasarimi.md#bellek) |
| MASVS-CRYPTO-1 | Güncel ve güçlü kriptografi | Karşılanıyor | libsodium: Argon2id, XChaCha20-Poly1305, HKDF-SHA256; passkey'lerde Android'in P-256 sağlayıcısı. Bütün rastgelelik işletim sisteminin güvenli kaynağından. [Algoritmalar](guvenlik-tasarimi.md#algoritmalar) |
| MASVS-CRYPTO-2 | Anahtar yönetimi | Karşılanıyor | Anahtar hiyerarşisi, korumalı bellek, parmak izi anahtarı Keystore'da (varsa StrongBox). [Anahtar hiyerarşisi](guvenlik-tasarimi.md#anahtar-hiyerarşisi) |
| MASVS-AUTH-1 | Uzak kimlik doğrulama | Kapsam dışı | Sunucu ve hesap yok. |
| MASVS-AUTH-2 | Yerel kimlik doğrulama | Karşılanıyor | Ana parola kasayı kriptografik olarak açar; parmak izi bir olay değil, Keystore anahtarına bağlı. [Kilit](guvenlik-tasarimi.md#kilit), [Biyometri](guvenlik-tasarimi.md#biyometri) |
| MASVS-AUTH-3 | Hassas işlemlerde ek doğrulama | Karşılanıyor | Şifresiz dışa aktarma, 2FA kodlarını gösterme (ayar açıksa), ek onayı kapatma ve parola değiştirme yeniden doğrulama ister. |
| MASVS-NETWORK-1 | Güvenli ağ trafiği | Karşılanıyor | Yalnızca kullanıcının açtığı üç yol: sızıntı kontrolü, senkron, uygulamanın sitesini doğrulama. Yalnızca HTTPS ve sistem sertifikaları; https dışı adres ve yönlendirme reddedilir; şifresiz trafik manifestte kapalı. Ağ kodu beş dosyada (sızıntı kontrolü, WebDAV, Google Drive, Windows'ta Google girişi, site doğrulaması), başka yerde olmadığını bir test denetliyor. [Sızıntı kontrolü](guvenlik-tasarimi.md#sızıntı-kontrolü) |
| MASVS-NETWORK-2 | Kimlik sabitleme | Kapsam dışı | Bilinçli: sızıntı kontrolünde ve site doğrulamasında kasa verisi gitmiyor, senkron dosyası uçtan uca şifreli; sabitleme, sertifika değişince bu özellikleri bozardı. |
| MASVS-PLATFORM-1 | Süreçler arası iletişim | Karşılanıyor | Dışa açık bileşenler sistem izinleriyle korumalı; derin bağlantı her etkinlikte kapalı (`check-release-apk.sh` denetliyor). |
| MASVS-PLATFORM-2 | WebView | Kapsam dışı | WebView kullanılmıyor. |
| MASVS-PLATFORM-3 | Arayüzün güvenliği | Kısmen | `FLAG_SECURE`, bindirme gizleme, gizli dokunuş filtresi, Android 14+ hassas pencere. Sınır: Android 11-13'te erişilebilirlik servisleri. [Arayüz koruması](guvenlik-tasarimi.md#arayüz-koruması) |
| MASVS-CODE-1 | Güncel platform sürümü | Karşılanıyor | `targetSdk` 36, `minSdk` 30 (Android 11). |
| MASVS-CODE-2 | Güncelleme zorunluluğu | Kapsam dışı | KeyKey'in sunucusu yok; güncellemeler Google Play'den gelir, güvenlik düzeltmeleri sürüm notlarında duyurulur. |
| MASVS-CODE-3 | Bilinen açığı olmayan bileşenler | Karşılanıyor | Dependabot haftalık; Play Console AAB'deki bağımlılık listesinden açıklı sürümleri uyarır. [Bağımlılıklar](bagimliliklar.md) |
| MASVS-CODE-4 | Güvenilmeyen girdinin doğrulanması | Karşılanıyor | Bütün dosya ve bağlantı okuyucuları sınırlı ve kendi hata türleriyle; rastgele bozulmuş girdiyle sınanıyor. |
| MASVS-RESILIENCE-1..4 | Platform bütünlüğü, kurcalama, analiz | Kapsam dışı | Bilinçli: açık kaynak; güvenlik kodun gizliliğine değil kriptografiye dayanıyor. R8 açık, yerel kütüphanelerde hata ayıklama bilgisi yok. |
| MASVS-PRIVACY-1..4 | Gizlilik | Karşılanıyor | Hesap, analitik, reklam ve hata raporu gönderimi yok; ağ yolları kullanıcı açınca çalışır. [Gizlilik bildirimi](https://audrq.github.io/KeyKey/gizlilik/) |

## Nasıl sınanıyor

| Denetim | Araç |
|---|---|
| Yayın derlemesinin kuralları: izinler, `allowBackup`, şifresiz trafik, derin bağlantı, R8, semboller, yayına girmemesi gereken dosyalar ve deneme değerleri | [`check-release-apk.sh`](../scripts/check-release-apk.sh); CI'da her PR'da, yayında AAB'den üretilen APK'da |
| Günlüğe kasa verisi yazılmaması | [`logcat-scan.sh`](../scripts/logcat-scan.sh) ve [`deneme-degerleri.txt`](../scripts/deneme-degerleri.txt) |
| Diskte düz metin olmaması | [`storage-scan.sh`](../scripts/storage-scan.sh) (root'lu emülatör) |
| Kilitten sonra bellekte kalanlar | [`memory-scan.sh`](../scripts/memory-scan.sh), [`memory-search.mjs`](../scripts/memory-search.mjs) |
| Dokunma korsanlığı | [`tapjacking-device-test.sh`](../scripts/tapjacking-device-test.sh) ve [saldırgan örnek uygulama](../test-apps/saldirgan/) |
| Parmak izi, pano, kamera, otomatik yedek | `*-device-test.sh` betikleri, hepsi birden [`all-device-tests.sh`](../scripts/all-device-tests.sh) |
| Ağ kodunun yalnızca izin verilen dosyalarda olması | `test/core/network/network_audit_test.dart` |
| Uygulama metinlerinin ve belgelerin "internete çıkmaz" dememesi | `test/l10n/offline_claims_test.dart` |

## Bellek

[`memory-scan.sh`](../scripts/memory-scan.sh) KeyKey sürecinin yazılabilir belleğini root'lu bir emülatörde döküp deneme değerlerini UTF-8 ve UTF-16 olarak arar; değerlerin kendisini değil, yalnızca kaç kez bulunduklarını yazar.

**Google Drive senkronu (2026-11-30, 1.14.0 hata ayıklama derlemesi, Android 16 emülatörü):** Kasa Drive'dan kuruldu, bir kayıt eklendi ve Drive'la eşitlendi; sonra kasa kilitlendi.

| Aranan | Kasa açıkken | Kilitten hemen sonra | Kilitten 2,5 dakika sonra |
|---|---|---|---|
| Ana parola | Yok | Yok | Yok |
| Ekranda yazılan kayıt parolası | 21 | 5 | 5 |
| Bağlı Google hesabının e-postası | 2 | Yok | Yok |
| Google erişim izninin başı (`ya29.`) | 7 | 5 | 5 |

İzin kodda bir eşitlemenin ötesinde tutulmaz: taşıyıcı her eşitlemede yeniden kurulur, izin o eşitleme boyunca yerel bir değişkende durur. Kilitten sonra bulunanlar toplanmamış bellek artıklarıdır (HTTP başlık tamponları, platform kanalının baytları, Java tarafındaki sonuç nesneleri); kayıt parolası gibi silindikleri garanti edilemez ([bilinen sınır 7](guvenlik-tasarimi.md#bilinen-sınırlar)). İzin en çok bir saat geçerlidir ve yalnızca KeyKey'in Drive'daki gizli klasörüne, yani zaten uçtan uca şifreli dosyalara erişir.
