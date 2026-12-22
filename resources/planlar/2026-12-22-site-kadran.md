# Site: kasa kadranı tasarımı

**Neden:** Uygulamanın görünümü 1.16.0'da değişti (Figtree, yumuşak ışık, kasa kadranı); site 1 Aralık'taki eski dilde kaldı (Barlow Condensed, altı aynı gri kutu). Proje sahibi: "çok sade ve eski tarz, hiç çekiciliği yok"; "böyle hareketli falan olsun, kaydırınca".

**Onaylanan tasarım (proje sahibi, 2026-12-22):** Ana sayfa bir kasa gibi açılır. Kaydırdıkça büyük kadran döner, kasa açılır, içinden telefon çıkar; bölümler ve canlı parçalar sırayla hareketlenerek gelir.

**Yaklaşımlar:** (1) Jekyll kalır, elle yazılmış CSS ve küçük bir betik (seçilen: yasal metinler Markdown'da kalır, dış kaynak yok); (2) hareket kütüphanesi (gereksiz ağırlık ve bağımlılık); (3) yalnızca renk ve yazı tipi değişikliği (istenen çekiciliği vermez).

## Kurallar

- Dış istek yok: yazı tipi, betik, görsel hepsi depodan. Takip, çerez, analiz yok.
- Betik olmadan da bütün içerik görünür ve okunur. `prefers-reduced-motion` açıkken hareket yok, son hal gösterilir.
- Yalnızca `transform` ve `opacity` hareket eder; kaydırma ele geçirilmez (tekerlek ve dokunma doğal kalır).
- Açık ve koyu tema; Türkçe `/`, İngilizce `/en/`. 360 px'ten başlayarak yatay taşma yok.
- `gizlilik`, `kosullar`, `privacy`, `terms` sayfalarının metni ve adresi değişmez (Play ve Store bu adresleri kullanıyor).
- İddialar yalnızca bugün doğru olanlar: bağımsız denetimden geçmediği, kurucunun imzasız olduğu ve Google Play'in "Yakında" olduğu açıkça yazar.

## Ana sayfa

1. **Açılış ve kasa sahnesi:** başlık, kısa söz, İndir ve Kaynak kod düğmeleri, uygulamadaki kadranın aynısı ve turuncu ışık. Sahne yapışkan (`position: sticky`): kaydırma ilerledikçe kadran döner, ikiye ayrılıp açılır, telefon öne gelir.
2. **Özellikler:** farklı boyutta canlı parçalar: süresi akan 2FA kodu, kendini dolduran giriş kutusu, sahte uygulama uyarısı, kasa sağlığı, parola üretici, içe/dışa aktarma.
3. **Telefon ve bilgisayar:** aralarında şifreli eşitleme çizgisi.
4. **Güvenlik:** "KeyKey neyi görebilir?" ve kullanılan şifreleme.
5. **İndir:** Google Play (yakında), Microsoft Store, kurulum dosyası ve imza notu.

## Görevler

- [x] Şablon, stil, betik, varlıklar; iki dilde ana sayfa; yasal sayfalar yeni görünümde.
- [x] Telefon ve bilgisayar genişliğinde, açık ve koyu temada, hareket kapalıyken denetim.
- [x] Proje sahibine gösterildi, onayladı ve birleşti (PR #84); yayındaki sayfalar denetlendi (2026-12-22). Gerçek telefon ve Safari denenmedi.
