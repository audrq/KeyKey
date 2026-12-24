# Store sayfası: Türkçe (tr-TR)

Partner Center → KeyKey → Gönderim → **Mağaza listelemeleri** → Türkçe. Varsayılan dil Türkçe, çeviri İngilizce ([`aciklama-en.md`](aciklama-en.md)). Store'un sınırları alanların yanında. Play'deki gibi üstünlük iddiası ("en iyi"), başka uygulamaların adlarını anahtar kelime diye sıralamak ve emoji yığını yok.

## Ürün adı

KeyKey

## Açıklama (en çok 10.000 karakter)

```text
KeyKey parolalarını ve iki adımlı doğrulama kodlarını bilgisayarında ve telefonunda, şifreli olarak tutar. Hesap yok, KeyKey'in sunucusu yok, reklam ve analitik yok. İnternete yalnızca senin açtığın özellikler çıkar.

TELEFONUNLA AYNI KASA
• Android'deki KeyKey'le aynı kasa: Google Drive ya da kendi WebDAV sunucun (Nextcloud, ownCloud) üzerinden uçtan uca şifreli senkron
• Yeni bilgisayarı senkrondan kur, ana parolanla aç
• Kasa ana parolanla şifreli gider; ne Google ne de sunucu içeriğini okuyabilir

PAROLALAR
• Kayıt ekleme, düzenleme ve arama; klasörler, sık kullanılanlar, çöp kutusu, özel alanlar
• Parola üretici ve güç ölçer; zayıf ve tekrar eden parolaları gösteren rapor
• İsteğe bağlı sızıntı kontrolü (Have I Been Pwned): parolanın kendisi değil, özetinin ilk 5 karakteri gider
• Banka kartları ve güvenli notlar

HER PROGRAMDA DOLDURMA
• Tarayıcıda ya da Steam, Discord gibi bir programda giriş kutusuna tıkla, Ctrl+Shift+L'ye bas: KeyKey o site ya da program için kayıtlarını önerir
• Enter kullanıcı adını ve parolayı yazar; Alt+K kayda bağlı 2FA kodunu yazar. Parola panoya girmez
• Önce e-posta, sonra parola isteyen girişlerde doğru kutuya doğru bilgiyi yazar
• Pencereyi kapatınca KeyKey saatin yanındaki simgelere iner, kısayol çalışmaya devam eder

2FA KODLARI
• TOTP, HOTP ve Steam Guard kodları
• Ekrandaki QR kodunu Win+Shift+S ile seç, panodan ekle; ya da görsel dosyasından
• Google Authenticator, Aegis ve 2FAS'tan aktarım

WINDOWS'TA GÜVENLİK
• Windows Hello ile açma
• Kopyalanan parola pano geçmişine ve bulut panosuna girmez, 30 saniye sonra silinir
• KeyKey penceresi ekran görüntüsünde ve ekran paylaşımında görünmez
• KeyKey gizlenince ya da seçtiğin süre (5-60 dakika) sonra kasa kendiliğinden kilitlenir; Windows Hello yalnızca KeyKey'i kullanmak istediğinde sorulur
• Windows kilitlenince, ekran kapanınca ve uykuda kasa hemen kilitlenir

KULLANIM
• Geniş pencerede liste ve ayrıntı yan yana
• Klavye kısayolları: Ctrl+F arama, Ctrl+N yeni kayıt, Ctrl+L kilit, Ctrl+C parola, Ctrl+B kullanıcı adı
• Şifreli yedek ve seçtiğin klasöre otomatik yedek
• Bitwarden, KeePass (.kdbx), KeePassXC, Chrome ve Firefox'tan içe aktarma; ayrılmak istersen dışa aktarma
• Türkçe ve İngilizce, açık ve koyu tema

Kasadaki veriler XChaCha20-Poly1305 ile şifrelenir, ana parola Argon2id ile güçlendirilir (libsodium). Kaynak kodu açık (GPL-3.0). Passkey yalnızca Android sürümünde.

KeyKey kendi güvenlik denetiminden geçti, ama bağımsız bir denetimden geçmedi. Kasanın şifreli yedeğini düzenli al.
```

## Ürün özellikleri (her biri en çok 200 karakter, en çok 20)

- Hesapsız, sunucusuz parola yöneticisi ve 2FA
- Android'deki KeyKey'le uçtan uca şifreli senkron (Google Drive ya da WebDAV)
- Ctrl+Shift+L ile her programda ve tarayıcıda kullanıcı adı, parola ve 2FA kodu doldurma
- Windows Hello ile açma; gizlenince ya da seçtiğin süre sonra kendiliğinden kilit
- Pano geçmişine girmeyen, 30 saniyede silinen kopyalama
- Ekran görüntüsünde ve paylaşımda görünmeyen pencere
- Ekrandaki QR kodundan 2FA ekleme
- Parola üretici, güç ölçer ve parola raporu
- Bitwarden, KeePass, Chrome ve Firefox'tan içe aktarma
- Açık kaynak (GPL-3.0)

## Anahtar kelimeler (en çok 7)

parola yöneticisi, 2FA, iki adımlı doğrulama, şifre, TOTP, Windows Hello, açık kaynak

## Kısa açıklama (en çok 1000 karakter)

Hesapsız parola yöneticisi ve 2FA. Telefonundaki KeyKey'le isteğe bağlı, uçtan uca şifreli senkron.

## Bu sürümdeki yenilikler (en çok 1500 karakter)

Partner Center → Mağaza listelemeleri → Türkçe → "Bu sürümdeki yenilikler". Her gönderimde güncellenir; 1.26.0 için (Store'a son gönderilen 1.24.1):

```text
• Pencere beyaz kalmasın diye: KeyKey açılırken çizimin takılıp beyaz ya da donuk kalmasına yol açabilen bir durum giderildi.
• Yedekten dönüş daha sağlam: Yedekte okunamayan tek bir kayıt varsa kalan her şey yine geri geliyor.
• Google Drive girişi daha güvenli: Google Drive'a bağlanırken tarayıcıdaki giriş adımını başka bir program ya da sayfa yarıda kesemiyor.
• Kopyaladığın parola panoda kalmıyor: 30 saniye dolduğunda başka bir program panoyu kullanıyorsa KeyKey artık vazgeçmiyor, temizleyene kadar yeniden deniyor.
• Değişikliklerin silinmiyor: Bir kaydı iki cihazda aynı anda düzenlesen de öteki cihazdaki yeni parola, kart, not ya da 2FA anahtarı korunuyor.
• Yarım kalan işlem yok: Geri yükleme, senkrona katılma ve içe aktarma ekran kapansa da tamamlanıyor.
• Büyük kasalar takılmıyor: Yüzlerce kaydın olsa da kaydırma, arama ve parola raporu akıcı; yedek hazırlanırken pencere donmuyor.
• Senkron ve yedek vazgeçmiyor: Büyük kasa yavaş bağlantıda da eşitleniyor, yazılamayan otomatik yedek yeniden deneniyor.
• Bitwarden'dan geçerken sürpriz yok: Alınmayacak parola geçmişi ve bağlı özel alanlar içe aktarmadan önce önizlemede yazıyor.
• İçe aktarma sürerken 2FA hesabına dokunsan da uygulama donmuyor.
• Ayarlar okunamazsa ekran boş kalmıyor, "Yeniden dene" düğmesi çıkıyor.
```

## Telif hakkı

© 2026 aaudraa. GPL-3.0 ile dağıtılır.
