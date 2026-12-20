# Uygulama içeriği formları

Play Console → Politika ve programlar → **Uygulama içeriği**. Bunların hepsi ilk yayından önce doldurulur; biri eksikse sürüm incelemeye gönderilemez.

| Form | Cevap | Not |
|---|---|---|
| Gizlilik politikası | `https://audrq.github.io/KeyKey/gizlilik/` | Sayfa herkese açık olmalı, PDF ya da düzenlenebilir belge olamaz. |
| Reklamlar | Uygulamamda reklam yok | |
| Uygulama erişimi | Tüm işlevler özel erişim gerekmeden kullanılabilir | Hesap yok; inceleyici ilk açılışta kendi ana parolasını oluşturur. Aşağıdaki notu ekle. |
| İçerik derecelendirmesi | IARC anketi, kategori "Yardımcı Program, Verimlilik, İletişim veya Diğer" | Şiddet, cinsellik, kumar, uyuşturucu yok. Kullanıcılar birbirleriyle içerik paylaşmıyor, konum paylaşılmıyor, dijital satın alma yok. Beklenen sonuç: herkes için (PEGI 3, USK 0). |
| Hedef kitle | 18 ve üstü | Çocuklara yönelik değil. 18 altı seçilirse Aileler politikası devreye girer. |
| Haber uygulaması | Hayır | |
| Veri güvenliği | [Veri güvenliği formu](veri-guvenligi.md) | |
| Devlet uygulaması | Hayır | |
| Finansal özellikler | Uygulamamda finansal özellik yok | Kart bilgisi yalnızca kullanıcının kendi kasasında saklanıp formlara doldurulur; ödeme, bankacılık, kredi ya da kripto para hizmeti yok. |
| Sağlık | Sağlık özelliği yok | |
| Reklam kimliği | Hayır, reklam kimliği kullanılmıyor | Manifest'te `AD_ID` izni yok. |
| Tacirlik durumu (AB) | Tacir değil | Ücretsiz, reklamsız, kişisel hesapla yayımlanan açık kaynak proje. "Tacir" seçilirse adres ve telefon AB'de mağazada herkese açık görünür. |
| Hizmet şartları | `https://audrq.github.io/KeyKey/kosullar/` | İngilizcesi `/terms/`. |

Mağaza girişinin "Yorum" adımında **yapay zekâyla üretilmiş öğe beyanı** sorulur: **Öğeleri etiketleme**. Ekran görüntüleri emülatörde çekilmiş gerçek ekranlar, simge ve öne çıkan görsel betikle çizildi. Mağaza açıklamasında yapay zekâdan söz edilmez (proje sahibinin kararı, 2026-12-01). Uygulamanın kendisinde üretken yapay zekâ özelliği yok.

Play Console 2026-12-01'de formları bu sırayla sordu: gizlilik politikası, oturum açma (uygulama erişimi), reklamlar, içerik derecelendirmesi, hedef kitle, veri güvenliği, reklam kimliği, resmi kurum uygulamaları, finansal özellikler, sağlık, tacirlik durumu ve hizmet şartları.

## Uygulama erişimi notu (İngilizce)

> No account or login is needed. On first launch, accept the terms and create a master password of your choice; every feature is then available. Sync is optional and uses the reviewer's own WebDAV server (e.g. Nextcloud); KeyKey has no server of its own. Screenshots are black because the app sets FLAG_SECURE to protect passwords.
