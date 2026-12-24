# Tarayıcı eklentisi — Zen ve Firefox (Faz 8)

Durum: yayımlandı ve Mozilla imzalı (tasarım 2026-12-07, kod 2026-12-08, ilk yayın 1.22.0). 1.26.0'dan itibaren Mozilla'nın eklenti sitesinde (addons.mozilla.org) listelenen kanalda; eklenti kimliği `keykey@aaudraa.github.io` ve dosya adı `keykey-zen-<sürüm>.xpi` değişmedi. 1.25.2 ve öncesi GitHub'daki `updates.json` ile güncellenir; listelenen eklentide `update_url` yasak olduğu için 1.26.0'da manifestten çıkarıldı ve yeni sürümler Mozilla mağazasından gelir. İlk başta yalnızca Zen için planlanmıştı ("zen için olsun şimdilik, ileride çıkarırız Chrome için"); eklenti zaten Firefox (Gecko) eklentisi olduğundan ve yerel köprü `firefox.exe`'yi de tanıdığından **Firefox da resmen destekleniyor**. Öneriler kısayolsuz, kutunun altında çıkar ("kısayola basmayla değil de direkt öneri olarak sunsun"; "eklenti aktifse neden tuşa basıp dolduralım"): eklenti bağlıyken Zen ve Firefox'ta kısayol gerekmez. Takip: Faz 8 issue'su.

## Neden

Faz 7'de Zen'de site pencere başlığından **tahmin ediliyor**. Sahte bir site başlığına "GitHub" yazabilir ([bilinen sınır 19](guvenlik-tasarimi.md#bilinen-sınırlar)). Yazma da tuş basarak yapılıyor; bunun için odak ayarları, ikinci basış ve kutu türü tahmini gerekti. Tarayıcının içindeki bir eklenti sekmenin adresini kesin biliyor ve kutuları doğrudan doldurabiliyor.

## Hedefler

1. Zen ve Firefox'ta kısayola basınca KeyKey sitenin adresini eklentiden alır. Öneriler kayıtların adresleriyle, Android'deki kurallarla (kayıt edilebilir alan adı) eşleşir; "başlıktan tahmin" uyarısı kalkar.
2. Zen ya da Firefox'ta bir giriş kutusuna tıklayınca kutunun altında KeyKey'in öneri listesi açılır; kayda tıklamak kutuları doldurur. Kısayol gerekmez: listede olmayan bir kayıt da listeden ("Başka bir kayıt seç", eşleşme yoksa "KeyKey ile doldur") seçilir.
3. Seçilen kayıt sayfadaki kutulara doğrudan doldurulur. Tuş basılmaz, odak gerekmez.
4. Kayıt yalnızca kendi sitesinde sorulmadan doldurulur. Öneri listesinde adıyla yalnızca adresi eşleşen kayıtlar çıkar; başka bir kaydı seçmek KeyKey'in seçim penceresinde olur ve uyarı ile ayrıca onay ister.
5. Eklenti kurulu değilse ya da yanıt vermiyorsa Faz 7'deki tuş basma yolu aynen çalışır.

## Hedef olmayanlar

- Chrome, Edge ve öteki Chromium tabanlı tarayıcılar (ileride).
- Eklentinin araç çubuğundaki açılır penceresi, kart doldurma, passkey, 2FA kodunun listeden doldurulması (kısayolda Alt+K kalır).
- Android'de değişiklik.

## Olmaması gerekenler

- Bir web sayfasının KeyKey'den bir şey alması ya da doldurmayı kendisi başlatması. Parola yalnızca kullanıcının gerçek bir tıklaması (ya da kısayolu ve seçimi) için gönderilir.
- Öneri listesinin sayfanın okuyabileceği bir yerde durması, eşleşmeyen bir sitede kayıt adı ya da kullanıcı adı göstermesi, kasa kilitliyken kayıt adı göstermesi.
- Parolanın kısayola basıldığı siteden başka bir siteye gitmesi (sekme o arada başka bir siteye geçtiyse).
- Bilgisayardaki herhangi bir programın ya da web sayfasının yerel bağlantıya bağlanıp kayıt alması.
- Ağa çıkmak. Bağlantı yalnızca bilgisayarın içinde.

## Yaklaşımlar

| Yaklaşım | Artısı | Eksisi |
|---|---|---|
| A. Eklenti yalnızca adresi verir, yazma tuşla kalır | Küçük; parola tarayıcıya yeni bir yoldan girmez. | Odak sorunları ve kademeli giriş tahmini sürer; sekme o arada değişirse fark edilmez. |
| B. Eklenti adresi verir ve kutuları doldurur, kısayolla | Site kesin; doldurmadan hemen önce eklenti sayfanın kökenini yeniden denetler; odak, ikinci basış, kademeli giriş sorunları kendiliğinden çözülür. | Her doldurmada kısayol gerekir. |
| **C. B ve kutunun altında öneri listesi** (seçilen) | Android'deki gibi: kutuya tıklayınca öneri çıkar, tek tıkla dolar. | Sayfaya arayüz eklemek ayrı bir saldırı yüzeyi (tıklama tuzağı, sayfanın listeyi okuması); eklenti tarafı büyür. |

İlk taslakta B'yi seçmiştim; proje sahibi kısayolsuz öneri istedi ve C'ye geçildi (2026-12-07). C, B'nin bütün denetimlerini taşır; liste sayfanın erişemediği bir eklenti çerçevesinde çizilir ([Öneri listesi](#öneri-listesi)).

## Bilgisayarda kilit

Proje sahibi (2026-12-07): "neden benden sürekli Windows Hello şifresi istiyor, 5 dakikada bir ortalama". Neden: kilit kuralları telefona göre; gizlenince hemen (varsayılan), kısayoldan sonra 2 dakika ve KeyKey penceresine 5 dakika dokunulmazsa kilitlenir. Bilgisayarda bu neredeyse her doldurmada onay demek; öneri listesi de çoğu zaman "kilitli" derdi.

Karar (benim, pratikliğe göre; 1Password'ün masaüstü varsayılanına benzer): Windows'ta kasa **bilgisayar kullanıldığı sürece** açık kalır. Bilgisayarda (yalnızca KeyKey'de değil) klavye ve fareye 15 dakika dokunulmazsa (`GetLastInputInfo`) kilitlenir. Win+L, ekranın kapanması ve uyku bugünkü gibi hemen kilitler. Ayarlar → Kilit'te Windows'a özel "Bilgisayar boşta kalınca kilitle": 5, 15 (varsayılan), 30, 60 dakika; ve "Gizlenince hemen" (eski davranış). Kısayolun 2 dakikası bu kipte gereksizleşir, yalnızca "Gizlenince hemen" seçiliyse kalır. Android değişmez.

Bedeli: bilgisayar kilitsiz bırakılırsa 15 dakika boyunca başına geçen biri KeyKey'i açık bulur, kayıtları görebilir ve doldurabilir. Windows'u kilitlemeden kalkmak zaten oturumdaki her şeyi açık bırakır; KeyKey bu sınırı Windows'un kilidine bağlar.

Değişiklik (proje sahibi, 2026-12-08; 1.21.0): 46 dakika boşta kalınca gelen Hello'dan sonra proje sahibi kilidin kullanıma bağlanmasını istedi: KeyKey gizlenince kilitlensin, Hello yalnızca pencere açılınca ya da kısayolla doldururken sorulsun. Varsayılan "KeyKey gizlenince" oldu; boşta kilidi seçenek olarak kaldı. İki ayarın (i) düğmesi seçenekleri ve bedellerini anlatır. Ayar dosyasında `lock` alanı olmayanlar (1.20.0'da ayarı hiç değiştirmeyenler) yeni varsayılanı alır.

Değişiklik (proje sahibi, 2026-12-08; 1.21.1): süre seçenekleri artık bilgisayarın boşta süresini değil gizlendikten sonra geçen süreyi sayar: "15 dakika" seçiliyse KeyKey tepsiye girince 15 dakika sonra kilitlenir, bilgisayar kullanılsa da. Kendiliğinden kilitte Windows Hello ekrana çıkmaz, kullanıcı KeyKey'i kullanmak isteyince sorulur.

Değişiklik (proje sahibi, 2026-12-08; 1.21.3): "kilitliyken bile o sitedeki üyeliğim direkt çıksın, başka parolalar için şifre sorsun". Kilitliyken kayıt göstermek ve doldurmak yapılmadı: kasa kilitliyken adlar da şifreli, bunun için site ve kullanıcı adlarının diskte şifresiz durması gerekirdi (bilgisayara erişen herkes hangi sitelerde hangi adla üye olunduğunu okurdu) ve kilitliyken doldurmak kilidi anlamsız kılardı. Onun yerine kilit tek dokunuşa indi: "açmak için tıkla" yalnızca Hello'yu sorar, KeyKey'in penceresi açılmaz, liste yerinde yenilenir. Aynı gün bulunan hatalar: kısayol penceresi her zaman üstte olduğu için Hello onun arkasında kalıyordu (Hello da artık her zaman üstte); ana parolayla açılınca arkadaki Hello açık kalıyordu (eklenti yolunda pencere Hello'yu artık yeniden sormuyor).

Değişiklik (proje sahibi, 2026-12-08; 1.22.0): bedelleri anlatıldıktan sonra proje sahibi ikisini de seçti. (1) Otomatik kilit'te "Bilgisayar kilitlenince": Windows oturumu açıkken kasa açık kalır, öneriler hiç sormadan çıkar. (2) "Kilitliyken siteleri göster" (varsayılan açık): kayıtların site, ad ve kullanıcı adları Windows'un kullanıcıya bağlı şifrelemesiyle (DPAPI) ayrıca saklanır; kilitliyken liste bunlardan eşleşenleri gösterir, seçilince Hello sorulur ve kayıt kasadan doldurulur. Bedeli: aynı Windows kullanıcısının programları bu listeyi okuyabilir ([güvenlik tasarımı](guvenlik-tasarimi.md#kilitliyken-öneriler-1220)).

## Kullanıcının gördüğü

### Öneri listesiyle (asıl yol)

1. Zen ya da Firefox'ta bir giriş sayfasında kullanıcı adı ya da parola kutusuna tıklar.
2. Kasada o sitenin kaydı varsa kutunun hemen altında küçük bir liste açılır:

```
┌──────────────────────────────┐
│ 🔑 GitHub        furkan       │
│ 🔑 GitHub (iş)   furkan-is    │
│ ─────────────────────────────│
│ Başka bir kayıt seç           │
└──────────────────────────────┘
```

3. Bir kayda tıklar (ya da ok tuşlarıyla seçip Enter'a basar); kutular dolar. Esc ya da sayfanın başka bir yerine tıklamak listeyi kapatır.
4. Kasa kilitliyse liste tek satırdır: "KeyKey kilitli · açmak için tıkla". Tıklayınca KeyKey'in penceresi açılmaz, yalnızca Windows Hello tarayıcının önünde çıkar; kilit açılınca liste aynı yerde kayıtlarla yenilenir. Hello kurulu değilse ya da geçilmezse KeyKey'in küçük penceresi ana parolayı sorar (Hello'yu yeniden sormaz).
5. Sitenin kaydı yoksa liste tek satırdır: "KeyKey ile doldur". Kayıt adı ya da kullanıcı adı listede yalnızca adresi eşleşen kayıtlar için görünür.
6. "Başka bir kayıt seç" ve "KeyKey ile doldur" KeyKey'in seçim penceresini (Faz 7) bu site için açar: başlıkta alan adı, önerilenler eşleşen kayıtlar, geri kalanı aramayla. Eşleşmeyen bir kayıt seçilirse "bu kayıt bu siteye ait değil" uyarısı ve ayrıca onay gelir. Doldurma yine eklentiyle yapılır.
7. Kısayol Zen ve Firefox'ta da çalışır (aynı seçim penceresi) ama gerekmez; Steam, Discord gibi programlar için durur.

### Kısayolla

1. Eklentiyi bir kez kurar: 1.26.0'dan itibaren Mozilla'nın eklenti sitesindeki (addons.mozilla.org) sayfasından ya da GitHub yayınındaki `keykey-zen-<sürüm>.xpi` dosyasını Zen ya da Firefox'ta açıp "Ekle"ye basarak. Mağaza yayını henüz yapılmadı. KeyKey'in Ayarlar → Otomatik doldurma (Windows) bölümü eklentinin bağlı olup olmadığını gösterir ve kurulum adımını anlatır.
2. Zen ya da Firefox'ta giriş sayfasında **Ctrl+Shift+L**'ye basar. Seçim penceresi Faz 7'deki gibi açılır; başlıkta pencere başlığı yerine sitenin alan adı (`github.com`) yazar. Önerilenler adresi eşleşen kayıtlardır; tahmin uyarısı yoktur.
3. Enter'a basar. KeyKey penceresi kapanır, kutular dolar. Kademeli girişte e-posta sayfasında yalnızca kullanıcı adı, parola sayfasında yalnızca parola dolar (sayfada hangi kutular varsa).
4. Adresi eşleşmeyen bir kaydı seçerse ya da sayfa `http` ise, Android'deki "şüpheli durumlar" uyarısı gelir ve ayrıca onay istenir.

## Nasıl çalışır

### Öneri listesi

- **Ne zaman:** içerik betiği görünür bir parola kutusuna ya da formunda görünür parola kutusu olan bir yazı kutusuna (ya da `autocomplete="username"`, `type="email"` olan bir kutuya) odaklanınca, en çok 1 saniyede bir, eklentiye `suggest` sorusunu gönderir: çerçevenin kökeni ve kutu türü.
- **KeyKey'in yanıtı:** kasa açıksa adresi eşleşen kayıtların listesi, her biri için yalnızca **geçici bir anahtar**, ad ve kullanıcı adı (parola yok). Kasa kilitliyse yalnızca `locked`. Eşleşme yoksa boş liste. Geçici anahtarlar o köken için üretilir, 2 dakika ya da kilit gelene kadar geçerlidir; kayıt kimliği dışarı çıkmaz. Yalnızca `https` kökenlere (ve `http://localhost`) öneri verilir.
- **Çizim:** liste sayfanın DOM'una değil, eklentinin kendi sayfasını (`moz-extension://.../suggest.html`) yükleyen bir çerçeveye çizilir. Farklı kökenden olduğu için sayfanın betiği çerçevenin içini okuyamaz ve içine tıklama gönderemez. Çerçeve kapalı bir gölge kökün içindedir: sayfa adresini (eklentinin rastgele kimliği ve oturum; kimlik siteler arası izlemeye yarardı) okuyamaz, onu stillendiremez. Kap tarayıcının üst katmanında (popover) durur, sayfanın hiçbir öğesi üstüne çıkamaz. Arka plan listeden gelen isteği yalnızca içerik betiğinin açtığı çerçeveden (`runtime.getFrameId`) kabul eder; sayfa `suggest.html`'i kendisi gömse de oturuma sayılmaz. Liste, satırlar ve kullanıcı adları yalnızca o çerçevede durur; içerik betiği yalnızca kabın yerini ayarlar.
- **Tıklama tuzağına karşı:** kap üst katmanda değilse, başka bir üst katman öğesi (popover, kipli pencere, tam ekran) varsa, kendisi ya da ataları gizliyse, kendisi tam opak değilse ya da `filter`, `transform`, `clip-path`, `mask`, `mix-blend-mode` taşıyorsa (bunlar satır içinde `!important` ile sabitlenir, sayfa ezmeye çalışırsa yakalanır) ya da ortasında üstte başka bir öğe varsa tıklama yok sayılır; liste açıldıktan ya da 8 pikselden çok yer değiştirdikten sonraki ilk 300 ms'deki tıklamalar da sayılmaz. Tıklama yalnızca çerçevenin kendi `isTrusted` olayından gelir.
- **Doldurma:** tıklanan satırın geçici anahtarı eklentiyle KeyKey'e `fill` olarak gider. KeyKey anahtarı, kökeni ve kaydın hâlâ o kökenle eşleştiğini denetler; parolayı yalnızca o sekmenin o çerçevesine gönderir. Kalanı kısayol yolundaki gibidir (5. adım). Kayıt, Faz 7'deki gibi son seçim olarak hatırlanır.
- **Başka bir kayıt:** "Başka bir kayıt seç" ve "KeyKey ile doldur" KeyKey'e `choose` isteği gönderir (köken, sekme ve çerçeve). KeyKey seçim penceresini kısayoldaki gibi açar ve hedefi bu çerçeve yapar; seçimden sonra [Akış](#akış)'ın 4. adımından devam edilir. Bu istek de yalnızca listedeki gerçek bir tıklamayla gider.
- **Kilit:** "açmak için tıkla" da `choose` gönderir. Kasa kilitliyse KeyKey Hello'yu pencere açmadan sorar; geçilirse kasa açılır ve kısayolun 2 dakikası başlar, pencere gizli olduğu için süre sonunda ayarına göre kilitlenir (`AutoLockScope`, C++ `isWindowShown`). Hello yoksa ya da geçilmezse seçim penceresi o site için açılır ve kilit ekranı ana parolayı bekler. Kilit açılınca ya da kapanınca KeyKey eklentiye `vault` bildirir; açık liste yeniden sorar.

### Parçalar

- **Eklenti** (`extension/`): Manifest V3, `browser_specific_settings.gecko.id = keykey@aaudraa.github.io`. İzinler: yalnızca `nativeMessaging`; içerik betiği `<all_urls>` ve `all_frames`. `tabs` izni gerekmedi: etkin sekmenin kimliği izinsiz alınır, köken çerçevenin içerik betiğinden ve gönderenin adresinden gelir. Uzak kod, `eval`, harici kaynak yok. `update_url` yok; veri bildirimi `authenticationInfo` ve `browsingActivity` (Mozilla yerel mesajlaşmayla bilgisayardaki programa giden veriyi de aktarım sayar). Dosyalar: `manifest.json`, `background.js` (KeyKey'le bağlantı, oturumlar), `content.js` (sayfadaki kutular), `fields.js` (kutu seçimi; `node --test` ile sınanır), `suggest.html/.js/.css` (liste), `_locales` (Türkçe, İngilizce).
- **Yerel köprü** (`keykey-tarayici.exe`, `windows/` altında ayrı küçük bir C++ programı): Zen ya da Firefox, eklentinin `runtime.connectNative` çağrısıyla bunu başlatır. Köprü standart giriş ve çıkıştaki mesajları KeyKey'in adlandırılmış borusuna aktarır, kendisi bir şey yorumlamaz.
- **KeyKey** (`keykey.exe`): boru sunucusu. Boru adı kullanıcıya ve Windows oturumuna özel (`\\.\pipe\keykey-tarayici-<kullanıcı SID'i>-<oturum numarası>`; hata ayıklama derlemesinde `KEYKEY_TEST_INSTANCE=1` ile `-deneme` eki eklenir), erişim yalnızca aynı Windows kullanıcısına açık, uzaktan bağlantı kapalı (`PIPE_REJECT_REMOTE_CLIENTS`). KeyKey bağlanan sürecin dosya yolunun kendi kurulum klasöründeki `keykey-tarayici.exe` olduğunu denetler.
- **Kayıt:** Zen ve Firefox eklentinin köprüsünü `HKCU\Software\Mozilla\NativeMessagingHosts\io.github.aaudraa.keykey` altındaki JSON dosyasından bulur. Dosyada `allowed_extensions` yalnızca KeyKey eklentisinin kimliğidir; başka bir eklenti köprüyü başlatamaz. KeyKey her açılışta bu kaydı ve `%LOCALAPPDATA%\aaudraa\KeyKey\tarayici\` altındaki JSON dosyasını yazar, kaldırıcı ikisini de siler; yönetici izni gerekmez.

### Akış

1. Kısayola basılınca C++ öndeki pencerenin `zen.exe` (ya da `firefox.exe`) olduğunu görür ve bağlı bir eklenti varsa ona `context` sorusunu gönderir (en çok 400 ms bekler).
2. Eklenti odaktaki pencerenin etkin sekmesini bulur, sekmedeki çerçevelere sorar: odaklı bir giriş kutusu olan çerçeve kendi kökenini ve kutu türünü (`password`, `usernameOnly`, `usernameAndPassword`) verir. Yanıt: sekme kimliği, çerçeve kimliği, çerçevenin kökeni (`https://github.com`), kutu türü.
3. Dart hedefi web hedefi yapar: öneriler `matchLogins`'in web kuralıyla (kayıt edilebilir alan adı, Public Suffix List) hesaplanır. Eşleştirme odaklı kutunun çerçevesinin kökeniyle yapılır (Android'deki "gömülü çerçeveler" kuralı).
4. Kullanıcı kaydı seçer. Şüpheli durum yoksa (eşleşen kayıt, `https`) doğrudan, varsa uyarı ve onaydan sonra Dart `fillNow` isteğini gönderir: sekme ve çerçeve kimliği, beklenen köken, adımlar, kullanıcı adı, parola.
5. Eklenti isteği yalnızca o sekmenin o çerçevesine iletir. İçerik betiği `location.origin` beklenen kökenle aynı değilse hiçbir şey yapmaz ve `originChanged` döner. Aynıysa kutuları doldurur ve `input` ile `change` olaylarını gönderir. Yanıt: `ok`, `noField` ya da `originChanged`.
6. `ok` değilse Dart Faz 7'deki gibi nedeni gösterir; tuşla yazmaya kendiliğinden geçmez (köken değiştiyse geçmesi yanlış yere yazmak olur).

Bağlam sorusu yanıtsız kalırsa (eklenti yok, köprü kapalı) hedef bugünkü gibi pencere başlığından kurulur ve tuşla yazılır.

### Hangi kutular

İçerik betiği odaklı kutudan başlar:

- Odaklı kutu görünür bir `password` kutusuysa ve adımlarda parola varsa: parola ona. Formunda (yoksa belgede) ondan önce görünür bir kullanıcı adı kutusu varsa ve boşsa kullanıcı adı ona.
- Odaklı kutu düz bir yazı kutusuysa: kullanıcı adı ona; aynı formda ondan sonra görünür bir parola kutusu varsa parola ona.
- Gizli (`display:none`, sıfır boyutlu, `aria-hidden`) kutulara yazılmaz.

Adımlar Faz 7'deki gibi Enter, Alt+U ve Alt+P'den gelir.

### Mesajlar

Uzunluk önekli JSON (Firefox'un yerel mesajlaşma biçimi), her mesajda `v: 1`; yanıt bekleyenlerde `id`. Köprüden geçen mesajlar en çok 64 KB; büyükse bağlantı kapanır. Adlar koddaki gibi İngilizce:

| Yön | Mesaj | İçerik |
| --- | --- | --- |
| Eklenti → KeyKey | `hello` | eklentinin sürümü (Ayarlar'da görünür) |
| Eklenti → KeyKey | `suggest` | köken, sekme, çerçeve, kutu türü; yanıt `suggestions`: `state` (`open`, `locked`, `insecure`) ve `items` (anahtar, ad, kullanıcı adı; parola yok) |
| Eklenti → KeyKey | `fill` | geçici anahtar, köken, sekme, çerçeve |
| Eklenti → KeyKey | `choose` | köken, sekme, çerçeve, kutu türü: seçim penceresi |
| KeyKey → Eklenti | `context` | kısayolda odaklı çerçeve sorusu; yanıt `found`, köken, sekme, çerçeve, kutu türü |
| KeyKey → Eklenti | `fillNow` | sekme, çerçeve, beklenen köken, kullanıcı adı, parola ya da 2FA kodu (`text`); yanıt `filled`: `ok`, `noField`, `originChanged` |
| KeyKey → Eklenti | `vault` | `open` ya da `locked` |
| Eklenti → KeyKey | `offer` | köken, sekme, kullanıcı adı, şifre; yanıt `offerState` ([şifre kaydetme](sifre-kaydetme.md), 1.23.0) |
| Eklenti → KeyKey | `offerAction` | token, `save`/`edit`/`dismiss`/`never`; yanıt `offerResult` |
| Eklenti → KeyKey | `offerDone` | token (şerit kapandı) |

KeyKey bilinmeyen ya da bozuk mesajı yok sayar. Listeden gelen `fill` ancak öndeki pencere o köprüyü başlatan tarayıcı sürecininse parolayı alır ([Güvenlik](#güvenlik)).

## Güvenlik

- **Kimler bağlanabilir:** Köprüyü yalnızca KeyKey eklentisi başlatabilir (`allowed_extensions`); boruya yalnızca aynı kullanıcının süreçleri bağlanabilir ve KeyKey bağlananın kendi `keykey-tarayici.exe`'si olduğunu denetler. Aynı kullanıcının kötü amaçlı bir programı köprüyü kendisi başlatıp bağlanabilir; bu, o programın zaten klavyeyi dinleyebilmesi ve kasa dosyasını okuyabilmesiyle aynı sınırdır ([bilinen sınır 16](guvenlik-tasarimi.md#bilinen-sınırlar)). Böyle bir bağlantı `suggest` ile bir sitenin kayıt adlarını ve kullanıcı adlarını öğrenebilir, `fill` ile de parolayı isteyebilir; bu yüzden KeyKey, `fill`'den sonra parolayı göndermeden önce öndeki pencerenin o köprüyü başlatan tarayıcı sürecine ait olduğunu (`GetForegroundWindow`) ve bağlantının desteklenen bir tarayıcının başlattığı köprüden geldiğini (köprünün üst süreci `zen.exe` ya da `firefox.exe`) denetler. Aynı kullanıcının programına karşı bu tam bir koruma değildir; bilinen sınır 16 burada da geçerlidir.
- **Web sayfaları:** İçerik betiği sayfaya mesaj kanalı açmaz (`window.postMessage` dinlemez), sayfanın değişkenlerine dokunmaz. Sayfanın betiği doldurulan değeri her zaman okuyabilir; bu her parola yöneticisinde ve elle yazmada da böyledir.
- **Sekme değişimi:** Köken, öneri ya da kısayol anında ve doldurmadan hemen önce iki kez denetlenir.
- **Öneri listesi:** kasa kilitliyken yalnızca "kilitli" yazar; adresi eşleşmeyen sitede kayıt göstermez, yalnızca "KeyKey ile doldur" satırı çıkar; `http` sayfalarda açılmaz.
- **Bellekte:** C++ ve eklenti parolayı yalnızca mesajı iletirken tutar; C++ kopyaları `SecureZeroMemory` ile silinir. JavaScript dizgeleri silinemez; sekmenin çöp toplayıcısına kalır ([bilinen sınır 21](guvenlik-tasarimi.md#bilinen-sınırlar)).
- **İmza:** Eklenti 1.26.0'dan itibaren Mozilla'nın listelenen kanalında imzalanır; Mozilla sürümü kendiliğinden ya da elle inceleyerek onaylar. İmzasız eklentiyi Zen ve Firefox kalıcı olarak kurmaz. Listelenen eklentide `update_url` yoktur, güncellemeleri Mozilla'nın eklenti sitesinden gelir; 1.25.2 ve öncesi GitHub'daki `updates.json` ile son sürüme geçer ([şifre kaydetme](sifre-kaydetme.md#eklentinin-kendini-güncellemesi)).

## Denemeler

- Eklentinin kutu seçimi, öneri listesinin ne zaman açıldığı, tıklama tuzağı denetimi ve listenin satırları: `node --test extension/test/*.test.js`, bağımlılıksız küçük bir DOM taklidiyle (CI'da "Kod kalitesi"). Mozilla'nın denetimi: `web-ext lint`, uyarılar hata sayılır (yayın zincirinde).
- Dart köprüsü (öneri, anahtarlar, köken, kilit, kısayol, öne gelme): `test/features/autofill/application/browser_bridge_test.dart`; seçim penceresinin uyarıları: `quick_fill_overlay_test.dart`.
- Köprü ve boru: Windows entegrasyon testi, köprüyü bir test eklentisi gibi başlatıp mesaj gönderir.
- Uçtan uca (`integration_test/zen_extension_test.dart`): `KEYKEY_ZEN_E2E` ile verilen Zen ya da Firefox'ta **ayrı, tek kullanımlık bir profil** ve geçici eklentiyle (`web-ext run`); kullanıcının profili kullanılmaz. `KEYKEY_TEST_INSTANCE=1` ile hata ayıklama derlemesi `-deneme` borusunu açar ve kurulu KeyKey açıkken de koşar; çıkışta (test düşse de) köprü kaydı ve manifest dosyası aynen geri yazılır. Gerçek uygulamadaki gibi bildirim alanı simgesi açıkken koşar: 1.21.1'e kadar simgenin iletisi köprünün iletisiyle aynı numaradaydı ve simge köprünün olaylarını yutuyordu, test simgesiz koştuğu için bunu görmedi. Pencere iletilerinin numaraları `windows/runner/window_messages.h`'de toplu durur; çakışma derlemede yakalanır.
- Proje sahibinin bilgisayarında: imzalı eklentiyle Zen ve Firefox'ta gerçek siteler (GitHub, Google'ın kademeli girişi, Discord'un web sürümü).

## Paketleme ve imza

- `resources/scripts/eklenti/`: `web-ext` kilit dosyasıyla (`npm ci --ignore-scripts`); yayına girmez.
- Mağaza meta verisi `resources/firefox-eklenti/magaza.json`: ad, özet, açıklama, sayfa adresi, kategori (`privacy-security`), diller (`tr` ve `en-US`, varsayılan `tr`), lisans (`GPL-3.0-only`) ve Mozilla inceleyicisi için notlar (`version.approval_notes`); `web-ext sign --amo-metadata` ile gönderilir.
- Yayın zincirinin "Zen eklentisi" işi testleri, sürüm uyumunu (`extension/manifest.json` = `pubspec.yaml`) ve `web-ext lint`'i (`--warnings-as-errors`) koşar. Gerçek yayında `AMO_JWT_ISSUER` ve `AMO_JWT_SECRET` sırları varsa eklentiyi Mozilla'nın listelenen kanalında (`--channel listed`, `--amo-metadata resources/firefox-eklenti/magaza.json`) imzalatır. İnceleme sürerken `imzali-al.mjs` ve `eklenti-ekle.yml` dosya durumuna bakar: `unreviewed` bekler, `public` olunca indirir, `disabled` olunca hata verir. `keykey-zen-<sürüm>.xpi` ve `updates.json` yayına yine konur: dosya adı ve eklenti kimliği değişmez, 1.25.2 ve öncesi kurulumlar bunlarla son sürüme geçer, o sürümde `update_url` olmadığı için sonrası Mozilla'dan gelir. Sırlar yoksa ya da inceleme bekleme süresini aşarsa uyarı verir, eklenti o yayına girmez, zincir durmaz; inceleme uzarsa eklenti o yayına sonradan `eklenti-ekle.yml` ile girer.
- **Ağ kesintisinde kurtarma:** `web-ext sign` yüklemeyi tamamlayıp onay beklerken ağ hatasıyla düşerse Mozilla aynı sürümü ikinci kez kabul etmez. Zincir bu durumda `imzasiz` demeden önce `resources/scripts/eklenti/imzali-al.mjs` ile AMO v5 API'sinden imzalı dosyayı doğrudan bekleyip indirir ve SHA-256 özetini doğrular. Yine de imzasız kalınırsa (ör. inceleme süresi uzadıysa) yayın durmaz; taslağı yayımlamadan `gh workflow run eklenti-ekle.yml -f surum=<sürüm>` çalıştırılarak imzalı `keykey-zen-<sürüm>.xpi` ve `updates.json` taslak sürüme eklenir (yayın taslak değilse iş akışı hata verir, var olan dosyaların üstüne yazmaz).

## Proje sahibine kalanlar

1. Mozilla eklenti sitesinde hesap ve API anahtarı; anahtar GitHub'a `AMO_JWT_ISSUER` ve `AMO_JWT_SECRET` sırları olarak girer (zamanı gelince komutuyla birlikte istenir). 1.26.0'ın listelenen kanalda ilk gönderimi ve Mozilla incelemesi; mağaza yayını henüz yapılmadı.
2. Bilgisayarında deneme; mağaza sayfası onaylanınca oradan kurulum.
