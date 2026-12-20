# Partner Center formları

Store'a ilk gönderimde doldurulanlar. Play'deki karşılıkları [`google-play/`](../google-play/) altında; cevaplar aynı gerçeklere dayanır.

## Ürün kurulumu

| Alan | Değer |
|---|---|
| Ürün adı | KeyKey (alınmışsa yeni ad proje sahibiyle seçilir) |
| Kategori | Utilities + tools (listede Güvenlik yok) |
| Fiyat | Ücretsiz (Türkiye fiyatı 0 TL girildi); uygulama içi satın alma ve reklam yok |
| Pazarlar | Bütün pazarlar |
| Görünürlük | Herkese açık, Store'da aranabilir |
| Cihaz ailesi | Yalnızca Windows 10/11 Desktop; "gelecek cihaz ailelerine Microsoft karar versin" kapalı. Paketin `MinVersion`'ı 10.0.22000.0, yani Windows 11 |
| Gizlilik politikası | `https://audrq.github.io/KeyKey/privacy/` (Türkçe: `/gizlilik/`) |
| Web sitesi | `https://audrq.github.io/KeyKey/` |
| Destek | `https://github.com/audrq/KeyKey/issues`. Telefon ve adres alanları boş: Store sayfasında herkese açık görünürler |
| Görüntüleme modu (karma gerçeklik) | Boş |

## Paket

- Taslak GitHub yayınındaki `KeyKey-<sürüm>-windows-x64.msix` ([yayın](../docs/yayin.md)). Paket imzasızdır; Store imzalar.
- Kimlik adı, yayıncı ve yayıncının görünen adı Partner Center → Ürün yönetimi → **Ürün kimliği**'nden alınıp GitHub değişkenlerine girilir: `KEYKEY_MSIX_IDENTITY_NAME`, `KEYKEY_MSIX_PUBLISHER`, `KEYKEY_MSIX_PUBLISHER_DISPLAY_NAME`. Gizli değildir.
- **`runFullTrust` gerekçesi** (kısıtlı yetki için Store sorar): "KeyKey is a Win32 desktop app built with Flutter. Full trust is needed for Windows Hello, clipboard and window-capture protection APIs, and for writing backups to a folder the user chooses. No other restricted capability is used."

## Yaş derecelendirmesi (IARC anketi)

| Soru | Cevap | Neden |
|---|---|---|
| Uygulama türü | Uygulama (oyun değil), yardımcı program / güvenlik | |
| Şiddet, cinsellik, kaba dil, uyuşturucu, kumar | Hayır | Böyle içerik yok |
| Kullanıcılar birbiriyle iletişim kurabiliyor ya da içerik paylaşabiliyor mu | Hayır | Kullanıcılar arası iletişim yok; senkron yalnızca kişinin kendi cihazları arasında |
| Kullanıcının konumunu paylaşıyor mu | Hayır | |
| Dijital satın alma | Hayır | |
| Sınırsız internet erişimi (tarayıcı gibi) | Hayır | Bağlantılar varsayılan tarayıcıda açılır; KeyKey web sayfası göstermez |

Beklenen derece: herkes için (IARC 3+, PEGI 3).

## Ürün beyanları

| Beyan | Cevap |
|---|---|
| Kişisel bilgilere erişir, toplar ya da iletir (Properties → Privacy policy) | Evet: kullanıcının açtığı senkronda şifreli kasa kullanıcının Google Drive'ına ya da kendi sunucusuna gider; Google girişinde hesabın e-postası okunur. Gizlilik politikası adresi yukarıda. |
| Erişilebilirlik yönergelerine göre test edildi | Evet: ekran okuyucu etiketleri, dokunma hedefi ve kontrast testleri, klavyeyle gezinme ([test düzeni](../yol-haritasi.md#test-düzeni)) |
| Başka sürücüye kurulabilir | Evet |
| Verisi OneDrive otomatik yedeğine girebilir | Hayır: Android'deki gibi kasa buluta kendiliğinden yedeklenmez |
| Kayıt ve yayın (oyun klipleri) | Hayır: yalnızca oyunlar için; KeyKey penceresi ekran kaydına zaten girmez |
| Üretken yapay zekâ özelliği | Hayır |

## Ekran görüntüleri

[`ekran-goruntuleri/`](ekran-goruntuleri/) altında: geniş pencere düzeninde 1920 × 1080 PNG (Store en az 1366 × 768 ister), Türkçe ve İngilizce, örnek adlar "furkan" ve "keykey". Hangi dosyanın hangi ekran olduğu ve nasıl çekildiği oradaki README'de.

## Sertifika notu

Partner Center → **Additional Testing Information**:

```text
No account or sign-in is needed. On first launch, create any master password (at least 10 characters) to create a local vault; the app then works fully offline. Sync (Google Drive or WebDAV) is optional and not required to test any feature.
```

Ana parolanın alt sınırı `PasswordPolicy.minLength`; değişirse bu not da değişir.

## Mağaza sayfası notları

- Türkçe ve İngilizce sayfa ister: paket iki dili de bildiriyor.
- "Short title" 50 karakterlik ayrı bir alandır, boş kalır; kısa açıklama "Short description"a girer.
- Arama terimleri (anahtar kelimeler) alanı 2026-12'de formda yok; [`aciklama-tr.md`](aciklama-tr.md)'deki liste yalnızca kayıt için.
