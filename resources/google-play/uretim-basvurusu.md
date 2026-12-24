# Üretim erişimi başvurusu

Play Console → Pano → **Üretime erişim için başvur** formu için hazırlanan yanıtlar. Adımlar [test belgesinde](test.md#6-üretim-erişimi).

**Durum (2026-12-24):** başvuru 2026-12-22'de gönderildi (proje sahibi), üretim erişimi verildi (2026-12-23, proje sahibi bildirdi). 1.26.0 2026-12-24'te ilk herkese açık yayın olarak üretime gönderildi; Google'ın incelemesi bekleniyor.

## 1. Kapalı test

**Test kullanıcısı bulma kolaylığı:** seçenek, proje sahibinin deneyimine göre işaretlenir.

**Test kullanıcılarının katılımı**

> Testi 12 arkadaşımla yaptım. Test süresince hepsi uygulamaya arada bir girdi ama bütün özellikleri denemediler; gerçek kullanıcıların daha sık kullanmasını bekliyorum. Kasa, otomatik doldurma, 2FA ve passkey'i Play'den kurulu 1.24.1'de kendim denedim, sorun görmedim.

**Geri bildirim özeti ve nasıl toplandığı**

> Geri bildirimleri doğrudan arkadaşlarımdan aldım. Genel izlenim olumluydu, uygulama beğenildi.

## 2. Uygulama

**Hedef kitle**

> Parolalarını ve 2FA kodlarını hesap açmadan, kendi telefonunda saklamak isteyen 18 yaş ve üstü Android kullanıcıları. Özellikle gizliliğe önem verenler, açık kaynak tercih edenler ve aynı kasayı Windows'ta da kullanmak isteyenler.

**Uygulamanın sunduğu değer**

> KeyKey parolaları, 2FA kodlarını, kartları ve notları telefonda şifreli bir kasada tutar. Hesap, reklam ve takip yok. Girişleri otomatik doldurur, passkey destekler. İsteyen kasasını kendi Google Drive'ı ya da WebDAV sunucusuyla şifreli eşitler. Kodu açıktır.

**İlk yıl kurulum tahmini:** en düşük aralık.

## 3. Üretime hazırlık

**Testte yapılan değişiklikler**

> Test süresince mesaj ve yorum kutularındaki gereksiz doldurma önerilerini kaldırdım, öneriyi uygulama bazında kapatma seçeneği ekledim. Benzer alt alan adlarında sormadan doldurmayı durdurdum. Bellek yetmediğinde kilit açmada çıkan hatayı düzelttim, pil kullanımını azalttım.

**Hazır olduğuna nasıl karar verildiği**

> Kapalı testteki son sürüm 1.24.1. Otomatik testler temiz. Kendi güvenlik incelememi yaptım ve öncelikli bulguları düzelttim. Play'den kurulan sürümde kasa, otomatik doldurma, 2FA ve passkey'i kendi telefonumda denedim, sorun çıkmadı.
