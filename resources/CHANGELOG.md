# Değişiklik günlüğü

KeyKey'deki kullanıcıya görünen değişiklikler. Sürüm numaraları [anlamsal sürümlemeye](https://semver.org/lang/tr/) uyar. Yayımlanmamış değişiklikler "Yayımlanmamış" başlığı altında birikir; yayında başlık sürümün adını alır ([yayın](docs/yayin.md)).

## 1.26.1

### Değişenler

- **Hakkında (Android ve Windows)** — Ayarlar → Hakkında'dan artık [KeyKey'in sitesine](https://audrqq.com/keykey/) gidebilirsin. **Sorun bildir** sitenin [iletişim bölümünü](https://audrqq.com/keykey/#iletisim) açar.
- **Windows güncellemeleri** — Kurucuyla yüklenen KeyKey yeni sürümleri artık kendi sitesinden denetler ve indirir. **Yenilikler** sürüm notlarını arayüz dilinde açar. Mağaza sürümünü Microsoft Store güncellemeye devam eder.
- **Zen ve Firefox eklentisi Mozilla mağazasında (Windows)** — [Sitedeki kurucuyla](https://audrqq.com/keykey/#indir) yüklediğin KeyKey'de Ayarlar → Otomatik doldurma → Tarayıcı eklentisi'ne dokun. Açılan [Mozilla mağazasından](https://addons.mozilla.org/firefox/addon/keykey-password-manager/) eklentiyi ekle. Mağazada eklentiyi artık KeyKey simgesinden tanıyabilirsin.
- **1.26.0'da onay bekleyen düzeltmeler geldi** — Mozilla 27 Aralık'ta eklentiyi onayladı. Öneriler ilk tıklamada açılıyor, siteler listeyi tıklayacağın yere kaydıramıyor ve kaydetme önerileri birbirine karışmıyor. Tarayıcı yeni izinler için onay isteyebilir.

### Düzeltilenler

- **Beyaz pencere (Windows):** Ekran kartı sürücüsü sıfırlanıp pencere yaklaşık 10 saniye beyaz kalırsa KeyKey kendini yeniden başlatır. Kasan kilitli açılır. Formda kaydetmediğin değişiklikler kaybolur.

## 1.26.0

1.26.0 yayımlandığında tarayıcı eklentisi Mozilla'nın onayını bekliyordu; GitHub yayınına KeyKey 1.26.0 ile çalışan 1.25.2 eklentisi eklendi. Aşağıdaki mağaza, izin ve öneri listesi değişiklikleriyle kaydetme düzeltmeleri 27 Aralık'taki onayla kullanıma açıldı.

### Yeni

- **Google Play'de herkese açık (Android):** KeyKey artık kapalı testten çıktı ve Google Play'de herkese açık.

### Değişenler

- **Tarayıcı eklentisi Mozilla'nın mağazasına geçiyor (Windows):** Eklenti bundan sonra güncellemelerini Mozilla'dan alıyor; 1.25.2 ve önceki sürümler 1.26.1 yayınıyla mağaza sürümüne geçecek. Tarayıcı yeni izin için onay isteyebilir. Mağaza sayfası 27 Aralık'ta açıldı.
- **Eklenti neyi paylaştığını kurulumda söylüyor (Windows):** Tarayıcı "kimlik doğrulama bilgisi" ve "gezinme etkinliği" için onay isteyebilir. Mozilla bilgisayarındaki KeyKey'e giden veriyi de aktarım sayıyor; gönderilen veri değişmedi, hâlâ yalnızca bu bilgisayardaki KeyKey'e gidiyor. Gizlilik bildirimi de şifre kaydetme önerisinde neyin KeyKey'e gittiğini ve "Bu sitede sorma" listesinin nasıl saklandığını artık yazıyor.

### Güvenlik

- **Kaydetme önerisindeki şifre süresi dolunca bellekten siliniyor (Windows):** Tarayıcıdaki kaydetme şeridine yanıt vermesen ya da tarayıcıyı kapatsan da şifre süresi dolunca bellekten kendiliğinden siliniyor.
- **Öneri listesi tıklayacağın yere kaydırılamıyor (Windows):** Bir web sayfası tarayıcıdaki KeyKey öneri listesini tıklamak üzere olduğun yerin altına kaydırıp yanlışlıkla doldurtamıyor.
- **Google Drive girişi yarıda kesilemiyor (Windows):** Google Drive'a bağlanırken tarayıcıdaki giriş adımını başka bir program ya da sayfa yarıda kesemiyor.

### Düzeltilenler

- **Tarayıcıda öneri ilk tıklamada çıkıyor (Windows):** Bazı siteler açılırken kullanıcı adı kutusunu kendisi seçiyor; o kutuya ilk tıklayışta öneri çıkmıyor, önce şifre kutusuna gidip dönmek gerekiyordu. Artık seçili kutuya tıklamak da listeyi açıyor. Esc ile kapattığın liste aynı kutuya tıklayınca geri geliyor.
- **Yedekteki tek bozuk kayıt geri yüklemeyi engellemiyor:** Yedekte okunamayan bir kayıt varsa kalan her şey geri geliyor; kaç kaydın alınmayacağı onaydan önce söyleniyor. Yedek alırken de okunamayan kayıt varsa uyarıyor.
- **Yazılamayan otomatik yedek yeniden deneniyor:** Ana parola ya da kurtarma anahtarı değişince yazılması gereken yedek o an yazılamazsa, bir kayıt değişince ya da kasa açılınca yeniden deneniyor.
- **Büyük kasa yavaş bağlantıda da eşitleniyor:** Senkron süresi artık dosyanın boyutuna göre uzuyor; önceden 60 saniyede bitmeyen aktarım hep yarıda kalıyordu.
- **İçe aktarmada kaybolan alanlar:** Bitwarden'dan gelen çok satırlı alanlar ve onay kutuları korunuyor. Çöp kutusunda duran bir 2FA hesabı yeniden içe aktarılabiliyor.
- **Doldurma penceresi dönüp durmuyor (Android):** Kayıtlar okunamazsa doldurma ve kart pencereleri sonsuza dek beklemek yerine **Yeniden dene** düğmesini gösteriyor.
- **Boşa çıkan öneri yok (Android):** Yalnızca yeni parola isteyen formda, dokununca hiçbir şey doldurmayan öneri artık çıkmıyor; kaydetme önerisi sürüyor. Yalnızca passkey tutan kayıt da parola formunda kendiliğinden seçilmiyor.
- **Aynı kayıt iki kez oluşmuyor (Android):** Kaydetme penceresi, var olan kayıtlara bakmadan kaydetmiyor.
- **Beyaz ya da donuk pencere (Windows):** Pencere açılırken çizimin takılıp beyaz ya da donuk kalmasına yol açabilen bir durum giderildi.
- **Gizlenen KeyKey zamanında kilitleniyor (Windows):** Saatin yanındaki simgeye sağ tıklamak bekleyen kilidi iptal ediyordu. Kısayolla doldurma da artık yarıda kesilmiyor; kasa yazma bitince kilitleniyor.
- **Windows Hello bir kez soruluyor (Windows):** Tarayıcıdaki kaydetme şeridinde Hello'yu iptal edince ikinci kez çıkmıyor. Öneri penceresinde iptal ettikten sonra KeyKey'i açınca da yeniden soruluyor.
- **KeyKey ulaşılamaz kalmıyor (Windows):** Saatin yanına simge eklenemediyse X, KeyKey'i gizlemek yerine kapatıyor.
- **Yavaş yedek klasörü arayüzü dondurmuyor (Windows):** Yedek klasörü ağda ya da yavaş bir diskteyse KeyKey yazarken takılmıyor.
- **Kaydetme önerileri karışmıyor (Windows):** Tarayıcıda art arda iki form gönderilince birinin yanıtı ötekine yazılmıyor.

## 1.25.2

### Değişenler

- **Büyük kasalar takılmıyor:** Çok kayıtlı bir kasada açma, kaydırma, arama, parola raporu ve doldurma seçicileri beklemiyor. Listeler yalnızca görünen satırları kuruyor; kayıtların şifresi arka planda çözülüyor, yedek hazırlanırken uygulama donmuyor.

### Güvenlik

- **Senkron sıkıştırılmış yanıt istemiyor:** KeyKey sunucudan sıkıştırılmış yanıt istemiyor, gelirse de açmadan reddediyor; boyut sınırı herhangi bir şey açılmadan önce geçerli.

### Düzeltilenler

- **Doldurma penceresi boş kalmıyor (Android):** Otomatik doldurma, kart doldurma ya da passkey penceresi bilgiyi sisteme veremezse açık ve boş kalmıyor, kendiliğinden kapanıyor.
- **İçe aktarma 2FA ile çakışmıyor:** İçe aktarma sürerken 2FA hesabı eklenip değiştirilse de ikisi birbirini bekleyip uygulamayı dondurmuyor.
- **Ayarlar okunamazsa ekran boş kalmıyor:** Açılışta ayarlar okunamazsa Ayarlar ve Senkron ekranları sorunu söyleyip **Yeniden dene** düğmesini gösteriyor. Bir ayarı değiştirdiğinde diske tek seferde yazılıyor ve yalnızca bu kasanın ayarlarına uygulanıyor.
- **Bitwarden'den içe aktarmada eksikler önizlemede yazıyor:** İçe aktarılacak kayıtlarda parola geçmişi ya da bağlı özel alan varsa KeyKey bunları almayacağını önceden söylüyor.

### Henüz denenmeyenler

Sıkıştırılmış yanıt düzeltmesi gerçek bir WebDAV sunucusuyla (wsgidav) denendi. Google Drive yeni başlıkla gerçek serviste henüz denenmedi. Yayın dosyaları otomatik denetimlerden geçti; Windows kurucusu ve Play'deki sürüm elle kurulup denenmedi (Android kodu emülatörde deneme derlemesiyle sınandı). Bir sorun görürsen [bildir](https://github.com/audrq/KeyKey/issues).

## 1.25.1

### Düzeltilenler

- **Bazı uygulamalarda güvenlik kodunun parola sanılması (Android):** Kutularına ad ya da ipucu vermeyen ödeme formlarında gizli CVV kutusu artık parola sayılmıyor; parola önerisi ve parola kaydetme önerisi çıkmıyor.
- **Kutularını adlandırmayan kart formlarında tek seferde doldurma (Android):** KeyKey bu tür formları kutuların dizilişinden tanıyıp **KeyKey ile kart doldur** öneriyor; birden çok adsız kutu varsa yanlış yere yazmamak için önce dokunduğun kutunun kart numarası mı kart üzerindeki isim mi olduğunu, ardından öteki bilginin hangi kutuda olduğunu sorup ikisini aynı anda dolduruyor (istersen **Yalnızca bunu doldur** diyebilirsin).
- **Elle "Otomatik doldur" menüsü ve koyu klavye simgesi (Android):** Öneri kendiliğinden çıkmadığında kutuya basılı tutup **Otomatik doldur**'a dokununca öneri artık kutunun yanında menü olarak görünüyor. Klavye şeridindeki KeyKey simgesi marka turuncusuyla çizildiği için koyu klavyede de görünür kalıyor.

## 1.25.0

### Yeni

- **Tarayıcı eklentisi Firefox'ta da çalışıyor (Windows):** Aynı eklenti (`keykey-zen-<sürüm>.xpi`) artık Zen'in yanında Firefox'ta da çalışıyor: giriş kutularında öneri listesi, tek tıkla doldurma, kilitliyken öneriler, Ctrl+Shift+L ve yeni şifre kaydetme şeridi. Ayarlar'da satırın adı **Tarayıcı eklentisi** oldu; kurulu Zen eklentileri kendini güncellemeye devam eder.
- [Gizlilik bildirimi](https://audrq.github.io/KeyKey/gizlilik/) eklentiyi artık Zen ve Firefox için anlatıyor; toplanan ya da gönderilen bir şey değişmedi.

### Düzeltilenler

- **İki tarayıcı birden açıkken doğru sayfa (Windows):** Zen ve Firefox aynı anda bağlıysa Ctrl+Shift+L yalnızca öndeki tarayıcıdaki giriş kutusuna bakıyor.

### Henüz denenmeyenler

Eklenti gerçek Firefox 162'de ve Zen'de geçici bir profille denendi: bağlanma, öneri isteme, doldurma ve yeni şifreyi kaydetmeyi sorma çalışıyor. Firefox'ta Ctrl+Shift+L, kilitliyken öneriler ve gerçek siteler henüz elle denenmedi. Bir sorun görürsen [bildir](https://github.com/audrq/KeyKey/issues).

## 1.24.2

### Güvenlik

- **Uygulamalarda da kardeş alt alan adında sormadan doldurma yok (Android):** Bir uygulama yalnızca `ogrenci.uni.edu`'nun sahibi olduğunu kanıtladıysa, `portal.uni.edu` kaydın artık sormadan dolmuyor; liste açılıyor ve kaydı sen seçiyorsun. Aynı adreste ya da onun altındaki adreslerde eskisi gibi doğrudan doluyor.
- **Kopyalanan parola panoda kalmıyor (Windows):** 30 saniye dolduğunda başka bir program panoyu kullanıyorsa KeyKey artık vazgeçmiyor, temizleyene kadar her saniye yeniden deniyor.
- **Zen eklentisi yalıtılmış çerçevelerde çalışmıyor:** Bir sitenin güvenmediği içeriği gösterdiği yalıtılmış (`sandbox`) çerçevelerde öneri, doldurma ve kaydetme yok.

### Düzeltilenler

- **Aynı anda yapılan değişiklikler birbirini silmiyor:** Bir parolayı, kartı, notu ya da 2FA hesabını düzenlerken öteki cihazından o kaydın yeni hali gelirse, yalnızca senin değiştirdiğin alanlar yazılıyor. Öteki cihazda yenilediğin 2FA anahtarı artık eskisiyle ezilmiyor.
- **Eşitlemede yükleme düşse de gelen kayıtlar hemen görünüyor.**
- **Geri yükleme, senkrona katılma ve içe aktarma yarım kalmıyor:** İşlem sürerken ekran kapanırsa ya da kasa kilitlenirse uygulama eski haliyle açık kalmıyor; bu sırada geri tuşu ekranı kapatmıyor.
- **Eski sağlam yedekler korunuyor:** Kasada okunamayan bir kayıt varsa otomatik yedek eskileri silmiyor. Android'de var olan bir dosyanın üstüne yedek yazılamazsa KeyKey o dosyayı silmiyor.
- **Windows'ta açılamayan kasa ekranı** artık Windows'ta ne yapacağını anlatıyor.

## 1.24.1

### Düzeltilenler

- **Uygulama içi güncelleme yeniden çalışıyor (Windows, GitHub kurucusu):** Projenin GitHub adresi `github.com/audrq/KeyKey` oldu. 1.19.0-1.24.0 sürümleri yeni adresten gelen güncellemeyi tanımıyor; bu sürümü bir kez [yayınlar sayfasından](https://github.com/audrq/KeyKey/releases/latest) elle kurman gerekiyor, sonrakiler yine uygulamanın içinden geliyor.
- **Site, gizlilik bildirimi ve kullanım koşulları bağlantıları açılıyor:** Ayarlar ve kurulumdaki bağlantılar artık `audrq.github.io/KeyKey` adresine gidiyor; eski adres açılmıyordu.

## 1.24.0

### Yeni

- **Tepedeki sıcak ışık yavaşça salınıyor:** Kök ekranların tepesindeki ışık artık 14 saniyede bir tur yana kayıyor, hafifçe genişleyip soluyor. Göz yormuyor, pil için saniyede 20 kare çiziliyor. Animasyonları kapatınca duruyor. Yalnızca Android'de; Windows'ta ışık yok.

### Değişenler

- **Parmak iziyle açılışta kadran da dönüyor:** Kasa kadranı artık parmak iziyle açarken de parolayla açılıştaki gibi bir tur dönüyor.
- **Daha az pil, daha az işlemci:** 2FA kodları ve Ana sayfa açıkken ekran boşta sürekli yeniden çizilmiyor; kodlar saniyede dört kez yenileniyor. Bölünmüş ekranda ya da başka pencereye geçince kod akmaya devam ediyor. Windows'ta fare hareketi otomatik kilit sayacını gereksiz yere sürekli kurmuyor.

### Güvenlik

- **Kardeş alt alan adında sormadan doldurma yok (Android):** Kaydın adresinin kardeşi olan bir alt alan adında (`portal.uni.edu` kaydı, `baska.uni.edu` sayfası) KeyKey artık sormadan doldurmuyor; liste açılıyor, kaydın adresini görüp seçiyorsun. Kaydın kendi alt alan adında (`banka.com` kaydı, `giris.banka.com`) eskisi gibi doğrudan doluyor.
- **http sayfasındaki parola kutusu doldurulmuyor (Android):** Aynı alan adının http sayfasına konmuş parola kutusu, https giriş çerçevesiyle birlikte doldurulmuyor.

## 1.23.2

### Düzeltilenler

- **Bellek yetmediğinde açık bir uyarı:** Cihazın belleği parolanı denemeye yetmezse KeyKey artık bunu açıkça söylüyor: kilit ekranında, yedekten geri yüklerken, senkrona katılırken, kimliğini doğrularken, ana parolayı değiştirirken ve yeni kurtarma anahtarı alırken. Bu deneme yanlış parola sayılmıyor, bekleme cezası da doğmuyor.
- **Değiştirilmiş dosyalara karşı daha sağlam:** Kurcalanmış bir kasa ya da yedek dosyası artık KeyKey'in kendi kullandığından fazla bellek isteyemiyor; düşük bellekli telefonlarda uygulamayı kapattıramıyor. KeePass'ten içe aktarılan dosyalar için de bellek sınırı 256 MiB.

## 1.23.1

### Düzeltilenler

- **Zen'deki kaydetme şeridinin düğmeleri düzenli:** Dört düğme tek satıra sığmıyordu ve "Düzenle" alt satırda tek başına kalıyordu. Artık iki satırda, eşit genişlikte: üstte **Kaydet** ve **Düzenle**, altta **Şimdi değil** ve **Bu sitede sorma**. Eklenti bu sürüme kendiliğinden geçer.

## 1.23.0

### Yeni

- **Zen'de yeni şifreyi kaydetme:** Zen'de bir siteye yeni bir şifreyle giriş yaptığında, kayıt olduğunda ya da şifreni değiştirdiğinde sayfanın sağ üstünde KeyKey'in küçük bir şeridi çıkar: **Kaydet** tek tıkla kasaya ekler, aynı kullanıcı adıyla kaydın varsa **Güncelle** der. **Düzenle** kaydı KeyKey'de açar, **Bu sitede sorma** o siteyi bir daha sormaz. Şifre şeritte görünmez; kasandakiyle aynıysa şerit hiç çıkmaz. Kasa kilitliyse yalnızca Windows Hello sorulur. Ayarlar → Otomatik doldurma → "Yeni şifreleri kaydetmeyi öner" ile kapatabilir, "Sorulmayacak siteler"den listeyi düzenleyebilirsin.

### Değişenler

- **Zen eklentisi kendini güncelliyor:** Eklenti artık yeni sürümleri GitHub'dan kendisi alıyor. 1.22.0 eklentisi bunu bilmediği için 1.23.0'ı bir kez elle kurman gerekiyor: Ayarlar → Otomatik doldurma'daki Zen eklentisi satırı eski sürümü "Eski sürüm · güncellemek için dokun" diye gösterir, dokununca indirme sayfası açılır.

## 1.22.0

1.21.3 yayımlanmadı; değişiklikleri bu sürümde.

### Yeni

- **Zen'de kilitliyken de öneriler:** KeyKey kilitliyken de Zen'in listesinde o sitedeki kayıtlarının adı ve kullanıcı adı çıkar. Birine tıklayınca Windows Hello sorulur ve o kayıt doldurulur; parolalar kasada kalır. Bunun için site, ad ve kullanıcı adları Windows'un senin hesabına bağlı şifrelemesiyle ayrıca saklanır; bilgisayarında senin hesabınla çalışan bir program bu listeyi okuyabilir, parolaları okuyamaz. Liste ancak Zen eklentisi bu bilgisayarda bir kez bağlandıktan sonra tutulur. Ayarlar → Otomatik doldurma → "Kilitliyken siteleri göster" ile kapatabilirsin; kapatınca ve KeyKey'i kaldırınca liste silinir.
- **"Bilgisayar kilitlenince" otomatik kilidi:** Ayarlar → Kilit → Otomatik kilit'teki yeni seçenekte kasa, Windows oturumun açık olduğu sürece açık kalır; Zen'deki öneriler ve Ctrl+Shift+L hiç sormadan çalışır. Win+L, ekranın kapanması ve uyku kasayı kilitler.

### Değişenler

- **Kurucu güncellediğini söylüyor:** KeyKey kuruluyken GitHub'daki kurucuyu çalıştırınca sihirbaz artık sıfırdan kuruyormuş gibi ilerlemiyor. Tek sayfada hangi sürümden hangisine geçtiğini ve kasanla ayarlarının olduğu gibi kaldığını yazıyor, düğmesi **Güncelle**. KeyKey açıksa "kapatın" uyarısı yerine onu kendisi kapatıyor, bitince yeniden açıyor. Kurucunun dili Windows'un diline göre seçiliyor, ayrıca sorulmuyor.
- **Zen'de kilit tek dokunuş:** Kasa kilitliyken giriş kutusunun altındaki "KeyKey kilitli · açmak için tıkla" artık KeyKey'in penceresini açmaz; yalnızca Windows Hello çıkar. Onaylayınca liste aynı yerde o sitenin kayıtlarıyla dolar, birine tıklayınca doldurulur. Kasa ondan sonra 2 dakika açık kalır, sonra ayarına göre kendiliğinden kilitlenir. Hello kurulu değilse KeyKey'in küçük penceresi ana parolayı sorar.

### Düzeltilenler

- **Windows Hello KeyKey'in küçük penceresinin arkasında kalıyordu:** Kısayolla ya da eklentiden açılan seçim penceresi her zaman üstte durduğu için Hello onun arkasında açılıyor, görünmüyordu. Hello artık her şeyin önünde çıkar.
- **Ana parolayla açınca Hello açık kalıyordu:** Eklentiden açılan pencere, Hello'yu az önce sorduysa yeniden sormaz; ana parolayı bekler.

## 1.21.2

### Düzeltilenler

- **Zen eklentisi bağlanamıyordu:** KeyKey'in bildirim alanı simgesi ile Zen köprüsü Windows'ta aynı ileti numarasını kullanıyordu; simge köprünün iletilerini kendi tıklaması sanıp yutuyordu. Bu yüzden eklenti kurulu ve izinleri verilmiş olsa da KeyKey "Bağlı değil" diyordu ve giriş kutularının altında öneri çıkmıyordu. Artık her iletinin kendi numarası var; iki numara çakışırsa derleme kırılır.

## 1.21.1

1.21.0 yayımlanmadı; değişiklikleri bu sürümde.

### Değişenler

- **Bilgisayarda kilit:** KeyKey yine görev çubuğuna küçültünce ya da kapatınca kilitlenir. Windows Hello yalnızca pencereyi açınca, Ctrl+Shift+L'ye basınca ya da tarayıcıda bir KeyKey önerisine tıklayınca sorulur; kısayolla doldurduktan sonra 2 dakika yeniden sorulmaz. Kasanın gizledikten sonra bir süre açık kalmasını istersen Ayarlar → Kilit → Otomatik kilit'ten 5, 15, 30 ya da 60 dakika seçebilirsin: sayaç KeyKey'i küçültünce ya da kapatınca başlar, süre dolunca kasa kendiliğinden kilitlenir, bilgisayarı kullanıyor olsan da. "Otomatik kilit" ve "Arka planda kilitlenme" ayarlarının yanındaki (i) her seçeneğin ne yaptığını anlatır.
- **Windows Hello yalnızca KeyKey'i kullanmak istediğinde:** KeyKey kendiliğinden kilitlendiğinde Hello artık ekrana çıkmaz. KeyKey'i açtığında, pencereyi geri getirdiğinde ya da kısayolla doldururken sorulur.

### Düzeltilenler

- **Windows'ta X ile kapatınca kasa kilitlenmiyordu:** "KeyKey gizlenince" seçiliyken KeyKey'i X ile bildirim alanına kapatmak kasayı kilitlemiyordu, yalnızca küçültmek kilitliyordu. Artık ikisi de kilitler.
- **Bilgisayarı kullanırken Windows Hello soruluyordu:** KeyKey penceresi arkada açık dururken başka bir programda çalışsan da 5 dakika sonra kasa kilitleniyordu. Artık bu 5 dakika bilgisayarın boşta kalmasıyla ölçülür: bilgisayarı kullandığın sürece sorulmaz.

## 1.20.0

### Yeni

- **Zen eklentisi:** Zen'de bir giriş kutusuna tıklayınca KeyKey o sitenin kayıtlarını kutunun hemen altında önerir; birine tıklayınca kullanıcı adı ve parola dolar. Liste yalnızca adresi eşleşen kayıtları gösterir; sahte bir sitede kayıtların adı görünmez. Kasa kilitliyse liste tek satırdır, tıklayınca KeyKey'in kilidi açılır. "Başka bir kayıt seç" KeyKey'in seçim penceresini o site için açar; siteye ait olmayan bir kayıt seçersen önce uyarır. Eklenti kuruluyken Ctrl+Shift+L de siteyi pencere başlığından tahmin etmez, eklentiden öğrenir. Eklenti GitHub yayınındaki `.xpi` dosyasıyla kurulur.

### Değişenler

- **Bilgisayarda kilit:** KeyKey artık pencere gizlenince değil, bilgisayar 15 dakika boşta kalınca kilitlenir; böylece kullanırken Windows Hello tekrar tekrar sorulmaz. Süreyi Ayarlar → Kilit → Otomatik kilit'ten değiştirebilir ya da eski davranışa dönebilirsin.

## 1.19.0

### Yeni

- **Windows'ta kısayolla doldurma:** tarayıcıda ya da Steam, Discord gibi bir programda giriş kutusuna tıkla ve **Ctrl+Shift+L**'ye bas. KeyKey küçük bir pencerede o program ya da site için önerdiği kayıtları gösterir; **Enter** kullanıcı adını ve parolayı yazar, **Alt+U** yalnızca kullanıcı adını, **Alt+P** yalnızca parolayı, **Alt+K** kayda bağlı 2FA kodunu yazar. Parola panoya girmez. Önce e-posta, sonra parola isteyen girişlerde Enter tıkladığın kutuya bakar: e-posta sayfasında yalnızca kullanıcı adını, parola sayfasında yalnızca parolayı yazar. KeyKey bir programda giriş kutusunu göremezse körlemesine yazmaz: kutuya tıklayıp kısayola yeniden basmanı ister, seçimin 1 dakika bekler. Tarayıcıda site pencere başlığından tahmin edilir; pencere bunu açıkça yazar. Kilidi kısayolla açtıysan 2 dakika boyunca yeniden onay istenmez.
- **Bildirim alanı:** Windows'ta pencerenin X'i artık KeyKey'i kapatmaz, saatin yanındaki simgelere alır; kısayol çalışmaya devam eder. Simgenin menüsünde Aç, Kilitle ve Çık var. İstersen **Windows açılınca başlat**'ı açarsın.
- **Windows'ta güncelleme:** kurulum dosyasıyla kurulan KeyKey yeni sürümü kendisi bulur; ana sayfadaki şeritte **Kur**'a basınca indirir, doğrular, kurar ve yeniden açılır. Ayarlar → Hakkında'dan kapatılabilir.
- Ayarlar → Otomatik doldurma Windows'ta da var: kısayol, bildirim alanı, başlangıç ve yavaş yazma.

### Değişenler

- **Kullanım koşulları (sürüm 7):** Windows'taki güncelleme denetimi eklendi; koşullar bir kez yeniden sorulur.
- Microsoft Store sürümü şimdilik güncellenmiyor; Windows'ta yeni sürümler GitHub'daki kurucuyla gelir.

## 1.18.0

### Yeni

- **Bu uygulamada önerme:** KeyKey'in doldurma önerisi bir uygulamada işine yaramıyorsa öneriye uzun bas ya da doldurma penceresinin altındaki **Bu uygulamada önerme**'ye dokun; KeyKey o uygulamada artık ne doldurmayı ne kaydetmeyi önerir. Listeyi Ayarlar → Otomatik doldurma → **Önerilmeyen uygulamalar**'da görür, istediğini **Yeniden öner** ile geri açarsın.

### Düzeltilenler

- **Otomatik doldurma:** Mesaj, yorum, yanıt ve arama kutularında "KeyKey ile doldur" önerisi artık çıkmıyor (TikTok'ta gönderinin altındaki mesaj kutusu gibi). Yalnızca kutunun ipucu yazısındaki bir sözcükle tahmin edilen giriş kutusunda da, yanında parola kutusu yoksa öneri çıkmıyor.
- **Otomatik doldurma:** "TEK KULLANIMLIK ŞİFRE" gibi büyük harfle yazılmış kutular artık parola sanılmıyor.
- **Uzaktan silme:** bir cihaza önce "koru", sonra "Bütün cihazlarda kapat" ile "sil" denirse cihaz yine yalnızca duruyordu; artık iki nottan silme isteyeni uygulanır. "Bütün cihazlarda kapat" ve "koru" ise bekleyen bir Kaldır ve sil isteğini artık silmiyor.
- **Uzaktan silme:** silme yapılamayınca kasa açıklamasız kilitleniyordu; kilit ekranı artık senkronun bir işlemi bitiremediğini söylüyor. Silme yarıda kesildiyse "başka bir cihazdan silindi" bilgisi artık yanlışlıkla kalmıyor.
- **Senkron:** bozuk zamanlı bir "dur" notu her eşitlemeyi düşürebiliyordu; artık yok sayılıyor.
- **Kaldır** penceresi, sunucunun dosya geçmişindeki ve çöp kutusundaki kopyalara KeyKey'in erişemediğini yine söylüyor.
- **Animasyonları kaldır** açıkken "Daha fazla seçenek" ve ekleme paneli açılıp kapanırken çizim hatası oluşabiliyordu.
- **Formlar:** parola, kart, not ve 2FA eklerken her kutunun çevresinde ikinci bir kart çiziliyor, iki çerçeve iç içe giriyordu. Kutular artık tek çerçeveli; "Oluştur" ve "Yapıştır" düğmeleri kutunun kenarıyla hizalı.

## 1.17.0

### Yeni

- **Kaldır öteki cihazı gerçekten durdurur:** Senkron ekranındaki Cihazlar listesinde **Kaldır** artık o cihaza şifreli bir "dur" notu bırakır; cihaz bir sonraki eşitlemesinde senkronu kendisi kapatır ve dosyasını yeniden yüklemez. Önceden yalnızca dosyası silinirdi ve cihaz eşitlemeye devam ederdi.
- **Bütün cihazlarda kapat:** **Senkronu kapat** penceresinde yeni bir kutu. İşaretlenince öteki cihazlar da bir sonraki eşitlemelerinde kapanır ve sunucudaki bütün senkron dosyaları silinir.
- **Uzaktan silme:** İkisinde de seçersin: öteki cihazdaki veriler korunsun (varsayılan) ya da silinsin. "Sil" seçilirse o cihazın kasası (kayıtlar, ayarlar, parmak izi ya da Windows Hello) silinir ve cihaz ilk kurulum ekranına döner; ekranda "Bu cihazdaki kasa başka bir cihazdan silindi" yazar. Seçtiğin klasördeki otomatik yedekler silinmez. Cihaz bunu kasasını açıp internete bağlanınca yapar; kaybolan bir cihazı kesin durdurmanın yolu hâlâ Google iznini ya da uygulama parolasını iptal etmektir.
- Senkronu başka bir cihaz kapattıysa bu cihazda bir kez söylenir; Senkron ekranında da hangi cihazın ne zaman kapattığı yazar.
- Sunucu ya da Google, eski bir "dur" notunu geri koysa bile senkronu yeniden açmış bir cihaz durmaz, verisi silinmez. Notlar kasa anahtarıyla şifreli; sunucu okuyamaz ve uyduramaz. Notları 1.16 ve öncesi tanımaz: eşitlediğin bütün cihazları güncelle.

### Değişenler

- **Ayarlar yeni bölümlerde:** Kilit, Gizlilik, Otomatik doldurma (yalnızca Android), Yedek, Senkron, İçe ve dışa aktar, Görünüm ve Hakkında. Satırların hepsi yine Ayarlar'da, yalnızca yerleri ve başlıkları değişti; senkron satırının adı artık "Cihazlar arası eşitleme".
- Tanıtımdaki "Nerede ne var" ayarları yeni başlıklarla anlatıyor.

### Düzeltilenler

- **Windows:** metinli düğmeler (**+ Yeni**, koşulları onaylama, **Parolayı kopyala**, **Kullanıcı adı**) simge düğmelerinden küçük ve orantısız görünüyordu; artık aynı boyda.

## 1.16.0

### Yeni

- **Yeni tasarım:** KeyKey baştan çizildi. Daha sıcak renkler, Figtree yazı tipi, büyük başlıklar, yuvarlak köşeli kutular ve her kayıt için kendi rengi. Açık ve koyu temada, telefonda ve Windows'ta aynı dil.
- **Yeni menü:** alttaki menü tek, yalnızca simgeli bir hap: Ana sayfa, Kasa, ortada **+**, 2FA ve Ayarlar.
- **Ana sayfa:** selamlama, kasanın sağlığı (dokununca parola raporu), son kullandığın kayıtlar ve 2FA kodların bir arada.
- **Kasa:** arama, Favoriler, Parolalar, Kartlar (cüzdandaki gibi yan yana), Notlar, klasörler ve çöp kutusu tek ekranda; bölüm başlığına dokununca bütün liste açılır.
- **Kilit ekranında kasa kadranı:** parolanı yazdıkça kadran döner, doğru parolada bir tur atıp açılır, yanlışta geri sarar.
- **+ paneli:** Parola, 2FA kodu, Kart ve Not iri kutucuklarda; altında tek dokunuşla **Güçlü parola üret**.
- **Kayıt ayrıntısı:** Düzenle, Favori ve Siteyi aç adın altında yuvarlak düğmeler; kullanıcı adını ve parolayı kopyalayan düğmeler en altta.
- Ana sayfa, Kasa, 2FA ve Ayarlar'ın sağ üstünde kilit düğmesi.
- **Windows'ta Windows görünümü:** bilgisayar sürümü artık bir Windows programı gibi. Solda adlı gezinme bölmesi (☰ ile daralıp genişler; üstte **+ Yeni** menüsü, altta Kilitle ve Ayarlar), Segoe UI yazı tipi, Windows'un renkleri ve sıkı ölçüleri, uygulamayla aynı renkte başlık çubuğu (Windows 11). Kayıt ayrıntısında başlığın altında komut satırı; listelerde 48 piksellik satırlar ve parola satırına sağ tıklayınca kopyalama, düzenleme, favori ve çöp kutusu menüsü. Telefondaki görünüm değişmedi.
- **Uygulamadan kaydederken site:** bir uygulamaya kayıt olup girişi KeyKey'e kaydedince uygulamanın doğrulanmış sitesi de kayda adres olarak girer; kayıt o sitede tarayıcıda ve Windows'ta da bulunur. İnternetle doğrulama yalnızca "Siteleri internetten doğrula" açıksa yapılır ve yalnızca uygulamanın kendi sitesine sorulur.
- **Uygulama logoları her yerde:** bağlı uygulamanın simgesi kayıtla (şifreli) taşınır; Windows'ta ve uygulama telefondan kaldırılınca da görünür. Önceden bağlanmış kayıtlara simge, KeyKey telefonda açıkken kendiliğinden eklenir. 1.16.0'ın senkron dosyasını ve yedeğini 1.15 ve öncesi okuyamaz, "KeyKey'i güncelle" der: eşitlediğin bütün cihazları (bilgisayar dahil) güncelle.

### Değişenler

- 2FA kodları büyük ve eşit genişlikli rakamlarla; koda dokununca kopyalanır.
- Ayarlar'ın en üstünde yedek ve senkron durumunu tek bakışta gösteren bir kart.
- Tanıtımdaki "Nerede ne var" yeni menüyü anlatıyor.

### Düzeltilenler

- + ile eklenen bir kartın ya da notun listesindeyken Kasa sekmesine dokunmak Kasa'ya dönmüyordu.
- + panelinden açılan formlarda ilk kutu bazen klavyeyle odaklanmıyordu.
- Parmak izi açıkken doldurmada ve kilit ekranında klavye, parmak izi penceresinden önce bir an açılıp kapanıyor, ekranın yarısı kararıyordu. Klavye artık yalnızca parmak izi iptal edilince ya da başarısız olunca açılır.
- %200 yazı boyunda arama kutusu yazılanı kırpıyordu.
- Telefonda kayıt ayrıntısının alttaki düğmeleri ekranın altına oturmuyor, boşlukta duruyordu.
- Senkron başka cihazdan gelen bir değişikliği yazarken tam o saniyelerde bir kaydı favoriye, çöp kutusuna ya da klasöre almak o değişikliği bu cihazda ezebiliyordu; notlarda ezilen metin kayboluyordu. HOTP de aynı kodu ikinci kez üretebiliyordu.

## 1.15.1

### Düzeltilenler

- **Windows:** Microsoft Store'dan ya da GitHub'daki kurucuyla kurulan 1.15.0 Google Drive'a bağlanamıyordu; Google girişi kabul etmiyordu. Derlemeye giren Google istemci kimliğinin başında görünmez bir karakter vardı. Android'de değişen bir şey yok.

## 1.15.0

### Yeni

- **Windows sürümü:** KeyKey Windows 11'de de çalışıyor. Aynı kasa Google Drive ya da kendi sunucunla (WebDAV) telefonunla bilgisayarın arasında eşitlenir; yeni bilgisayar senkrondan kurulabilir. Parolalar, kartlar, notlar, 2FA kodları, yedek ve içe aktarma Windows'ta da var; otomatik doldurma ve passkey yalnızca Android'de.
- **Windows'a özgü:** Windows Hello ile açma; kopyalanan parola Windows'un pano geçmişine ve bulut panosuna girmez; KeyKey penceresi ekran görüntüsünde ve ekran paylaşımında görünmez; oturum kilitlenince, ekran kapanınca ve uykuda kasa kilitlenir. Ekrandaki 2FA QR kodu Win+Shift+S ile seçilip panodaki görselden eklenir.
- **Geniş pencere:** liste solda, seçilen kaydın ayrıntısı sağda; Ctrl+F arama, Ctrl+N yeni kayıt, Ctrl+L kilit, Ctrl+C parola ve Ctrl+B kullanıcı adı kısayolları. Pencere boyutu ve konumu hatırlanır.
- **Dağıtım:** Microsoft Store'da ve GitHub'da yönetici izni istemeyen bir kurucuyla.

### Değişenler

- Kullanım koşulları sürüm 6: kasanın bilgisayarda da durabildiği, Windows Hello ve aynı Windows kullanıcısıyla çalışan programlar yazıldı; uygulama yeni koşulları bir kez gösterir. Gizlilik bildirimine Windows bölümü eklendi.
- Uygulamadaki metinler telefona özgü değil: senkron, yedek ve içe aktarma ekranları "bu cihaz" diyor (Ayarlar'daki grup artık "Cihazlar arası"), çünkü eşitleme artık bilgisayarı da kapsıyor.
- Kasa veritabanı şema 3'e geçiyor (bilgisayarda Google Drive iznini saklayan, yalnızca o cihazda duran şifreli tablo). Yedek ve senkron dosyası değişmedi: 1.14.0 ile 1.15.0 cihazlar eşitlenmeye devam eder.

### Düzeltilenler

- Bütün projenin gözden geçirilmesinde bulunan 33 hata düzeltildi. Öne çıkanlar: bazı Google Authenticator dışa aktarma kodları reddediliyordu; Android 14 ve üstünde parola değiştirme formlarında eski parola yeni parola kutularına da doluyordu; senkron sırasında ana parola değişirse değişiklik öteki cihazlarda geri alınabiliyordu; içe aktarma yarıda kalırsa yeniden denemede 2FA hesapları eklenmiyordu; iki adımlı girişlerde kullanıcı adı kaydedilmiyordu; kasa dosyası bir an erişilemezse uygulama mesajsız takılıyordu.
- Ekran okuyucu ve klavye: Windows'ta anahtarlar açık/kapalı okunuyor; Tab sırası yan menü, liste ve ayrıntı arasında doğru dönüyor, odaktaki öğe ekranda kalıyor; Esc açık ayrıntıyı her yerden kapatıyor.

## 1.14.0

### Yeni

- **Google Drive ile senkron:** senkronda yer olarak Google Drive seçilebiliyor; Google hesabını seçmen yeter. Kasa ana parolanla şifreli gider ve Drive'da KeyKey'e ayrılmış gizli bir klasörde durur; KeyKey Drive'ındaki öteki dosyaları göremez. Yeni telefon Google Drive'dan da kurulabiliyor. Kendi sunucunla (WebDAV) eşitleme aynen sürüyor.

### Değişenler

- Kullanım koşulları sürüm 5: senkronun Google Drive'la da yapılabildiği yazıldı; uygulama yeni koşulları bir kez gösterir. Gizlilik bildirimine Google Drive bölümü eklendi.
- Yedekler içerik sürümü 7 ile yazılıyor; 1.13.0 yeni yedeği açmaz, güncellemeni söyler. Senkron dosyası değişmedi: 1.13.0 ile 1.14.0 telefonlar eşitlenmeye devam eder.
- QR okuyucunun kütüphanesi yeni sürümüne geçti: kamerayla ve görselden okuma aynı çalışıyor, uygulama biraz küçüldü.

## 1.13.0

KeyKey'in Google Play'deki ilk sürümü.

### Neler var

- **Şifreli kasa:** ana parola, kurtarma anahtarı ve parmak iziyle açılır. Kasa Argon2id ile türetilen anahtarla, her kayıt XChaCha20-Poly1305 ile şifrelenir; kayıt adları, kullanıcı adları ve adresler de şifrelidir. Arka planda kilitlenme süresi seçilebilir, kurtarma anahtarı yenilenebilir.
- **Parolalar, kartlar ve güvenli notlar:** klasörler, sık kullanılanlar, özel alanlar, parola geçmişi, çöp kutusu ve toplu seçim. Parola üretici (karakter ve sözcük), güç ölçer ve parola raporu; istersen parolaların bilinen sızıntılarda görülüp görülmediği, parolanın kendisi gönderilmeden denetlenir.
- **2FA kodları:** TOTP, HOTP ve Steam Guard. QR kodu tarayarak, görselden ya da elle eklenir; bir parola kaydına bağlanabilir.
- **Otomatik doldurma:** uygulamalarda ve güvenilen tarayıcılarda giriş bilgileri ve kartlar; yeni girişleri kaydetme önerisi; klavyenin öneri şeridinde satır içi öneriler. Uygulamanın Android'in doğruladığı sitesi eşleşir; istersen uygulamanın sitesi internetten de doğrulanır.
- **Passkey sağlayıcısı** (Android 14 ve üstü): sitelerde ve uygulamalarda passkey oluşturma ve onunla giriş.
- **Yedek ve taşıma:** şifreli yedek dosyası, seçtiğin klasöre otomatik yedek, kendi WebDAV sunucun (Nextcloud, ownCloud) üzerinden uçtan uca şifreli senkron. Bitwarden, KeePass (`.kdbx`), KeePassXC, Firefox, Chrome, Aegis, 2FAS ve Google Authenticator'dan içe aktarma.
- **Gizlilik:** hesap yok, KeyKey'in sunucusu yok, analitik ve reklam yok. İnternete yalnızca senin açtığın özellikler için çıkılır ([gizlilik bildirimi](https://audrq.github.io/KeyKey/gizlilik/)).
- **Arayüz:** Türkçe ve İngilizce, açık ve koyu tema, TalkBack ve büyük yazı desteği.

### Bilmen gerekenler

- KeyKey telefondaki uygulamalardan yalnızca ana ekranda simgesi olanları görür. Başka bir uygulamanın içinden açılan, kendi simgesi olmayan bir giriş ekranında ilk kayıt uygulamaya kendiliğinden bağlanmaz; ilk doldurmada bir onay ister.
- Kasa, yedek ve senkron dosyaları önceki sürümlerle aynı biçimde; yedekten geri yükleyerek eski bir kurulumdan geçebilirsin.
