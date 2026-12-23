# Tarayıcıda şifre kaydetme (Faz 9)

Takip: #47. Sürüm: 1.23.0. Önceki iş: [tarayıcı eklentisi](tarayici-eklentisi.md) (Faz 8).

## Neden

Proje sahibi (2026-12-11): "tarayıcıdan bir şifre giriyorsam kaydetmiyor, sadece doldurmayı soruyor." Android'de kaydetme önerisi var, Windows'ta yok. Bilgisayarda yeni bir siteye kayıt olan ya da şifresini değiştiren kullanıcı bugün KeyKey'i açıp kaydı elle yazmak zorunda; bu yüzden kayıtlar eksik kalıyor ve eklentinin doldurması da işe yaramıyor.

## Hedefler

1. Zen'de bir giriş, kayıt ya da şifre değiştirme formu gönderilince KeyKey, kasada aynısı yoksa sayfanın sağ üstünde küçük bir şeritle sorar.
2. Şerit tek tıkla kaydeder; aynı sitede aynı kullanıcı adlı bir kayıt varsa "Güncelle" der.
3. Kasa kilitliyse kaydetmeden önce Windows Hello sorulur; KeyKey penceresi açılmaz.
4. "Bu sitede sorma" o siteyi bir daha sormamak üzere hatırlar; Ayarlar'dan geri alınır.
5. Eklenti yeni sürümlere kendiliğinden güncellenir ([aşağıda](#eklentinin-kendini-güncellemesi)).

## Hedef olmayanlar

- Chrome, Edge ve öteki tarayıcılar; kısayolla doldurulan programlar (Steam, Discord).
- Kart, adres ve 2FA anahtarı kaydetme.
- Girişin başarılı olup olmadığını anlamaya çalışmak (yanlış şifreyle gönderilen form da sorulur; şerit kapatılabilir).
- Android'de değişiklik.

## Anti-hedefler (çalışsa bile başarısızlık sayılır)

- Her girişte soru: kasadaki şifreyle aynı olan, KeyKey'in doldurduğu ve "sorma" denen sitelerde şerit çıkmaz.
- Sayfanın şeridi okuyabilmesi, ona tıklatabilmesi ya da başka bir kaydın şifresini değiştirtebilmesi.
- Odağı çalan bir pencere: kaydetme hiçbir zaman KeyKey penceresini kendiliğinden öne getirmez.

## Yaklaşımlar

| | Nasıl | Bedeli |
| --- | --- | --- |
| **A. Sayfada şerit (seçilen)** | Eklentinin kendi çerçevesinde sağ üstte şerit: [Kaydet] [Şimdi değil] [Bu sitede sorma], "Düzenle" KeyKey penceresini açar | En az adım, tarayıcıların kendi sorusuna benzer; tıklama tuzağına karşı Faz 8'in korumaları gerekir |
| B. KeyKey penceresi | Android'deki kaydetme ekranı her gönderimde açılır | Her girişten sonra odak çalınır |
| C. Windows bildirimi | Bildirime tıklayınca kaydetme ekranı | Kolayca kaçırılır |

Proje sahibi 2026-12-11'de A'yı seçti ("Şerit olsun").

## Kullanıcının gördüğü

1. Kullanıcı Zen'de bir siteye yeni bir şifreyle giriş yapar, kayıt olur ya da şifresini değiştirir.
2. Sayfa (ya da tek sayfalık uygulamanın yeni görünümü) gelince sağ üstte şerit çıkar:

```
┌───────────────────────────────────────────────────┐
│ 🔑 KeyKey: github.com için şifre kaydedilsin mi?  │
│    furkan                                         │
│ [        Kaydet       ] [       Düzenle       ]   │
│ [     Şimdi değil     ] [   Bu sitede sorma   ]   │
└───────────────────────────────────────────────────┘
```

   Aynı sitede aynı kullanıcı adlı kayıt varsa başlık "GitHub kaydının şifresi güncellensin mi?" olur ve ilk düğme [Güncelle] olur. Şifre şeritte hiç görünmez. Kullanıcı adı sormayan formlarda (yalnızca şifre) güncellenecek kayıt eski şifreden, o yoksa sitedeki tek kayıttan bulunur ([aşağıda](#keykey-dart)).
3. **Kaydet / Güncelle:** kasa açıksa kayıt hemen yazılır, şerit "Kaydedildi" deyip 2 saniyede kapanır. Kilitliyse Hello Zen'in önünde çıkar (Faz 8'in "açmak için tıkla"sı gibi); geçilince kaydedilir. Hello yoksa ya da geçilmezse KeyKey'in küçük penceresi ana parolayı sorar, sonra kaydeder.
4. **✎ Düzenle:** KeyKey'in kaydetme penceresi açılır (Android'deki ekranın masaüstü hâli: ad, kullanıcı adı, şifre, site; var olan kayıt kartı). Kullanıcı bunu kendisi istediği için burada pencere öne gelir. Kasa kilitliyse önce kilit ekranı görünür; kayıt ekranı kasa açılınca açılır, çünkü hangi kaydın güncelleneceği ancak o zaman bilinir. Kasa 5 dakika içinde açılmazsa istek düşer ve şifre unutulur.
5. **Şimdi değil** ya da ✕: şerit kapanır, o şifre unutulur. **Bu sitede sorma:** şerit kapanır, site listeye girer.
6. Şerit 2 dakika boyunca ya da sekmede başka bir siteye geçilene kadar kalır; tıklanmazsa kendiliğinden kapanır ve şifre unutulur.

Ayarlar → Otomatik doldurma (Windows): "Yeni şifreleri kaydetmeyi öner" (varsayılan açık) ve "Sorulmayacak siteler" listesi (tek tek silinebilir).

## Nasıl çalışır

### Gönderimi yakalamak (içerik betiği)

- **Tetikler:** formun `submit` olayı (yakalama evresinde); formunda görünür bir parola kutusu olan bir düğmeye ya da `type=submit` benzeri öğeye gerçek (`isTrusted`) tıklama; görünür bir parola kutusunda gerçek Enter. Formsuz tek sayfalık uygulamalarda düğme ve Enter tetikleri yeter. Aynı form için 1 saniye içindeki ikinci tetik sayılmaz.
- **Ne alınır:** tetiğin formundaki (formsuzsa belgedeki) görünür, boş olmayan parola kutuları ve kullanıcı adı kutusu (`targets` / `usernameBefore` kuralı). Kullanıcı adı kutusu olmayan kademeli girişin parola sayfasında kullanıcı adı, aynı sekmede aynı kökende son 5 dakikada gönderilen kullanıcı adı adımından alınır (arka planda tutulur).
- **Hangi şifre:** `autocomplete="new-password"` olan kutu varsa o; yoksa iki kutu aynıysa o (kayıt ya da yeni şifre tekrarı); üç kutuda ikisi aynıysa aynı olanlar yeni, öteki eski şifre; tek kutuysa o. Belirsizse (iki farklı kutu, tekrarı yok) sorulmaz.
- **Ne gönderilir:** içerik betiği arka plana `captured` gönderir: kullanıcı adı, şifre. Köken içerik betiğinden değil `sender.url`'den, sekme ve çerçeve `sender`'dan alınır (Faz 8'deki gibi). `http` sayfalar (localhost dışında) atlanır.

### Şeridi ne zaman göstermek (arka plan)

1. Arka plan `captured`'ı sekmeye bağlı tutar (sekme başına en çok bir tane, 2 dakika). KeyKey'e hemen `offer` gönderir: köken, kullanıcı adı, şifre.
2. KeyKey yanıtı `offerState`: `skip` (ayar kapalı, site listede, kasadaki şifre aynı, `http`), `new`, `update` (kaydın adı) ya da `locked` (karşılaştırılamadı). Yanıtla birlikte geçici bir `token` gelir; şifre bundan sonra eklentide tutulmaz, KeyKey'de 2 dakika durur.
3. `skip` değilse arka plan sekmenin **en üst çerçevesine** (frameId 0) şeridi açtırır. Zamanı: sekme yeni bir sayfa yüklediyse yükleme bitince; yüklemediyse (tek sayfalık uygulama) gönderimden 1,5 saniye sonra. Sekmenin en üst kökeni artık kaydın kökeniyle aynı kayıtlı alan adında değilse (başka siteye yönlendirme) yine gösterilir, şeritte kaydın sitesi yazar.
4. Sekme kapanınca, başka bir kayıtlı alan adına iki kez geçilince ya da 2 dakika dolunca token düşer ve KeyKey'e `offerDone` gider.

### Şerit

- Faz 8'in listesiyle aynı yapı: eklentinin kendi sayfası (`save.html`) bir çerçevede, kapalı gölge kökte, popover kapta; yeri sağ üst köşe. Sayfa içeriği okuyamaz, stillendiremez. Tıklama tuzağı denetimleri (`frameIsClear`, 300 ms, `isTrusted`) aynen uygulanır.
- Şeritte yalnızca site adı, kullanıcı adı ve (güncellemede) kayıt adı durur. Bu veriler çerçeveye arka plandan gider, sayfanın DOM'una girmez.
- Düğmeler arka plana `saveAction` gönderir (`save`, `edit`, `dismiss`, `never`); arka plan bunu `token`la KeyKey'e `offerAction` olarak iletir.

### KeyKey (Dart)

- `offer` geldiğinde: ayar kapalıysa ya da köken sorulmayacak siteler listesindeyse `skip`. Kasa açıksa `matchLogins`'in web kuralıyla eşleşen kayıtlar (aynı adres ve aynı kayıtlı alan adındaki alt alan adları; Android'deki gibi) arasında `existingLoginFor` (aynı kullanıcı adı) aranır: şifresi aynıysa `skip`, farklıysa `update`, yoksa `new`. Kullanıcı adı boşsa (yalnızca şifre soran formlar) eşleşen kayıtlardan birinin şifresi aynıysa `skip` (KeyKey'in doldurduğu şifreyle giriş); değilse şifre değiştirme formundaki eski şifreyi tutan kayıt, o da yoksa sitede tek kayıt varsa o kayıt `update` olur; yoksa `new`. Kasa kilitliyse `locked` (şerit "kaydedilsin mi?" der; kararı kilit açılınca verir).
- `offerAction: save`: kilitliyse Hello (`_unlockInPlace`); sonra yeniden değerlendirir. `new` ise yeni kayıt: ad `suggestedLoginName` (alan adı, `www.` olmadan), kullanıcı adı, şifre, site `https://<host>` (Android'in `saveBindingFor` kuralı); `update` ise yalnızca şifre değişir (eski şifre kaydın geçmişine Android'deki gibi). Kilit açılınca şifre kasadakiyle aynıysa hiçbir şey yazılmaz, şeride "Zaten kayıtlı" gider. Yanıt: `saved`, `updated`, `same`, `failed`.
- `edit`: kaydetme penceresi açılır, alanlar dolu gelir. Kasa kilitliyse istek köprüde bekler ve kasa açılınca kayıtlarla yeniden eşleştirilir; 5 dakika (`editLifetime`) sonra düşer. Hello'suz kilitli kaydetme de bu yolu izler.
- `never`: köken listeye girer.
- Sorulmayacak siteler listesi kayıtlı alan adı olarak tutulur, kasaya değil Windows'un kullanıcıya bağlı şifrelemesiyle (DPAPI, `locked_site_index` gibi) ayrı bir dosyada; kasa kilitliyken de `skip` diyebilmek için.
- Kaydetme Faz 2'nin senkronuyla öteki cihazlara gider; ayrıca bir şey gerekmez.

### Mesajlar (eklenenler)

| Yön | Mesaj | İçerik |
| --- | --- | --- |
| Eklenti → KeyKey | `offer` | köken, sekme, kullanıcı adı, şifre; yanıt `offerState`: `state` (`skip`, `new`, `update`, `locked`), `token`, `site` (kayıtlı alan adı), kayıt adı |
| Eklenti → KeyKey | `offerAction` | `token`, `action` (`save`, `edit`, `dismiss`, `never`); yanıt `offerResult`: `saved`, `updated`, `same`, `failed`, `cancelled` |
| Eklenti → KeyKey | `offerDone` | `token` (şerit kapandı, şifreyi unut) |

### Eklentinin kendini güncellemesi

Proje sahibi (2026-12-11): "eklenti kendini güncellemiyor." Neden: `manifest.json`'da `update_url` yok. Mozilla'nın sitesinde listelenmeyen, GitHub'dan kurulan bir eklenti bu alan olmadan hiç güncellenmez.

- **1.22.0–1.25.2:** `browser_specific_settings.gecko.update_url`: `https://github.com/audrq/KeyKey/releases/latest/download/updates.json`. Yayın zinciri imzalı `.xpi`'nin yanına `updates.json`'ı da koyar: sürüm ve o sürümün `.xpi` bağlantısı (Firefox'un [güncelleme bildirimi](https://extensionworkshop.com/documentation/manage/updating-your-extension/) biçiminde). Eklenti o yayına girmediyse `updates.json` da girmez; Zen bir önceki yayındakini bulamaz ve günceller beklemez, sorun olmaz.
- **1.25.3 ve sonrası:** Eklenti Mozilla'nın eklenti sitesinde (addons.mozilla.org) listelenen kanalda. Listelenen eklentide `update_url` yasak olduğu için manifestten çıkarıldı; aynı sürüm numarası iki kanala birden gönderilemez, iki ayrı derleme yapılmaz. Yeni sürümler tarayıcının Mozilla'dan aldığı güncellemeyle gelir.
- Yayın zinciri `updates.json` ve `keykey-zen-<sürüm>.xpi` dosyalarını yayına koymayı sürdürür: 1.25.2 ve öncesi kurulumlar `update_url` ile bunları okuyup son sürüme geçer; o sürümde `update_url` olmadığı için sonrasını Mozilla'dan alır. Dosya adları değişmez.
- Zen günde bir denetler. 1.22.0 eklentisinde bu alan olmadığı için 1.23.0 bir kez elle kurulur; sonrası kendiliğinden.
- KeyKey, `hello`'daki eklenti sürümü kendi sürümünden eskiyse Ayarlar → Otomatik doldurma (Windows) bölümünde "Eklenti eski, güncelle" der ve indirme bağlantısını verir.

## Güvenlik

- **Sahte gönderim:** Sayfanın betiği `submit` tetikleyebilir ve kutulara istediğini yazabilir. Sonuç en kötü ihtimalle o sitenin kendi kökenine bağlı bir kaydetme sorusudur; kullanıcı tıklamadan hiçbir şey yazılmaz. Kayıt her zaman `sender.url`'nin kökenine bağlanır, sayfanın söylediği adrese değil.
- **Başka bir kaydın şifresini değiştirmek:** `update` yalnızca adresi o siteyle eşleşen kayda uygulanır: aynı adres ya da aynı kayıtlı alan adındaki bir alt alan adı (`accounts.example.com`'daki form `example.com` kaydını güncelleyebilir; Android'in kaydetme kuralı da böyle). Kayıtlı alan adı farklı olan kayıt hiçbir zaman güncellenmez. Kullanıcı adı yoksa güncellenecek kayıt eski şifreden ya da sitedeki tek kayıttan bulunur; ikisi de yoksa yeni kayıt önerilir.
- **Şeride tıklatma:** Faz 8'in tıklama tuzağı denetimleri; ayrıca şerit açıldıktan sonraki ilk 300 ms tıklama sayılmaz.
- **Şifrenin yolu:** içerik betiği → arka plan → köprü → KeyKey; eklenti şifreyi token gelince bırakır. KeyKey'de şifre 2 dakika ya da şerit kapanana kadar bellekte durur, sonra silinir; eklenti bağlantısı kopunca da silinir, süre yeni bir olay beklemeden zamanlayıcıyla uygulanır. Faz 8'deki gibi JavaScript dizgeleri silinemez ([bilinen sınır 21](guvenlik-tasarimi.md#bilinen-sınırlar)).
- **Sahte bağlantı:** `offer`'ı aynı kullanıcının bir programı da gönderebilir; bu kasaya istenmeyen bir kayıt eklemeyi denemekten öteye gitmez ve yine gerçek bir tıklama (`offerAction`) ister. `offerAction` ancak öndeki pencere köprüyü başlatan Zen sürecininse kabul edilir (Faz 8'in `fill` denetimi). Bilinen sınır 16 geçerli.
- **Sorulmayacak siteler** listesi kullanıcının hangi sitelere girdiğini ele verir; DPAPI ile saklanır (aynı kullanıcının programları okuyabilir, Faz 8'in kilitli öneri listesiyle aynı sınır).

## Denemeler

- `node --test`: gönderim tetikleri, hangi şifrenin seçildiği (giriş, kayıt, değiştirme, kademeli giriş, belirsiz), `http` atlama, şeridin tıklama denetimi.
- Dart: `offer` durumları (ayar kapalı, liste, aynı, farklı, yok, kilitli, kullanıcı adsız), `offerAction` (kaydet, güncelle, kilitliyken Hello, düzenle, sorma), kilitliyken bekleyen düzenleme ve süresi, token süresi ve silinmesi, eşleşmeyen kaydın güncellenmemesi.
- Uçtan uca: tek kullanımlık Zen profilinde yerel bir deneme sayfasıyla (giriş, kayıt, şifre değiştirme, tek sayfalık uygulama).
- Proje sahibinin bilgisayarında imzalı eklentiyle gerçek sitelerde.

## Oluşturucuya kalanlar

- Şeridin tam görünüşü (Faz 4'ün tasarım dilinde, açık ve koyu tema).
- Kaydetme penceresinin masaüstü yerleşimi (Android ekranından uyarlanır).
- Tetiklerin ayrıntıları (hangi öğeler "gönder düğmesi" sayılır) ve deneme sayfası.
