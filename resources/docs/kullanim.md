# KeyKey kullanım kılavuzu

KeyKey, parolalarını, kartlarını, güvenli notlarını ve 2FA kodlarını yalnızca telefonunda, şifreli olarak saklayan bir uygulama. Hesap açman gerekmez, sunucusu yoktur; internete yalnızca senin başlattığın sızıntı kontrolü için çıkar. Bu kılavuz kurulumdan yedeklemeye kadar her şeyi adım adım anlatıyor.

Görüntülerdeki kayıtlar örnektir.

## İçindekiler

- [Kurulum](#kurulum)
- [İlk kasa](#ilk-kasa)
- [Kilit ve parmak izi](#kilit-ve-parmak-izi)
- [Parolalar](#parolalar)
- [Kartlar ve güvenli notlar](#kartlar-ve-güvenli-notlar)
- [2FA kodları](#2fa-kodları)
- [Otomatik doldurma](#otomatik-doldurma)
- [Passkey'ler](#passkeyler)
- [Yedekleme ve yeni telefona geçiş](#yedekleme-ve-yeni-telefona-geçiş)
- [Senkron](#senkron)
- [Başka uygulamalardan geçiş](#başka-uygulamalardan-geçiş)
- [Görünüm](#görünüm)
- [Windows](#windows)
- [Bilinen sınırlar](#bilinen-sınırlar)

## Kurulum

KeyKey Android 11 ve üstünde çalışır ve Google Play'den kurulur: Play Store'da "KeyKey" diye ara ya da README'deki bağlantıyı aç, **Yükle**'ye dokun. Güncellemeler Play'den kendiliğinden gelir.

Bilgisayar için Windows 11 sürümü var (1.15.0); kurulumu ve farkları [Windows](#windows) bölümünde.

## İlk kasa

Uygulamayı ilk açtığında kısa, hareketli bir tanıtım gelir: KeyKey'in ne olduğu, menüde nerede ne bulunduğu, otomatik doldurma, başka uygulamalardan geçiş ve yedek. Kaydırarak ya da **İleri** ile geçebilir, sağ üstteki **Atla** ile hemen kasa oluşturmaya geçebilirsin. Sonra yeniden izlemek istersen: Ayarlar → Hakkında → **Tanıtımı yeniden göster**.

Kasa oluşturmadan önce [kullanım koşulları](../site/kosullar.md) gelir: verilerinin nerede durduğu, kasanın nasıl korunduğu, nelerin senin elinde olduğu ve garanti olmadığı. "Okudum, anladım ve kabul ediyorum" kutusunu işaretleyip **Kabul et ve devam et**'e dokunursun. Koşullar bir kez sorulur; Ayarlar → Hakkında → **Kullanım koşulları**'ndan yeniden okuyabilirsin. KeyKey'i daha önce kullanıyorsan güncellemeden sonra kilit ekranından önce bir kez gösterilir.

<img src="../design/kilavuz/01-kasa-olustur.webp" width="240" alt="Kasa oluşturma ekranı"> <img src="../design/kilavuz/02-kurtarma-anahtari.webp" width="240" alt="Kurtarma anahtarı ekranı">

1. **Ana parolanı seç.** Kasanı bu parola korur. En az 10 karakter olmalı; birbiriyle ilgisiz birkaç kelimeden oluşan bir cümle hem güçlü hem akılda kalıcıdır. Güç göstergesi parolanın ne kadar tahmin edilebilir olduğunu söyler.
2. **Kurtarma anahtarını kaydet.** Kasa oluşunca uzun bir kurtarma anahtarı gösterilir. Ana parolanı unutursan kasanı yalnızca bu açar. Yalnızca bu bir kez gösterilir, KeyKey onu saklamaz. Ekran görüntüsü alınamaz; kağıda yazabilir, **Kopyala** ile başka bir parola yöneticisine yapıştırabilir ya da **Dosyaya kaydet** ile metin dosyası olarak kaydedebilirsin. Dosyayı telefonda bırakma: anahtarı bulan kasanı açabilir. Sonraki adımda anahtarı yazar, yapıştırır ya da **Dosyadan oku** ile kaydettiğin dosyadan alırsın.
3. **Anahtarı doğrula.** Yazdığını göstermek için anahtarı bir kez yazarsın, kasa açılır.

> [!IMPORTANT]
> Ana parolanı da kurtarma anahtarını da kaybedersen verilerin geri getirilemez. Bunu yapabilecek bir sunucu ya da arka kapı yok.

Eski telefonundan bir KeyKey yedeğin varsa kasa oluşturmak yerine **Yedekten geri yükle**'ye dokun ([ayrıntılar](#yedekleme-ve-yeni-telefona-geçiş)).

## Kilit ve parmak izi

<img src="../design/kilavuz/03-kilit-ekrani.webp" width="240" alt="Kilit ekranı">

Kilit ekranında ortada bir kasa kadranı var: ana parolanı yazdıkça kadran çentik çentik döner, parola kabul edilince bir tur atıp açılır, yanlışsa geri sarar ve sallanır. Parmak izi açıksa **Kasayı aç**'ın solundaki parmak izi düğmesine de dokunabilirsin.

- KeyKey arka plana geçtiği anda ve 5 dakika dokunulmazsa kilitlenir. Ana sayfa, Kasa, 2FA ve Ayarlar'ın sağ üstündeki kilit düğmesiyle ya da Ayarlar'daki **Şimdi kilitle** ile hemen kilitleyebilirsin.
- **Arka planda kilitlenme:** Ayarlar → Kilit'te **Hemen** yerine **30 saniye** ya da **1 dakika** seçebilirsin. O zaman bir koda bakmak için başka bir uygulamaya geçip bu süre dolmadan döndüğünde kasa açık kalır. Bu sürede telefonu eline alan biri de kasayı açık bulur; telefon uyusa ya da saati değiştirilse bile süre uzamaz. 5 dakika dokunulmayınca kilitlenme ayrıca sürer. Kilidi açınca kaldığın yere dönersin: 2FA'daysan 2FA'ya, bir kaydın, kartın ya da notun ayrıntısındaysan ona.
- **Parmak izi:** Ayarlar → Kilit → **Parmak iziyle aç**. Telefonunda parmak izi kayıtlı olmalı. Ana parola her zaman geçerlidir. Telefona yeni bir parmak izi eklersen ya da ekran kilidini kaldırırsan güvenlik gereği parmak iziyle açma kapanır; ana parolayla açıp yeniden açabilirsin.
- **Yanlış parola:** Birkaç hatalı denemeden sonra yeni deneme için kısa bir süre beklemen gerekir; süre denemeler arttıkça uzar.
- **Parolamı unuttum:** Kilit ekranındaki bu bağlantıyla kurtarma anahtarını girip kasayı açarsın, ardından yeni bir ana parola belirlersin.
- **Kurtarma anahtarını kaybettiysen:** Ayarlar → Kilit → **Yeni kurtarma anahtarı**. Ana parolanı girersin, yeni anahtar bir kez gösterilir; kâğıda yaz ya da **Dosyaya kaydet** ile kaydet, sonra geri yazınca kaydedilir. Bu sırada başka bir uygulamaya geçersen kasa kilitlenir ve yenileme iptal olur; eski anahtar geçerli kalır ve KeyKey bunu kilidi açınca söyler. Eski anahtar artık bu kasayı açmaz, ama daha önce aldığın yedekleri açmaya devam eder; yeni bir yedek alıp eskilerini sil.
- **Ana parolayı değiştirmek için:** Ayarlar → Kilit → **Ana parolayı değiştir**. Daha önce aldığın yedekler, otomatik yedek klasöründekiler de, eski parolayla açılmaya devam eder; değişiklikten sonra çıkan nottan yeni bir yedek alıp eskilerini silebilirsin. Otomatik yedek açıksa yeni parolalı yedek hemen klasöre yazılır.

## Parolalar

<img src="../design/kilavuz/04-kasa-listesi.webp" width="240" alt="Kasa listesi"> <img src="../design/kilavuz/05-kayit-ayrintisi.webp" width="240" alt="Kayıt ayrıntısı">

Alttaki menü tek bir haptır: **Ana sayfa**, **Kasa**, ortada turuncu **+**, **2FA** ve **Ayarlar**.

- **Ana sayfa:** selamlama, kasanın sağlığı (dokununca parola raporu açılır), son kullandığın kayıtlar ve 2FA kodların. Yedek alma zamanı geldiyse hatırlatma da burada çıkar.
- **Kasa:** üstte arama, altında **Favoriler**, **Parolalar**, **Kartlar** ve **Notlar** bölümleri, klasörlerin ve çöp kutusu. Bir bölümün başlığına dokununca o türün bütün listesi açılır; orada arayabilir, klasöre göre süzebilir, sağ üstteki **⋮** menüsünden ada ya da son değişene göre sıralayabilirsin. Seçimin kilitten sonra da kalır.

Parola satırının sağındaki simge parolayı doğrudan kopyalar. Etkin sekmeye yeniden dokunmak bir üst ekrana döner.

**Birden çok kaydı birlikte taşımak ya da silmek için** bir satıra uzun bas: seçim başlar ve üstte seçili sayısı görünür. Başka satırlara dokunarak seçer ya da bırakırsın. Üstteki düğmelerle **Tümünü seç** (yalnızca arama ve süzgeçte görünenler), **Klasöre taşı** (var olan bir klasör, yeni klasör ya da **Klasörden çıkar**) ve **Çöp kutusuna taşı**; çöpe taşıdıktan sonra alttaki **Geri al** hepsini geri getirir. Kartlar ve Notlar listelerinde de aynıdır. Geri tuşu ya da soldaki **×** seçimi kapatır.

Kasa boşken başka bir uygulamadan **İçe aktar** ya da **Yedekten geri yükle** kısayollarını da görürsün.

Bir kayda dokununca ayrıntıları açılır: kullanıcı adı, parola, bağlı 2FA kodu, web adresi ve klasör bir kutuda, özel alanlar ve not altında. Her satırın yanında kopyalama düğmesi var. Parola **Göster**'e dokunana kadar gizli kalır. Adın altındaki yuvarlak düğmeler **Düzenle**, **Favori** ve **Siteyi aç**; en alttaki düğmeler kullanıcı adını ve parolayı kopyalar. Çöpe taşımak için sağ üstteki **⋮** menüsünü kullan.

**Kopyalanan parola 30 saniye sonra panodan kendiliğinden silinir.** Android 13 ve üstünde pano önizlemesinde de görünmez.

### Yeni parola

<img src="../design/kilavuz/06-ekle-paneli.webp" width="240" alt="Ekle paneli"> <img src="../design/kilavuz/07-yeni-parola.webp" width="240" alt="Yeni parola formu"> <img src="../design/kilavuz/08-parola-uretici.webp" width="240" alt="Parola üretici">

1. Alttaki turuncu **+** düğmesine dokun ve **Parola**'yı seç.
2. Ad, kullanıcı adı, parola ve web adresini yaz. Not, klasör, özel alan ve başka site **Daha fazla seçenek**'in altında. Klasör kutusu var olan klasörlerini önerir.
3. Yeni bir parola istiyorsan **Üret**'e dokun. Rastgele karakterlerden ya da kelimelerden (**Parola cümlesi**) parola üretebilir, uzunluğunu ve içereceği karakterleri seçebilirsin. **Bunu kullan** parolayı forma koyar; seçtiğin uzunluk ve türler bir dahaki sefere hatırlanır.
4. **Kaydet**.

Bir parolayı değiştirdiğinde eskisi kaydın geçmişinde kalır.

### Çöp kutusu ve parola raporu

- **Çöp kutusu:** Kasa'nın en altındaki **Çöp kutusu** bölümünde her türün kendi satırı var (**Silinen parolalar**, **Silinen kartlar**, **Silinen notlar**). Sildiğin kayıtlar burada 30 gün durur, sonra kalıcı olarak silinir. Yanlışlıkla sildiğini buradan geri yüklersin. Çöp kutusunun **⋮** menüsünde **Tümünü geri yükle** ve onay isteyen **Çöpü boşalt** var.
- **Parola raporu:** Ana sayfadaki kasa sağlığı kartına ya da Kasa'nın **⋮** menüsündeki **Parola raporu**'na dokun. Zayıf ve birden çok kayıtta kullandığın parolaları gösterir. Bunlar telefonda hesaplanır, hiçbir yere gönderilmez. İnternete yalnızca aşağıdaki sızıntı kontrolü çıkar, o da sen dokununca.
- **Sızıntı kontrolü:** Raporun en üstündeki **İnternetten denetle**, parolalarının bilinen veri sızıntılarında görülüp görülmediğini Have I Been Pwned'a sorar. Parolanın kendisi gitmez: yalnızca özetinin ilk 5 karakteri gider, karşılaştırma telefonda yapılır. Have I Been Pwned IP adresini görür. Sızıntılarda görülen parolalar kaç kez görüldükleriyle listelenir; kayda dokunup parolayı değiştir, aynı parolayı kullandığın başka yerler varsa onları da. "Görülmedi" demek "güvenli" demek değildir. Sonuç kaydedilmez; ekrandan çıkınca ya da kasa kilitlenince silinir. Bağlantı yoksa "Denetlenemedi" yazar, **Yeniden dene** ile tekrar denersin.

## Kartlar ve güvenli notlar

Kartlar Kasa'nın **Kartlar** bölümünde cüzdandaki gibi yan yana, notlar **Notlar** bölümünde durur. Silinenler Kasa'nın **Çöp kutusu** bölümünde, kendi satırlarında.

**Kart eklemek için:** **+** → **Kart**. Kartın adını (örneğin "Maaş kartı"), kart sahibini, numarayı, son kullanma tarihini (AA/YY), güvenlik kodunu ve istersen PIN'i yaz. Numarayı yazarken ya da yapıştırırken boşluk ve tireler kendiliğinden düzelir; marka (Visa, Mastercard, Troy…) numaradan anlaşılır. Numara bir kart numarasına benzemiyorsa altında uyarı çıkar ama yine kaydedebilirsin.

- Listede kartın yalnızca son dört hanesi ve son kullanma tarihi görünür; süresi geçmişse **Süresi doldu** yazar. Satırın sağındaki düğme numarayı kopyalar.
- Ayrıntı ekranında numara, güvenlik kodu ve PIN gizli gelir; **Göster**'e dokununca açılır. Kopyalanan değer 30 saniye sonra panodan silinir.

**Güvenli not eklemek için:** **+** → **Güvenli not**. Wi-Fi parolası, kapı kodu, kurtarma kodları gibi bir kayda uymayan sırlar için. Bir not en çok 64 KB metin taşır; fazlasını yapıştırırsan eklenmez ve bunu söyler.

- Listede notun yalnızca adı görünür, metni görünmez. Arama da yalnızca ada ve klasöre bakar.
- Ayrıntı ekranında metnin bir kısmını seçip **Kopyala** diyebilir ya da **Metni kopyala** ile hepsini kopyalayabilirsin. Kopyalanan metin de 30 saniye sonra panodan silinir.

Kartlar ve notlar da klasöre konabilir, favorilere eklenebilir; sildiğinde çöp kutusuna gider. Yedeğe, otomatik yedeğe ve şifresiz dışa aktarmaya (JSON) girerler.

Düzenleme ekranlarında bir metni seçip **Kopyala** ya da **Kes** dersen o da 30 saniye sonra panodan silinir.

## 2FA kodları

<img src="../design/kilavuz/09-2fa-kodlari.webp" width="240" alt="2FA kodları">

KeyKey, Google Authenticator gibi bir doğrulama uygulamasının yerini tutar: giriş yaparken istenen 6 haneli kodları üretir.

**Hesap eklemek için** **+** → **2FA kodu**, sonra:

- **QR kodu tara:** Sitenin iki adımlı doğrulama ayarında gösterdiği QR kodunu kamerayla okut.
- **Görseldeki QR kodunu oku:** QR kodun ekran görüntüsü ya da fotoğrafı varsa onu seç.
- **Anahtarı elle gir:** Site QR yerine bir metin anahtarı veriyorsa onu yaz.
- **Başka uygulamadan aktar:** Google Authenticator'ın dışa aktarma QR'ları, Aegis ve 2FAS dosyaları.

Henüz hesabın yoksa listedeki **Başka uygulamadan aktar** kısayolu da aynı yere götürür. Aynı gizli anahtarla bir hesap zaten varsa (çöp kutusundakiler de) KeyKey uyarır; istersen yine de eklersin.

**Steam Guard:** Steam hesabını Aegis ya da 2FAS'tan aktarabilir, Steam bağlantısını taratabilir ya da elle eklerken **Gelişmiş** altında **Steam Guard** türünü seçebilirsin. Kod 5 karakterdir (harf ve rakam). Steam'in kendi uygulamasındaki giriş ve takas onayları KeyKey'de yoktur, yalnızca kod üretilir.

**Kullanırken:** Koda dokununca kopyalanır. Sağdaki halka kodun kaç saniye daha geçerli olduğunu gösterir; son saniyelerde atmaya başlar. Satıra uzun basınca düzenleme, favori ve silme seçenekleri açılır.

Bir parola kaydıyla aynı siteye ait 2FA hesabı o kayda bağlanabilir. Kodu o zaman kaydın ayrıntısında da görürsün.

**Ek onay (isteğe bağlı):** Ayarlar → Gizlilik → **2FA kodlarını göstermeden önce doğrula** açıksa, kodlar gösterilmeden önce parmak izi ya da ana parola istenir. Kilidi açık telefonun başkasının eline geçmesine karşı ek bir katmandır.

## Otomatik doldurma

<img src="../design/kilavuz/13-ayarlar-doldurma.webp" width="240" alt="Otomatik doldurma ayarları">

KeyKey, uygulamalardaki ve Chrome'daki giriş formlarını ve ödeme formlarındaki kart bilgilerini doldurabilir, yeni girdiğin parolaları kaydetmeyi önerebilir.

**Açmak için:**

1. Ayarlar → Otomatik doldurma → **Doldurma servisi**'ne dokun ve açılan listeden **KeyKey**'i seç.
2. Chrome kullanıyorsan **Chrome'da otomatik doldurma**'ya dokun. Chrome'un ayarında "başka bir servisle otomatik doldurma" seçeneğini seç, ardından Chrome'un gösterdiği **Chrome'u yeniden başlat** düğmesine dokun. Dokunmazsan seçim kaybolur.

**Kullanırken:**

- Bir giriş kutusuna dokununca klavyenin üstünde ya da kutunun altında **KeyKey ile doldur** önerisi çıkar. Dokunursun, KeyKey'i parmak izi ya da ana parolayla açarsın.
- Öneri kendiliğinden çıkmazsa kutuya basılı tut ve açılan menüden (gerekirse üç nokta altından) **Otomatik doldur**'a dokun; öneri kutunun yanında açılır.
- O uygulamaya ya da siteye ait tek bir kayıt varsa hemen doldurulur ve "… dolduruldu" bildirimi çıkar. Birden fazla varsa listeden seçersin.
- **Uyarılar:** KeyKey bir şeyden emin olmadığında doldurmadan önce sorar. Örneğin kayıt bu uygulamaya bağlı değilse, sayfa şifresiz (`http`) bağlantıyla açılmışsa ya da uygulamanın imzası kayıttakinden farklıysa (sahte uygulama olabilir). Uyarıyı okumadan geçme.
- İlk kez bir uygulamada doldururken kaydı o uygulamaya bağlayabilirsin; sonraki seferler kendiliğinden eşleşir. Bağlama, uygulamanın imza sertifikasıyla yapılır, yani aynı adı taşıyan sahte bir uygulama eşleşmez.
- **Uygulamanın sitesi:** Uygulama bir sitenin resmî uygulamasıysa ve site bunu onaylıyorsa, o sitenin kaydı uygulamada da kendiliğinden eşleşir; ilk doldurmada uygulama kayda kendisi bağlanır. Android 12 ve üstünde Android'in zaten doğruladığı siteler kullanılır, internete çıkılmaz. Android'in doğrulamadığı durumlar için Ayarlar → Otomatik doldurma → **Uygulamanın sitesini internetten doğrula**'yı açabilirsin (varsayılan kapalı): KeyKey o zaman sitenin `assetlinks.json` dosyasını okur. Siteye kasandan bir şey gitmez ([gizlilik](../site/gizlilik.md#uygulamanın-sitesini-doğrulama)).
- **Kaydetme:** Yeni bir hesap açtığında ya da parolanı değiştirdiğinde Android kaydetmeyi önerir. KeyKey'in ekranında kaydı görür, istersen düzenleyip kaydedersin. Kayıt uygulamaya bağlanır ve uygulamanın simgesini alır. Uygulamanın doğrulanmış bir sitesi varsa (Android'in doğruladığı ya da, **Siteleri internetten doğrula** açıksa, sitenin uygulamayı onayladığı) o da kayda adres olarak girer ve ekranda **Bağlanacak site** satırında görünür; böylece kayıt o sitede tarayıcıda ve Windows'ta da bulunur. Bağlı uygulamaların simgeleri kayıtla taşındığı için Windows'ta da görünür; önceden bağladığın kayıtlara simge, KeyKey telefonda açıkken kendiliğinden eklenir.
- **2FA kodu:** Doldurduğun kayda bağlı bir 2FA hesabı varsa güncel kod panoya kopyalanır; kod kutusuna yapıştırman yeter. Ayarlar'daki **Doldurduktan sonra 2FA kodunu kopyala** ile kapatılabilir.
- **Yanlış yerde öneri:** KeyKey mesaj, yorum, yanıt ve arama kutularında öneri çıkarmaz. Yine de bir uygulamada istemediğin yerde çıkarsa **KeyKey ile doldur** önerisine uzun bas ve **Önerme**'yi seç; ya da öneriye dokunup açılan pencerenin altındaki **Bu uygulamada önerme**'ye dokun. KeyKey o uygulamada artık ne doldurmayı ne kaydetmeyi önerir; o an açık olan ekrandaki öneri, ekrandan çıkınca kaybolur. Tarayıcıda bu, o tarayıcıdaki bütün siteler demektir. Geri açmak için Ayarlar → Otomatik doldurma → **Önerilmeyen uygulamalar**'da uygulamanın yanındaki **Yeniden öner**'e dokun.

**Kart doldurma:**

- Ödeme formunda kart numarası, kart sahibi, son kullanma ya da güvenlik kodu kutusuna dokununca **KeyKey ile kart doldur** önerisi çıkar. KeyKey'i açarsın, kartlarının listesinden birini seçersin; numara, kart sahibi, son kullanma ve güvenlik kodu birlikte dolar. PIN hiçbir yere doldurulmaz.
- Bazı uygulamalar kutularının adını sisteme bildirmez; böyle bir kart formunda KeyKey yanlış kutuya yazmamak için kartı seçtikten sonra önce dokunduğun kutunun **Kart numarası** mı **Kart üzerindeki isim** mi olduğunu, ardından kartında varsa öteki bilginin hangi kutuda olduğunu sorar. İstersen ikisini tek seferde, istersen **Yalnızca bunu doldur** ile yalnızca dokunduğun kutuyu doldurursun.
- Bazı uygulamalarda ay ve yıl gibi açılır kutular dışarıdan doldurmaya kapalıdır; KeyKey doldurabildiği kutuları doldurur, o kutuları kendin seçersin.
- Kart hiçbir siteye ya da uygulamaya bağlı değildir, bu yüzden her seferinde listeden seçersin. Listenin başlığında kartın gideceği site ya da uygulama yazar; seçmeden önce ona bak.
- Sayfa şifresiz (`http`) bağlantıyla açılmışsa KeyKey doldurmadan önce uyarır.
- Kasanda kart yoksa da öneri çıkar (KeyKey kasayı açmadan kartın olup olmadığını bilemez); liste kart olmadığını söyler.
- Forma elle yazdığın yeni bir kartı KeyKey kaydetmeyi önermez; kartı **+** → **Kart** ile eklersin.

## Passkey'ler

Passkey, parolanın yerine geçen bir giriş anahtarıdır: site senin yerine bir parola saklamaz, telefonun girişte bir imza atar. Sızdırılamaz ve sahte bir siteye girilemez. KeyKey, **Android 14 ve üstünde** passkey'lerini kasanda tutabilir; kasan gibi yedeğe ve senkrona girer, yeni telefona geçer.

**Açmak için:** Ayarlar → Otomatik doldurma → **Passkey sağlayıcısı**'na dokun. Android'in parola ve passkey hizmetleri ayarı açılır (adı Android sürümüne göre "Parolalar ve hesaplar" ya da "Parolalar ve passkey'ler"); orada **KeyKey**'i tercih edilen hizmet olarak seç. Bu satır Android 13 ve öncesinde görünmez.

- **Oluşturmak:** Bir sitede ya da uygulamada "passkey oluştur" dediğinde Android'in penceresinde **KeyKey**'i seç. KeyKey'in kilidini açarsın; site, hesap ve passkey'in kaydedileceği kayıt gösterilir. **Passkey oluştur**'a dokununca passkey o sitenin kaydına eklenir; kayıt yoksa yeni bir kayıt açılır.
- **Giriş:** Site passkey istediğinde Android'in penceresinde **KeyKey'in kilidini aç**'a dokun ve kasayı aç. O sitenin hesapları aynı pencerede listelenir; birini seçince giriş yapılır. KeyKey, kasa kilitliyken hangi sitelerde passkey'in olduğunu kimseye söylemez; bu yüzden pencere önce kilit açmayı ister.
- **Uyarı:** Passkey'i bir uygulama istiyorsa ve KeyKey uygulamanın o siteye ait olduğunu doğrulayamazsa uyarır. Uygulamayı tanımıyorsan vazgeç.
- **Kayıtta:** Passkey'li kayıtların listede adının yanında küçük bir anahtar simgesi olur. Kayda dokununca passkey'in sitesini, hesabını ve oluşturulduğu tarihi görürsün; **Passkey'i sil** ile silebilirsin (onay ister). Siteden de kaldırmak istersen sitenin hesap ayarlarına gir. Kaydı düzenlemek passkey'lere dokunmaz.
- KeyKey yalnızca en yaygın passkey türünü (ES256) destekler. Başka bir tür isteyen site "desteklenmiyor" der.

## Yedekleme ve yeni telefona geçiş

<img src="../design/kilavuz/11-yedek-hatirlatma.webp" width="240" alt="Yedek hatırlatması"> <img src="../design/kilavuz/12-ayarlar.webp" width="240" alt="Ayarlar">

KeyKey verilerini kendiliğinden hiçbir yere göndermediği için **telefon kaybolursa ya da bozulursa yedeğin yoksa kasan da gider.** Yedek almayı alışkanlık edin. [Senkron](#senkron) yedeğin yerine geçmez.

**Yedek almak için:** Ayarlar'ın en üstündeki **Yedekle**'ye dokun ve dosyanın kaydedileceği yeri seç. Drive gibi bir bulut klasörü seçebilirsin; KeyKey yalnızca dosyayı oraya bırakır; dosyayı buluta Drive uygulaması taşır.

- Yedek dosyası (`.keykey`) şifrelidir. Yedeği aldığın andaki ana parolanla ya da kurtarma anahtarınla açılır.
- Son yedekten sonra bir şey değiştiyse ve yedek 14 günden eskiyse kasa ekranında hatırlatma çıkar. **Sonra** dersen 7 gün susar.

**Otomatik yedek:** Ayarlar → Yedek → **Otomatik yedek**'i aç ve bir klasör seç. Kasa açıkken bir kayıt değişince KeyKey o klasöre kendiliğinden şifreli bir yedek yazar.

- Yedekler elle aldığın yedekle aynıdır ve aynı yolla geri yüklenir.
- En yeni 5 yedek ve son 14 günün her birinin son yedeği tutulur, daha eskileri silinir. Elle aldığın yedeklere dokunulmaz.
- Aynı klasörü iki telefonda kullanabilirsin; dosya adının sonundaki altı karakter telefonu ayırır ve her telefon yalnızca kendi yedeklerini siler. KeyKey'i silip yeniden kurarsan eski kurulumun otomatik yedekleri silinmez; artık gerekmiyorlarsa elle silebilirsin.
- Telefon kaybolduğunda yedeklerin de gitmemesi için Syncthing ya da Nextcloud gibi bir eşitleme uygulamasının klasörünü seç. Google Drive klasör listesinde çıkmayabilir; Drive'a elle yedek almaya devam edebilirsin.
- Android 11 ve üstünde depolamanın kökü ve İndirilenler'in kendisi seçilemez; içinde bir klasör aç (seçicideki **Yeni klasör**) ve onu seç.
- Klasöre erişilemezse (klasör silindiyse ya da yedeği başka telefona taşıdıysan) Ayarlar'da ve yedek kartında uyarı çıkar; **Klasörü değiştir** ile yeniden seç.

**Yeni telefonda:** KeyKey'i kur, ilk ekranda **Yedekten geri yükle**'ye dokun, yedek dosyasını seç ve yedeği aldığın andaki ana parolayı ya da kurtarma anahtarını gir. Kasan olduğu gibi gelir. Parmak izini yeni telefonda yeniden açman gerekir.

**Açık bir kasaya geri yüklemek için:** Ayarlar → Yedek → **Yedekten geri yükle**. İki seçenek çıkar:

- **Birleştir:** Yedekteki kayıtlar kasana eklenir. Aynı kayıt iki yerde de varsa daha yeni olan kalır.
- **Değiştir:** Kasan (parolalar, kartlar, notlar ve 2FA hesapları) silinir, yerine yedek gelir. Geri alınamaz, bu yüzden ayrıca onay ister.

## Senkron

Senkron, kasanı aynı kasayı kullanan telefonların (ya da telefon ve tabletin) arasında eşitler: birinde eklediğin parola ötekinde de görünür. KeyKey'in sunucusu yoktur; eşitleme senin seçtiğin yer üzerinden olur: **Google Drive** ya da kendi **WebDAV** sunucun (Nextcloud, ownCloud ya da başka bir WebDAV sunucusu). Kasanın oraya giden kopyası ana parolanla şifrelidir; ne Google ne de sunucu içeriğini okuyabilir.

**Açmak için:** Ayarlar → Senkron → **Cihazlar arası eşitleme**, sonra yeri seç.

**Google Drive ile (1.14.0):**

1. **Google Drive**'a dokun, açıklamayı oku, **Google hesabını seç**'e dokun.
2. Hesabını seç ve Google'ın penceresinde KeyKey'e izin ver. KeyKey yalnızca Drive'ında kendine ayrılmış gizli bir klasörü görür; öteki dosyalarını göremez. Bu klasör Drive'ın dosya listesinde görünmez.
3. Drive boşsa ya da bu kasanınsa senkron hemen açılır.

Google Play hizmetleri olmayan telefonlarda Google Drive seçilemez; kendi sunucunu kullanabilirsin. İzni Google hesabından kaldırırsan eşitleme durur ve senkron ekranında **Yeniden bağlan** çıkar.

**Kendi sunucunla (WebDAV):**

1. Sunucunda KeyKey için boş bir klasör aç. Nextcloud'da klasörün WebDAV adresi Dosyalar → sol alttaki **Dosya ayarları** → **WebDAV** altında yazar; sonuna klasörün adını ekle (örneğin `https://bulut.ornek.com/remote.php/dav/files/furkan/KeyKey/`).
2. Sunucuda KeyKey için ayrı bir **uygulama parolası** oluştur (Nextcloud: Ayarlar → Güvenlik → **Yeni uygulama parolası oluştur**). Hesabının asıl parolasını kullanma: uygulama parolası tek başına iptal edilebilir.
3. KeyKey'de **Kendi sunucum (WebDAV)**'a dokun, adresi, kullanıcı adını ve uygulama parolasını yaz, **Bağlan**'a dokun. Klasör boşsa ya da bu kasanınsa açıklamayı okuyup **Aç**'a dokun.

- Kasa açılınca, bir kayıt değişince (birkaç saniye sonra), uygulamaya döndüğünde (son eşitlemeden bir dakika geçtiyse) ve **Şimdi eşitle**'ye dokununca eşitlenir. Kasa kilitliyken eşitlenmez.
- Aynı kayıt iki telefonda değişirse **en son değişen** kalır. Kaybeden parola kaydın parola geçmişine eklenir.
- Bir telefonda kalıcı sildiğin kayıt öteki telefonlardan da silinir. Çöp kutusuna atılan kayıt öteki telefonlarda da çöp kutusuna gider.
- Ana parolayı ya da kurtarma anahtarını bir telefonda değiştirirsen öteki telefonlar eşitlenince yenisini alır ve bunu bir kez söyler. Parmak izi her telefonda ayrıca açılır.
- Telefonun saati çok ilerideyse (24 saatten fazla) o telefonun dosyası alınmaz ve senkron ekranında söylenir.
- **Cihazlar** listesinde klasörü kullanan cihazları görürsün. Bir cihazı **Kaldır**'la çıkardığında o cihaz bir sonraki eşitlemesinde senkronu kendisi kapatır. Pencerede seçersin: **Cihazdaki verileri koru** (varsayılan; kayıtlar o cihazda kalır) ya da **Cihazdaki verileri sil** (o cihazın kasası, ayarları, parmak izi ya da Windows Hello'su silinir ve cihaz ilk kurulum ekranına döner; seçtiğin klasördeki otomatik yedekler kalır). Cihaz bunu ancak kasasını açıp internete bağlanınca yapar.
- **Senkronu kapat** bu cihazda senkronu kapatır; istersen bu cihazın sunucudaki ya da Drive'daki dosyasını da siler. Kasan cihazda kalır. **Bütün cihazlarda kapat**'ı işaretlersen öteki cihazlar da bir sonraki eşitlemelerinde kapanır ve sunucudaki bütün senkron dosyaları silinir; burada da öteki cihazlardaki verilerin korunmasını ya da silinmesini seçersin. Her cihazdaki kayıtlar, silinmedikçe, o cihazda kalır.
- Senkronu başka bir cihaz kapattıysa Senkron ekranında hangi cihazın ne zaman kapattığı yazar. Senkronu yeniden açabilirsin; eski kapatma bildirimleri o zaman geçersiz olur. Google Drive'da KeyKey'in izni kaldırılmaz, çünkü aynı hesabı kullanan öteki telefonlar da dururdu; kaldırmak istersen: Google hesabı → Güvenlik → Üçüncü taraf bağlantıları.

**Yeni telefonda:** KeyKey'i kur, ilk ekranda **Senkrondan kur**'a dokun ve öteki telefonun kullandığı yeri seç: Google Drive'da aynı Google hesabını seç; WebDAV'da aynı adresi, kullanıcı adını ve uygulama parolasını yaz (yeni telefon için ayrı bir uygulama parolası da açabilirsin). Sonra öteki telefondaki ana parolanı gir. Kasa en yeni dosyadan kurulur ve senkron açık gelir.

**İki telefonda ayrı kasalar varsa:** İkincisinde senkronu açarken klasörde başka bir kasa olduğu söylenir. **Bu cihazı o kasaya kat** dersen klasördeki kasanın ana parolasını ya da kurtarma anahtarını girersin; bu telefonun kayıtları o kasaya eklenir. Bundan sonra bu telefonda o kasanın ana parolası geçerlidir; eskisi ve eski kurtarma anahtarı geçmez.

**Senkron açıkken yedekten geri yükleme:** Birleştirince yedekteki kayıtlar bütün telefonlarda geri gelir. Değiştirince yedekteki kayıtlar bütün telefonlarda yedekteki haline döner; yedekte olmayan kayıtlar öteki telefonlardan geri gelir, yani senkron açıkken geri yükleme hiçbir kaydı silmez. Başka bir kasanın yedeğiyle değiştirirsen bu telefonda senkron kapanır.

> [!IMPORTANT]
> **Telefonun kaybolur ya da çalınırsa:** WebDAV'da sunucuda o telefonun uygulama parolasını hemen iptal et (Nextcloud: Ayarlar → Güvenlik → oturumlar ve uygulama parolaları). Google Drive'da Google hesabında o telefonun oturumunu kapat (Google hesabı → Güvenlik → Cihazların); ya da KeyKey'in iznini kaldır (Üçüncü taraf bağlantıları), bu öteki telefonları da durdurur, onlarda **Yeniden bağlan**'a dokunursun. Kasası açık bir telefon, durdurulana kadar eşitlemeye devam eder. Sonra kalan cihazda Cihazlar listesinden o telefonu **Kaldır**; istersen **Cihazdaki verileri sil**'i seç: telefon kasasını açıp internete bağlanırsa kasası silinir. Bu tek başına yetmez, çünkü telefonu interneti kapalıyken açan biri onu görmez; izni ya da uygulama parolasını iptal etmek şarttır.
>
> **Ana parolanın başkasının eline geçtiğinden şüphelenirsen:** Ana parolayı değiştirmek yetmez. Bu bir iptal değildir: sunucunun dosya geçmişindeki, çöp kutusundaki ya da kullanılmayan bir telefonun dosyasındaki eski kopyalar eski parolayla açılır ve kasanın anahtarını verir; o anahtar sonraki bütün senkron dosyalarını da açar. Güvenli yol kasayı **yeni bir kasaya taşımaktır:** önce bir yedek al, sonra KeyKey'in verilerini sil (telefonun ayarlarında KeyKey → Depolama → Verileri temizle) ve ilk ekranda **Kasa oluştur** ile yeni bir ana parolayla yeni kasa kur. İlk ekrandaki **Yedekten geri yükle** eski kasayı aynı anahtarla geri kurar, bu iş için değil. Kasa açılınca Ayarlar → **Yedekten geri yükle** ile yedeği seç ve **Birleştir**: kayıtlar yeni kasanın anahtarıyla yeniden şifrelenir. Yeni kasa için sunucuda **yeni ya da boş bir klasör** kullan; eski klasörde eski kasanın dosyaları durduğu için senkron "başka bir kasa" der. Eski klasörü, sunucunun dosya geçmişini ve çöp kutusunu sil, öteki telefonları da yeni kasayla senkrondan kur. Google Drive'da önce eski kasanın dosyalarını sil: Drive'ın web sitesinde Ayarlar → Uygulamaları yönet → KeyKey → Seçenekler → **Gizli uygulama verilerini sil**.

Senkron bir yedek değildir: yanlışlıkla sildiğin kayıt bütün telefonlardan silinir. Yedek almayı sürdür.

## Başka uygulamalardan geçiş

<img src="../design/kilavuz/10-ice-aktarma.webp" width="240" alt="Parola içe aktarma">

**Parolalar, kartlar ve notlar:** Ayarlar → İçe ve dışa aktar → **İçe aktar**. Bitwarden (şifresiz JSON ya da CSV), Chrome, Firefox ve KeePassXC dışa aktarma dosyalarını okur. Kayıtlar eklenmeden önce liste halinde gösterilir; kasanda zaten olanlar işaretlenir ve seçilmez. Bitwarden ve KeePassXC'deki 2FA anahtarları da 2FA hesabı olarak eklenir; passkey'leri de (1.11.0) kayıtlarıyla birlikte gelir ve önizleme kaç passkey alınacağını söyler. Bitwarden'daki kartlar ve güvenli notlar da alınır. Karta uymayan bir değer (örneğin harf içeren bir numara) atılmaz, kartın notuna yazılır ve listede bunu görürsün; Bitwarden'da `PIN` adlı bir alan varsa kartın PIN'i olur.

> [!WARNING]
> Dışa aktarma dosyası şifresizdir; içinde bütün parolaların düz metin olarak durur. İçe aktardıktan sonra dosyayı Dosyalar uygulamasından ya da Drive'dan kendin sil. KeyKey bu dosyayı silemez.

**KeePass'tan geçmek:** KeePass 2, KeePassXC, KeePassDX ya da Keepass2Android kullanıyorsan dışa aktarmana gerek yok: aynı **İçe aktar** düğmesiyle `.kdbx` dosyasının kendisini seç. KeyKey dosyanın KeePass olduğunu anlar ve **KeePass dosyasını aç** ekranını gösterir. KeePass'taki ana parolanı yaz; anahtar dosyası kullanıyorsan **Anahtar dosyası seç** ile onu da seç (yalnız anahtar dosyasıyla korunan dosyada parola kutusunu boş bırak). **Aç**'a dokun. KeePass dosyaları parola denemelerini yavaşlatmak için bilerek yavaş açılır; birkaç saniye sürebilir. Sonra aynı önizleme gelir.

- Gruplar klasör olur, alt gruplar `İş/Projeler` gibi. TOTP alanları 2FA hesabı olur ve kayda bağlanır; ek alanlar özel alan olarak gelir, KeePass'ta korumalı olanlar gizli alan olur.
- Yalnızca notu olan kayıtlar güvenli not olur.
- Çöp kutusundaki kayıtlar ve dosya ekleri alınmaz; önizleme kaç tane olduğunu söyler. Kayıt geçmişi, simgeler ve etiketler de alınmaz.
- YubiKey ya da Windows hesabıyla korunan dosyalar ve KeePass 1 (`.kdb`) dosyaları açılamaz. KeePass 1 dosyasını KeePass 2 ya da KeePassXC'de açıp yeniden kaydedersen olur.
- `.kdbx` dosyası şifreli olduğu için silmen gerekmez; ana parolan ve anahtar dosyan KeyKey'e kaydedilmez.

**2FA hesapları:** Ayarlar → İçe ve dışa aktar → **2FA hesaplarını içe aktar** (Aegis, 2FAS), ya da **+** → **2FA kodu** → **Başka uygulamadan aktar** (Google Authenticator'ın dışa aktarma QR'ları da). Şifreli dosyalar için o uygulamada belirlediğin parola istenir.

**KeyKey'den ayrılmak istersen:** Ayarlar → İçe ve dışa aktar → **Şifresiz dışa aktar**. Önce biçimi seçersin: **CSV** çoğu parola yöneticisinin okuduğu biçimdir ama kartları taşımaz; **JSON** Bitwarden'ın biçimidir ve kartlar dahil her şeyi taşır. Steam hesapları Bitwarden'ın `steam://` biçimiyle yazılır. Dosya şifresiz olduğu için önce uyarı çıkar ve kimliğini doğrulaman istenir. Passkey'ler bu dosyaya yazılmaz; yeni parola yöneticisinde sitelere yeniden passkey eklemen gerekir.

## Görünüm

<img src="../design/kilavuz/14-tema-secimi.webp" width="240" alt="Tema seçimi"> <img src="../design/kilavuz/15-koyu-tema.webp" width="240" alt="Koyu tema">

Ayarlar → Görünüm → **Tema**: **Sistem** (telefonunun ayarını izler), **Açık** ya da **Koyu**. Seçim kilit ekranında ve otomatik doldurma penceresinde de geçerlidir.

Telefonunda "Animasyonları kaldır" erişilebilirlik ayarı açıksa KeyKey'in hareketleri de kapanır.

**Klavye:** KeyKey bütün kutuları öğrenmeyen bir klavyeyle açar; bu klavyede büyük harf ve adres tuşları yoktur. Ayarlar → Gizlilik → **Gizli olmayan kutularda normal klavye** açıksa kayıt adı, klasör, arama ve 2FA servis adı normal klavyeyle (kelime başı büyük harf), web adresi adres klavyesiyle açılır; klavye bu kutularda öneri de gösterir. Bu kutulara yazdıkların klavyenin sözlüğüne ve bulutuna girebilir. Parola, kullanıcı adı, notlar ve kart bilgileri her zaman öğrenmeyen klavyeyle açılır.

Ayarlar → Hakkında → **Lisanslar**: önce KeyKey'in kendi lisansı (GPL-3.0), sonra KeyKey'in kullandığı parçalar ne işe yaradıklarıyla (şifreleme, veritabanı, QR kod okuma, sözcük listeleri…), en sonda bütün paketlerin lisans metinleri.

Ayarlar → Hakkında'daki **KeyKey'in sitesi** bağlantısı [ana sayfayı](https://audrqq.com/keykey/), **Sorun bildir** ise [iletişim bölümünü](https://audrqq.com/keykey/#iletisim) açar.

## Windows

KeyKey 1.15.0'dan itibaren Windows 11'de (x64) de çalışır. Kasa, parolalar, kartlar, notlar, 2FA kodları, yedek, içe aktarma ve senkron telefondakiyle aynıdır. Android'deki otomatik doldurmanın yerine Windows'ta [kısayolla doldurma](#kısayolla-doldurma) var; passkey ve kamerayla QR okuma yalnızca telefonda.

**Kurulum.** İki yol var:

- **[KeyKey'in sitesinden Windows kurucusunu indir](https://audrqq.com/keykey/#indir)** (önerilen). Kurucu yönetici izni istemez ve kendi kullanıcı klasörüne kurar. PowerShell'de `Get-FileHash .\KeyKey-<sürüm>-windows-x64-kurulum.exe` çalıştır. Sonucu [sürüm bilgisindeki](https://audrqq.com/keykey/indir/surum.json) aynı dosyanın `sha256` değeriyle karşılaştır. Kurucu imzasız olduğu için Windows SmartScreen uyarı verir (**Ek bilgi** → **Yine de çalıştır**).
- **[Microsoft Store](https://apps.microsoft.com/detail/9N6RL9152D21)** paketini Microsoft imzalar ve günceller.

**Kurucuyla yüklediysen** KeyKey yeni sürüm çıktığında ana sayfada bir şerit gösterir. 1.26.1'den itibaren sürüm bilgisi ve kurucu KeyKey'in sitesinden gelir. **Yenilikler** sürüm notlarını açar. **Kur**'a basıp onayladığında KeyKey kurucuyu indirip doğrular, kapanır ve kurulumdan sonra yeniden açılır. Kasan yerinde kalır ve kilitli açılır. Ayarlar → Hakkında → **Güncellemeleri denetle** ile günlük denetimi kapatabilir, **Şimdi denetle** ile elle sorabilirsin.

1.18.0 ve öncesinden geçerken yeni kurucuyu bir kez elle çalıştır. KeyKey kuruluysa **Güncelle** düğmesini görürsün. Kurucu açık KeyKey'i kapatır, kasanı ve ayarlarını korur ve sonunda KeyKey'i yeniden açar.

**Pencere beyaz kalırsa** yaklaşık 10 saniye bekle. KeyKey kendini yeniden başlattığında kasan kilitli açılır ve formda kaydetmediğin değişiklikler kaybolur.

**Telefondaki kasayı bilgisayara almak.** Telefonda senkronu aç (Google Drive ya da kendi sunucun). Bilgisayarda KeyKey'i ilk açışta **Senkrondan kur**'u seç, aynı yeri seç ve ana parolanla aç. Google Drive'da Google'a giriş tarayıcında açılır; izin verince KeyKey'e dön. Bu girişi bir kez yaparsın, sonraki eşitlemeler tarayıcı açmadan olur.

**Windows Hello.** Ayarlar → Kilit → **Windows Hello ile aç**: kasa yüzün, parmak izin ya da Hello PIN'inle açılır. Hello PIN'i her zaman kabul edilir.

**Kilit.** Win+L ile Windows'u kilitlediğinde, ekran kapandığında ve bilgisayar uykuya geçtiğinde kasa hemen kilitlenir. Pencereyi simge durumuna küçültmek ya da X ile bildirim alanına almak "Arka planda kilitlenme" ayarına uyar; başka pencereye geçmek kilitlemez.

### Kısayolla doldurma

Tarayıcıda ya da Steam, Discord gibi bir programda giriş kutusuna tıkla ve **Ctrl+Shift+L**'ye bas. KeyKey küçük bir pencerede açılır (kasa kilitliyse önce Windows Hello ya da ana parola ister):

- Üstte hangi programa yazacağını görürsün: program dosyasının adı ve pencere başlığı. Eklenti kurulu değilse KeyKey tarayıcıda siteyi pencere başlığından **tahmin eder**; adres çubuğuna bakmayı unutma.
- **Önerilen** listesinde o program ya da sitede son seçtiğin kayıt ve adı ya da adresi uyuşanlar, altında bütün kayıtlar. Yazarak ara, oklarla seç.
- **Enter** kullanıcı adını yazar, Tab'a basar ve parolayı yazar. **Alt+U** yalnızca kullanıcı adını, **Alt+P** yalnızca parolayı, **Alt+K** kayda bağlı 2FA kodunu yazar (Steam Guard dahil). **Esc** hiçbir şey yazmadan kapatır.

Bilgisayarda KeyKey, görev çubuğuna küçültünce ya da pencereyi kapatınca kilitlenir. Kasa kendiliğinden kilitlenince Windows Hello ekrana çıkmaz; pencereyi yeniden açınca, Ctrl+Shift+L'ye basınca ya da tarayıcıda bir KeyKey önerisine tıklayınca sorulur; kısayolla doldurduktan sonra kasa 2 dakika açık kalır, art arda doldururken yeniden sorulmaz. Kasanın gizledikten sonra bir süre açık kalmasını istersen Ayarlar → Kilit → **Otomatik kilit**'ten "Gizlendikten 5, 15, 30 ya da 60 dakika sonra" seçebilirsin: KeyKey'i küçültünce ya da kapatınca sayaç başlar, süre dolunca kasa kendiliğinden kilitlenir; bilgisayarı kullanıyor olsan da. Süre dolmadan KeyKey'i açarsan sayaç bir sonraki gizlemede baştan başlar. Satırdaki (i) iki seçeneği anlatır. Win+L, ekranın kapanması ve uyku her iki ayarda da hemen kilitler. Yönetici olarak çalışan pencerelere KeyKey yazamaz, bunu söyler; o zaman kopyala-yapıştır kullan.

Ayarlar → Otomatik doldurma'da kısayolu değiştirebilir, kısayolla doldurmayı kapatabilir, harf kaçıran programlar için **Yavaş yaz**'ı açabilirsin. Kısayol başka bir programın kısayoluyla çakışırsa değiştir.

### Tarayıcı eklentisi (Zen ve Firefox)

Zen ya da Firefox kullanıyorsan eklentiyle kısayola bile gerek kalmaz:

1. KeyKey'de Ayarlar → Otomatik doldurma → **Tarayıcı eklentisi**'ne dokun. Açılan [Mozilla mağaza sayfasından](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) KeyKey'i Zen veya Firefox'a ekle. KeyKey açıkken eklenti kendiliğinden bağlanır; satır "Bağlı" yazar.
2. Zen ya da Firefox'ta bir giriş kutusuna tıkla. O sitenin kayıtları kutunun hemen altında çıkar; birine tıkla, kullanıcı adı ve parola dolar. Oklarla seçip Enter'a da basabilirsin; Esc listeyi kapatır.
3. Kasa kilitliyse liste "KeyKey kilitli · açmak için tıkla" der. Tıklayınca yalnızca Windows Hello çıkar; onaylayınca liste o sitenin kayıtlarıyla dolar, KeyKey'in penceresi açılmaz. Kasa ondan sonra 2 dakika açık kalır (ya da Otomatik kilit'te seçtiğin süre kadar), sonra kendiliğinden kilitlenir. Hello kurulu değilse KeyKey'in küçük penceresi ana parolayı sorar. Ayarlar'da "Kilitliyken siteleri göster" açıksa (varsayılan) liste kilitliyken de o sitenin kayıtlarının adını gösterir. Sitenin kaydı yoksa "KeyKey ile doldur", istediğin kayıt listede değilse "Başka bir kayıt seç" KeyKey'in penceresini o site için açar. Siteye ait olmayan bir kayıt seçersen KeyKey önce uyarır: sahte bir site olabilir, adres çubuğuna bak.

Liste yalnızca adresi eşleşen kayıtları gösterir; sahte bir sitede kayıtlarının adı görünmez. Eklenti kuruluyken Ctrl+Shift+L de siteyi pencere başlığından tahmin etmez, eklentiden öğrenir. Eklenti yalnızca sitedeki kurucuyla kurulan KeyKey'le çalışır.

**Kilitliyken siteleri göster.** Açıkken (varsayılan) KeyKey kilitliyken de listede o sitedeki kayıtlarının adı ve kullanıcı adı çıkar; birine tıklayınca Windows Hello sorulur ve o kayıt dolar. Bunun için site, ad ve kullanıcı adları Windows'un senin hesabına bağlı şifrelemesiyle ayrıca saklanır: senin hesabında çalışan bir program bu listeyi okuyabilir, parolaları okuyamaz. Ayarlar → Otomatik doldurma'dan kapatabilirsin; kapatınca liste silinir.

**Yeni şifreyi kaydetme (1.23.0).** Zen ya da Firefox'ta yeni bir şifreyle giriş yaptığında, kayıt olduğunda ya da şifreni değiştirdiğinde sayfanın sağ üstünde KeyKey'in şeridi çıkar: "github.com için şifre kaydedilsin mi?" ve altında kullanıcı adın. **Kaydet** kaydı ekler; aynı kullanıcı adıyla kaydın varsa düğme **Güncelle** olur ve yalnızca şifresi değişir (eskisi kaydın geçmişinde kalır). **Düzenle** kaydı KeyKey'de açar, adını ya da adresini düzeltip kendin kaydedersin. **Şimdi değil** şeridi kapatır; **Bu sitede sorma** o siteyi bir daha sormaz. Şifre şeritte hiç görünmez; KeyKey'in doldurduğu şifreyle giriş yaptıysan şerit çıkmaz. Kasa kilitliyse Kaydet'e basınca yalnızca Windows Hello sorulur; Hello yoksa KeyKey açılır, ana parolayı girince kayıt ekranı hazır gelir. Şerit 2 dakika sonra kendiliğinden kapanır. Ayarlar → Otomatik doldurma'da "Yeni şifreleri kaydetmeyi öner"i kapatabilir, "Sorulmayacak siteler"den bir siteyi listeden çıkarabilirsin.

**Eklentinin güncellenmesi.** 1.23.0'dan itibaren eklenti yeni sürümleri kendisi alır (tarayıcı günde bir bakar). 1.22.0 eklentisini bir kez elle güncellemen gerekir: Tarayıcı eklentisi satırı "Eski sürüm" der, dokununca indirme sayfası açılır.

**Hiç sorulmasın istersen** Ayarlar → Kilit → Otomatik kilit'te **Bilgisayar kilitlenince**'yi seç: Windows oturumun açıkken kasa da açık kalır, yalnızca Win+L, ekranın kapanması ve uyku kilitler. Başından kalkarken Win+L'ye basmayı unutma.

**Tarayıcının kendi parola yöneticisini kapat.** Açık kalırsa giriş kutusunda tarayıcının listesi KeyKey'inkinin üstüne çıkar ve girdiğin parolaları kendisi kaydetmeyi önerir. Zen'in ya da Firefox'un adres çubuğuna `about:preferences#privacy` yaz, **Parolalar** bölümünde "Site parolalarını kaydetmeyi sor" ve "Kullanıcı adlarını ve parolaları otomatik doldur" kutularının işaretini kaldır. Tarayıcıda kayıtlı parolaların varsa önce CSV olarak dışa aktar ve KeyKey'de Ayarlar → İçe aktar → Firefox ile al; sonra CSV dosyasını sil, içinde parolalar şifresiz durur.

**Satır "Bağlı değil" diyorsa:** KeyKey'in açık olduğundan emin ol (bildirim alanında durması yeter), sonra Zen'i ya da Firefox'u kapatıp yeniden aç. 1.21.1 ve öncesinde bildirim alanı simgesi eklentinin bağlantısını engelliyordu; 1.21.2'ye güncelle.

**Bildirim alanı.** Pencerenin X'i KeyKey'i kapatmaz, bildirim alanına (saatin yanındaki simgeler) alır; kısayol çalışmaya devam eder. Simgeye sağ tıkla: **Aç**, **Kilitle**, **Çık**. Bunu Ayarlar → Otomatik doldurma → **Kapatınca bildirim alanında çalış** ile kapatabilirsin. **Windows açılınca başlat**'ı açarsan KeyKey bilgisayar açılınca penceresiz, kilitli başlar.

**Pano.** Kopyaladığın parola Windows'un pano geçmişine (Win+V) ve bulut panosuna girmez, 30 saniye sonra silinir.

**2FA için QR.** Ekrandaki QR kodunu Win+Shift+S ile seç, sonra "+" → 2FA → **Panodaki görseli kullan** (ya da 2FA sekmesinde Ctrl+V). QR bir görsel dosyasındaysa **Görseldeki QR kodunu oku** da olur.

**Geniş pencere ve kısayollar.** Pencere genişse liste solda, seçtiğin kayıt sağda durur. Ctrl+F arama, Ctrl+N yeni kayıt, Ctrl+L kilit, Esc geri; seçili parola kaydında Ctrl+C parolayı, Ctrl+B kullanıcı adını kopyalar.

**Kaldırmak.** Sitedeki kurucuyla kurduysan kaldırıcı kasayı silmez (`%APPDATA%\aaudraa\KeyKey`); istersen klasörü kendin sil. Store sürümünü kaldırınca kasası da silinir; ama bu Windows kullanıcısında daha önce kurucuyla yüklenen sürümü kullandıysan Store sürümü de aynı klasörü kullanır ve kasa kalır. Her durumda önce bir yedek al.

## Bilinen sınırlar

- **Bazı uygulamalar otomatik doldurmayı desteklemiyor.** Bazı uygulamalar giriş kutularını Android'in doldurma sistemine bildirmiyor; bu ekranlarda öneri hiç çıkmaz. Aynı ekranda Google'ın ve Samsung'un parola yöneticileri de çalışmaz. Kullanıcı adını ve parolayı KeyKey'den kopyalayıp yapıştır; pano 30 saniye sonra temizlenir.
- **Samsung Internet desteklenmiyor.** Bu tarayıcı başka bir doldurma servisine istek göndermiyor, yalnızca kendi kayıtlı parolalarını ve Samsung Pass'i öneriyor. Parolayı KeyKey'den kopyalayarak girebilir ya da Chrome gibi bir tarayıcı kullanabilirsin. Samsung klavyesiyle uygulamalarda doldurma çalışıyor.
- **Chrome'da ayrı bir ayar gerekiyor.** [Otomatik doldurma](#otomatik-doldurma) bölümündeki ikinci adımı atlarsan Chrome kendi parola yöneticisini kullanmaya devam eder.
- **Passkey için Android 14.** Android 13 ve öncesinde KeyKey passkey sağlayıcısı olamaz; içe aktardığın passkey'ler kasada durur ama kullanılamaz.
- **Ekran görüntüsü alınamaz.** KeyKey ekrandayken ekran görüntüsü ve ekran kaydı engellenir, son uygulamalar listesinde de içeriği görünmez. Bu bilerek yapılır.
- **Kilidi açık telefon.** KeyKey açıkken telefonu eline alan biri ekrandaki kayıtları görebilir. Arka plana geçince hemen kilitlenmesi ve 2FA için ek onay bu riski azaltır; arka plan kilidine bekleme süresi verdiysen o süre boyunca kasa açık kalır.

Güvenlik tarafındaki sınırlar ve neyin korunduğu [güvenlik tasarımı belgesinde](guvenlik-tasarimi.md#bilinen-sınırlar), verilerinle ne yapıldığı [gizlilik bildiriminde](../site/gizlilik.md) anlatılıyor.
