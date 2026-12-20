# Mağaza sayfası

Play Console → Büyüme → Mağaza varlığı → **Ana mağaza girişi**. Varsayılan dil Türkçe (`tr-TR`), çeviri İngilizce (`en-US`). Metinler ve görseller [`fastlane/metadata/android/`](../../fastlane/metadata/android/) altında. Play Console'a oradan kopyalanır, değişiklik önce orada yapılır. CI [`check-fastlane.py`](../scripts/check-fastlane.py) ile uzunlukları ve görsel boyutlarını denetler.

## Metinler

| Alan | Dosya | Sınır |
|---|---|---|
| Uygulama adı | `title.txt` | 30 karakter |
| Kısa açıklama | `short_description.txt` | 80 karakter |
| Tam açıklama | `full_description.txt` | 4000 karakter |
| Bu sürümdeki yenilikler | `changelogs/<derleme numarası>.txt` | 500 karakter |

Son güncelleme 2026-12-04: tam açıklama bölüm başlıklarında birer emojiyle, kısa açıklama iki dilde yenilendi; proje sahibi Play Console'a yapıştırıp incelemeye gönderdi.

Play'in metin kuralları: "en iyi", "1 numara" gibi üstünlük iddiaları, başka uygulamaların adlarını anahtar kelime olarak sıralamak ve emoji yığını yasak. İçe aktarma kaynaklarının (Bitwarden, KeePass, Aegis…) adları yalnızca ne yapıldığını anlatmak için geçer.

## Görseller

| Görsel | Dosya | Ölçü |
|---|---|---|
| Uygulama simgesi | `images/icon.png` | 512x512 PNG |
| Öne çıkan görsel | `images/featureGraphic.png` | 1024x500 PNG |
| Telefon ekran görüntüleri | `images/phoneScreenshots/1.png` … `7.png` | 1080x1920 PNG; Play 2-8 görüntü kabul eder |

Ekran görüntüleri ve öne çıkan görsel [`magaza-gorselleri.py`](../scripts/magaza-gorselleri.py) ile [`resources/design/magaza-ham/`](../design/magaza-ham/) altındaki emülatör görüntülerinden üretilir. Ham görüntüler 540x1200; Play uzun kenarın kısa kenarın en çok iki katı olmasını istediği için 9:16 bir zemine yerleştirilir. Görüntülerdeki örnek adlar "furkan" ve "keykey"dir; gerçek bir hesap ya da parola görünmez.

## Kategori ve iletişim

| Alan | Değer |
|---|---|
| Uygulama mı oyun mu | Uygulama |
| Kategori | Araçlar |
| Etiketler | Parola yöneticisi, Güvenlik |
| E-posta | Proje sahibinin destek adresi. Mağazada herkese açık görünür; kişisel adres yerine bu iş için açılmış bir adres kullanılır. |
| Web sitesi | `https://audrq.github.io/KeyKey/` |
| Gizlilik politikası | `https://audrq.github.io/KeyKey/gizlilik/` (İngilizce sayfa: `/privacy/`) |
| Telefon | Boş |

## Fiyat ve ülkeler

Ücretsiz, uygulama içi satın alma ve reklam yok. Bir uygulama ücretsiz yayımlandıktan sonra ücretliye çevrilemez. Ülkeler: bütün ülkeler.
