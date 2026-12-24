# Play'e ilk yükleme ve testler

Kişisel bir Play Console hesabıyla bir uygulama doğrudan üretime çıkamaz: önce kapalı testte en az **12 test kullanıcısı 14 gün boyunca kesintisiz** katılmış olmalı, sonra Play'den üretim erişimi istenir. Bu belge o yolu sırasıyla anlatır. Anahtarlar ve AAB'nin nasıl üretildiği [yayın belgesinde](../docs/yayin.md).

## 1. Hesap

1. Play Console'da kişisel hesap aç, kayıt ücretini öde.
2. Kimlik doğrulamasını tamamla (resmî kimlik belgesi). Play ayrıca hesabın gerçek bir Android telefona eriştiğini Play Console uygulamasıyla doğrular. Bu doğrulama, Android'in geliştirici doğrulaması şartını da karşılar: Play'de yayımlanan uygulama için ayrıca bir şey yapılmaz. Paket adı (`io.github.aaudraa.keykey`) hesaba ilk yüklemeyle bağlanır.
3. Herkese açık geliştirici adı ve iletişim e-postası gir. E-posta mağazada görünür ([mağaza sayfası](magaza.md#kategori-ve-iletişim)).

## 2. Uygulamayı oluştur

1. **Uygulama oluştur:** ad "KeyKey", varsayılan dil Türkçe, uygulama, ücretsiz. Beyanları onayla.
2. [Mağaza sayfasını](magaza.md) ve [uygulama içeriği formlarını](uygulama-icerigi.md) doldur.

## 3. İlk yükleme ve uygulama imzası

1. Yükleme anahtarını oluştur: `bash resources/scripts/yukleme-anahtari-olustur.sh` ([yayın](../docs/yayin.md#yükleme-anahtarı)).
2. `v<sürüm>` etiketini it, `yayin` ortamını onayla. Taslak GitHub sürümünde imzalı `keykey-<sürüm>.aab` ve `keykey-<sürüm>-mapping.txt` çıkar.
3. Play Console → Test → **Dahili test** → Yeni sürüm. Uygulama imzası sorulduğunda **Google'ın oluşturduğu anahtarı** seç (Play App Signing). AAB'yi yükle.
4. Play Console → Test ve yayın → Uygulama bütünlüğü: yükleme sertifikasının SHA-256 özeti, GitHub'daki `KEYKEY_UPLOAD_CERT_SHA256` değişkeniyle aynı olmalı.
5. Çökme raporlarının okunması için eşleme dosyası AAB'nin içinde gelir. Play Console bir sürümde "kod karartma dosyası yok" uyarısı verirse Uygulama paketi gezgini → sürüm → İndirilenler'den `mapping.txt`'yi yükle.

Her derleme numarası (`pubspec.yaml`'da `+` sonrası) Play'e yalnızca bir kez yüklenebilir. Reddedilen ya da silinen bir yüklemenin numarası da kullanılmış sayılır.

## 4. Dahili test

Dahili test incelemeden geçmeden dakikalar içinde yayına girer, 100 kişiye kadar açılır. İlk kurulum burada denenir:

1. Test kullanıcısı olarak kendi Google hesabını ekle, katılım bağlantısını telefonda aç, KeyKey'i **Play'den** kur.
2. Telefonda bir önceki KeyKey varsa önce kaldır: imza değiştiği için Play üstüne kuramaz. Kaldırmadan önce şifreli yedek al.
3. Aşağıdaki [denetim listesini](#denetim-listesi) uygula.
4. Ön yükleme raporuna bak (Test → Ön yükleme raporu). `FLAG_SECURE` yüzünden ekran görüntüleri siyah çıkar; çökme ve erişilebilirlik uyarıları önemlidir.

## 5. Kapalı test (14 gün)

1. Test → **Kapalı test** → bir kanal oluştur, ülkeleri seç.
2. Test kullanıcılarını bir Google Grubuyla ekle ([grup ve davet metni](test-kullanicilari.md)). En az 12 kişi katılım bağlantısını açıp "Test kullanıcısı ol"a basmalı ve uygulamayı kurmalı.
3. Dahili testteki AAB'yi bu kanala yükselt ve incelemeye gönder. İlk inceleme birkaç gün sürebilir.
4. Katılımcı sayısı 14 gün boyunca 12'nin altına düşmemeli; düşerse şart sağlanmaz. Birkaç yedek test kullanıcısı eklemek iyi olur.
5. Bu sürede gelen geri bildirimler düzeltilip kapalı teste yeni sürüm olarak yüklenir.

## 6. Üretim erişimi

1. Pano → **Üretime erişim için başvur**. Play testin nasıl geçtiğini, kaç kişinin katıldığını, alınan geri bildirimleri ve uygulamanın kime yönelik olduğunu sorar. Cevaplar kısa ve somut olmalı. Hazır yanıtlar: [üretim başvurusu](uretim-basvurusu.md).
2. Erişim gelince önce Play Console → Üretim → **Ülkeler/bölgeler**'den ülkeleri seç. İlk herkese açık yayın **kademeli olamaz**, seçili ülkelerdeki herkese açılır.
3. Sürümü `kanallar=internal,alpha` ile test kanallarına yükle, denetle, sonra aynı sürümü `play-ilk-yayin.yml` ile üretime yükselt ([İlk herkese açık yayın](api-yukleme.md#ilk-herkese-açık-yayın)). Yenilikler metni alpha'daki sürümden taşınır.
4. Sonraki güncellemeler yine kademeli başlar: yayın zinciri `kanallar=production` ile %20'den yükler; sorun yoksa `play-oran.yml` ile %100'e çıkar.

## Denetim listesi

Play'den kurulan sürümde, gerçek bir telefonda:

- [ ] Kasa oluşturma, kilitleme, ana parolayla ve parmak iziyle açma
- [ ] Parola, kart ve not ekleme, arama, çöp kutusu
- [ ] 2FA: QR tarama (kamera izni), kod üretimi
- [ ] Otomatik doldurma: bir uygulamada ve Chrome'da doldurma ve kaydetme önerisi
- [ ] Passkey (Android 14 ve üstü): bir sitede oluşturma ve giriş
- [ ] Şifreli yedek alma ve geri yükleme; eski kasanın yedeğini yeni kurulumda açma
- [ ] Senkron (isteğe bağlı WebDAV sunucusuyla)
- [ ] Sızıntı kontrolü
- [ ] Ayarlar → Hakkında: sürüm `1.13.0`, gizlilik ve koşullar bağlantıları siteyi açıyor
