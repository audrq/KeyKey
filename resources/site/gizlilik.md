---
title: Gizlilik bildirimi
lang: tr
permalink: /gizlilik/
other: /privacy/
---

# Gizlilik bildirimi

**Son güncelleme:** 2026-12-27 · English: [Privacy policy](privacy.md)

KeyKey hiçbir veri toplamaz. Hesap ve KeyKey'in bir sunucusu yoktur; kasan telefonunda ya da bilgisayarında, şifreli durur. KeyKey internete yalnızca şunlar için çıkar: parola raporundaki [sızıntı kontrolü](#sızıntı-kontrolü), açarsan [senkron](#senkron), açarsan otomatik doldurmada [uygulamanın sitesinin doğrulanması](#uygulamanın-sitesini-doğrulama) ve Windows'ta kurulum dosyasıyla kurduysan [güncelleme denetimi](#windowsta). Sızıntı kontrolünde ve site doğrulamasında parolaların ve kasan cihazdan çıkmaz; senkronda kasanın yalnızca ana parolanla şifrelenmiş bir kopyası senin seçtiğin yere (Google Drive ya da kendi sunucun) gider. Ağ kodu altı dosyadadır ve başka bir yerde ağ kodu olmadığını her derlemede bir test denetler; açık kaynak kodundan herkes doğrulayabilir.

## Toplanmayanlar

- Hesap, kayıt veya kimlik bilgisi yok. KeyKey'i kullanmak için hesap açılmaz.
- Analitik, kullanım istatistiği, reklam kimliği ve reklam yok.
- Hata raporu gönderimi yok. Bir hata bildirmek istersen audrqq@gmail.com adresine yazarsın; neyi paylaşacağına sen karar verirsin.
- Üçüncü taraf izleme kütüphanesi yok.

## Cihazda tutulanlar

- Girdiğin parolalar, passkey'ler, kartlar, güvenli notlar, 2FA hesapları ve ayarlar yalnızca senin cihazında, ana parolandan türetilen anahtarla şifrelenmiş bir veritabanında durur (Argon2id ve XChaCha20-Poly1305).
- Android'in bulut yedeği kapalıdır; kasa Google hesabına yedeklenmez.
- Senkronu açarsan klasör adresi, kullanıcı adı ve uygulama parolası (WebDAV) ya da seçtiğin Google hesabının e-postası (Google Drive) kasanın içinde, ayar kaydında şifreli durur. Kasanın yedeğine de girer (yedek şifreli). Android'de Google'ın verdiği erişim izni hiçbir yere yazılmaz; Windows'ta nasıl saklandığı [aşağıda](#windowsta).
- İki istisna var, ikisi de uygulamanın kendi klasöründe ayrı, şifresiz küçük birer dosya ve başka hiçbir bilgi içermez:
  - Tema seçimin (sistem, açık ya da koyu): kilit ekranı da seçtiğin temayla açılsın diye.
  - [Kullanım koşullarını](kosullar.md) kabul ettiğin: yalnızca kabul edilen koşulların sürüm numarası. Koşullar kasa açılmadan önce sorulduğu için kasanın içinde tutulamaz.
- Uygulamayı kaldırınca bütün verisi silinir. Önce bir yedek almazsan veri geri getirilemez. Windows'ta bu siteden indirdiğin kurulum dosyasıyla kurduysan kaldırıcı kasayı silmez; [aşağıda](#windowsta).

## İzinler

| İzin | Neden |
|---|---|
| Kamera | Yalnızca 2FA QR kodu tararken istenir. Görüntü kaydedilmez, cihazdan çıkmaz. |
| Biyometri (parmak izi) | Kasayı parmak iziyle açmak için. Parmak izinin kendisi KeyKey'e hiç ulaşmaz; Android yalnızca "doğrulandı" bilgisini verir. |
| Bindirme pencerelerini gizleme | KeyKey ekrandayken başka uygulamaların üstüne pencere çizip dokunuşları kandırmasını önlemek için. |
| İnternet | Parola raporundaki sızıntı kontrolü için, sen dokununca; açarsan senkron için, yalnızca Google Drive'la ya da senin girdiğin sunucuyla; açarsan otomatik doldurmada uygulamanın sitesini doğrulamak için. Ne gittiği aşağıda: [sızıntı kontrolü](#sızıntı-kontrolü), [senkron](#senkron), [site doğrulama](#uygulamanın-sitesini-doğrulama). |

Konum, rehber ve depolama izinleri istenmez.

## Otomatik doldurma

KeyKey'i doldurma servisi olarak seçersen Android, bir giriş formuna dokunduğunda formun yapısını (alan türleri, uygulamanın paket adı, tarayıcıdaysa sitenin alan adı) KeyKey'e verir. KeyKey bunu yalnızca doğru kaydı önermek için kullanır ve saklamaz. Kaydetme önerisini kabul edersen yalnızca senin onayladığın kullanıcı adı ve parola kasaya eklenir. Kayıtları uygulamalara bağlayabilmek için KeyKey telefonda ana ekranda simgesi olan uygulamaları görebilir; bütün uygulamaları görme izni istemez.

Bir uygulamada doldururken KeyKey, Android'in o uygulama için doğruladığı siteleri de okur (Android 12 ve üstü). Bu bilgi telefonda kalır; ağa çıkılmaz.

## Passkey'ler

Android 14 ve üstünde KeyKey'i passkey sağlayıcısı olarak seçersen (Ayarlar → Otomatik doldurma → **Passkey sağlayıcısı**), bir site ya da uygulama passkey istediğinde Android isteği KeyKey'e verir: sitenin adı, hesabın adı, sitenin meydan okuması ve isteyen uygulamanın paket adı ile imza özeti. KeyKey bunları yalnızca passkey'i oluşturmak ya da onunla imzalamak için kullanır.

- **Ne saklanır:** Oluşturduğun ya da içe aktardığın passkey'ler (özel anahtarı dahil) kasanın içinde, kayıtla birlikte şifreli durur ve yedeğine ve senkrona girer. İstekler saklanmaz.
- **Ne gider:** Yanıt (oluşturmada açık anahtar, girişte imza ve hesabın kimliği) Android üzerinden yalnızca passkey'i isteyen siteye ya da uygulamaya gider; özel anahtar hiçbir yere gitmez. Passkey'i bir uygulama istediyse ve [uygulamanın sitesini doğrulama](#uygulamanın-sitesini-doğrulama) açıksa, KeyKey o sitenin `assetlinks.json` dosyasını aynı kuralla okuyabilir.
- **Kasa kilitliyken** KeyKey isteğe hangi sitelerde passkey'in olduğunu söylemez; yalnızca "KeyKey'in kilidini aç" seçeneğini verir.
- Passkey'ler şifresiz dışa aktarma dosyasına yazılmaz.

## Pano

Kopyaladığın parola, kart bilgisi, not ve 2FA kodları panoda "hassas" olarak işaretlenir (Android 13 ve üstü, klavye önizlemesinde görünmez) ve 30 saniye sonra silinir. Windows'ta kopyalanan metin pano geçmişine (Win+V) ve bulut panosuna girmez; 30 saniye sonra ya da KeyKey kapanınca, pano hâlâ KeyKey'in kopyasını taşıyorsa silinir.

## Sızıntı kontrolü

Parola raporunda **İnternetten denetle**'ye dokunursan KeyKey, parolalarının bilinen veri sızıntılarında görülüp görülmediğini [Have I Been Pwned](https://haveibeenpwned.com/Passwords)'ın Pwned Passwords hizmetine sorar. Sen dokunmadan hiçbir şey gönderilmez; otomatik ya da arka planda denetim yoktur.

- **Ne gider:** Her parolanın SHA-1 özetinin yalnızca ilk 5 karakteri (örneğin `5BAA6`). Parolanın kendisi, özetin geri kalanı, kayıt adı, kullanıcı adı ve site gitmez. Karşılaştırma telefonda yapılır (k-anonimlik).
- **Kime gider:** `api.pwnedpasswords.com` (Have I Been Pwned; hizmet Cloudflare üzerinden sunuluyor), yalnızca HTTPS ile.
- **Karşı taraf ne görür:** IP adresin, sorulan önekler ve zamanı. İstekte `User-Agent: KeyKey` dışında tanımlayıcı, çerez ya da hesap yoktur. Bir IP adresinden gelen önek kümesi bir kasanın parmak izi gibi kullanılabilir; tek başına parolayı ele vermez.
- **Ne saklanır:** Hiçbir şey. Sonuç yalnızca bellekte durur; ekrandan çıkınca ya da kasa kilitlenince silinir.

Veri Have I Been Pwned'ındır ve CC BY 4.0 lisansıyla kullanılır.

## Senkron

Ayarlar → **Senkron**'u açarsan KeyKey, kasanın şifreli bir kopyasını senin girdiğin WebDAV klasörüne (Nextcloud, ownCloud ya da başka bir WebDAV sunucusu) yazar ve aynı klasörü kullanan cihazlarının dosyalarını okur. Senkron kapalıyken hiçbir şey gönderilmez.

- **Ne gider:** Kasanın, yedekle aynı biçimde ana parolanla şifrelenmiş kopyası: kayıtlar, silinen kayıtların kimlikleri ve zamanları, cihazın adı: telefonda modeli (örneğin SM-G780G), Windows'ta bilgisayarın adı (Ayarlar → Sistem → Hakkında'daki ad). Ad, öteki cihazlarının senkron ekranındaki Cihazlar listesinde görünür. Dosya adında bu kurulumun rastgele 6 karakterlik kimliği vardır (`keykey-sync-a1b2c3.keykey`). Kullanıcı adı ve uygulama parolası sunucuya giriş için her istekte HTTPS içinde gider; dosyaya yazılmaz.
- **Kime gider:** Yalnızca senin girdiğin sunucuya, yalnızca HTTPS ile (yönlendirme izlenmez). KeyKey'in ya da geliştiricilerinin bir sunucusu yoktur; geliştiriciler dosyalara erişmez.
- **Karşı taraf ne görür:** IP adresin, dosya adları, boyutları ve değişme zamanları. İçeriği ana parolan olmadan okuyamaz ve değiştiremez; ana parolanı çevrimdışı deneyebilir, bu yüzden ana parolanın güçlü olması önemlidir.
- **Ne saklanır:** Sunucuda her telefonun bir dosyası. Senkronu kapatırken bu telefonun dosyasını da silebilirsin; sunucunun dosya geçmişi ve çöp kutusu KeyKey'in erişiminde değildir.

### Google Drive ile

Yer olarak Google Drive'ı seçersen KeyKey, Android'in hesap seçicisinde seçtiğin Google hesabı için Google'dan yalnızca bir izin ister: Drive'da KeyKey'e ayrılmış gizli uygulama klasörünü (`drive.appdata`) okuyup yazmak. KeyKey Drive'ındaki öteki dosyaları, e-postalarını, kişilerini ya da başka hiçbir Google verisini göremez.

- **Ne gider:** Yukarıdaki şifreli senkron dosyası, Google Drive'a, HTTPS ile. İznin seçtiğin hesaba ait olduğunu doğrulamak için Drive'dan hesabın e-postası okunur.
- **Google ne görür:** Google hesabın, IP adresin, dosya adları, boyutları ve değişme zamanları. İçeriği ana parolan olmadan okuyamaz. Drive'ı Google'ın kendi gizlilik politikası altında kullanırsın.
- **Ne saklanır:** Drive'ın gizli uygulama klasöründe her cihazın bir dosyası; KeyKey dosyanın eski sürümlerini her yazmadan sonra siler. Telefonda yalnızca hesabın e-postası, kasanın içinde şifreli. Google'ın verdiği kısa ömürlü erişim izni yalnızca bellekte durur.
- **Windows'ta:** Google'a giriş tarayıcında yapılır; Google izni yalnızca bu bilgisayara (`127.0.0.1`) geri verir. KeyKey her açılışta yeniden giriş istememek için Google'ın verdiği yenileme jetonunu bu bilgisayarda, kasanın içinde ayrı bir anahtarla şifreli saklar. Bu jeton yedeğe ve senkron dosyasına girmez; senkronu kapatınca silinir.
- **Silmek:** Senkronu kapatırken bu telefonun dosyasını silebilirsin. Hepsini silmek için Google Drive'ın web sitesinde Ayarlar → Uygulamaları yönet → KeyKey → Seçenekler → Gizli uygulama verilerini sil. KeyKey'in iznini Google hesabı → Güvenlik → Üçüncü taraf bağlantıları'ndan kaldırabilirsin.
- **Sınırlı kullanım:** KeyKey'in Google API'lerinden aldığı bilgileri kullanması ve başka bir uygulamaya aktarması, Sınırlı Kullanım şartları dahil [Google API Hizmetleri Kullanıcı Verileri Politikası](https://developers.google.com/terms/api-services-user-data-policy)'na uyar. Google verileri yalnızca kasanı senin cihazların arasında eşitlemek için kullanılır; KeyKey'in ya da geliştiricilerinin bir sunucusuna gitmez, kimseye aktarılmaz, satılmaz, reklam için ya da yapay zekâ modeli eğitmek için kullanılmaz ve hiçbir insan tarafından okunmaz.

## Uygulamanın sitesini doğrulama

Ayarlar → Otomatik doldurma → **Uygulamanın sitesini internetten doğrula**'yı açarsan (varsayılan kapalı), bir uygulamada eşleşen kayıt yoksa KeyKey uygulamanın kendi sitesi olduğunu söylediği sitenin `assetlinks.json` dosyasını okur. Dosya uygulamayı onaylıyorsa kayıt eşleşir ve uygulama kayda bağlanır; o kayıtta bir daha sorulmaz.

- **Ne gider:** Yalnızca sabit adres isteği: `https://<site>/.well-known/assetlinks.json`. Kasadan hiçbir şey, kayıt adı, kullanıcı adı ya da parola gitmez.
- **Kime gider:** Yalnızca hem uygulamanın kendi sitesi olduğunu söylediği hem de kasanda kaydı bulunan siteye, yalnızca HTTPS ile (yönlendirme izlenmez). Bir doldurmada en fazla 4 site.
- **Karşı taraf ne görür:** IP adresin ve zamanı; buradan o siteyle ilgili bir uygulamada doldurma yapmak üzere olduğun ve kasanda o siteden bir kayıt bulunduğu çıkarılabilir. İstekte `User-Agent: KeyKey` dışında tanımlayıcı, çerez ya da hesap yoktur.
- **Ne saklanır:** Onaylanırsa uygulama kayda bağlanır (kasanın içinde, şifreli). Onaylanmazsa hiçbir şey.

## Dosyalar

Yedek, dışa ve içe aktarma dosyaları yalnızca Android'in ya da Windows'un dosya seçicisiyle senin seçtiğin yere yazılır ya da oradan okunur. Drive gibi bir konum seçersen dosyayı oraya Android'in kendisi taşır; KeyKey dosyayı hiçbir yere göndermez. Şifresiz dışa aktarma çift onay ister ve dosyanın şifresiz olduğu açıkça söylenir.

## Windows'ta

KeyKey'in Windows sürümü de veri toplamaz; yukarıdaki her şey geçerlidir. Farklar:

- **Nerede durur:** kasa ve ayarlar Windows kullanıcı klasöründe, `%APPDATA%\aaudraa\KeyKey\`. Microsoft Store sürümü, bu Windows kullanıcısında daha önce bu siteden indirdiğin kurulum dosyasıyla kurulan sürüm kullanılmadıysa Windows'un uygulamaya ayırdığı klasörü, kullanıldıysa aynı klasörü kullanır. Tema ve koşul dosyalarının yanında pencere boyutu ve konumu da ayrı küçük bir dosyada, yalnızca sayılar olarak durur.
- **İzin:** Windows'ta izin sorulmaz; KeyKey masaüstü uygulamalarının standart yetkisiyle çalışır. Kamera ve Android'deki otomatik doldurma Windows sürümünde yok (yerine kısayolla doldurma var); ekrandaki bir QR kodu panodaki görselden okunur. QR okununca KeyKey panoyu temizler (bu arada başka bir şey kopyalamadıysan). Windows'un pano geçmişi (Win+V) açıksa kesilen görsel orada kalır; oradan sen silersin. Ekran Alıntısı Aracı kestiğin görüntüyü ayrıca Resimler klasörüne kaydedebilir.
- **Kısayolla doldurma:** kısayola bastığında KeyKey öndeki pencerenin program dosyasının adını (`steam.exe` gibi) ve başlığını okur, öneri için kullanır. Bunlar hiçbir yere gitmez. Son seçtiğin kayıt, o program ya da tahmin edilen site için bu bilgisayarda, kasanın cihaza özel şifreli bölümünde hatırlanır (en çok 200 tane); kayıt silinince unutulur. Kullanıcı adı ve parola tuş vuruşu olarak yazılır, panoya girmez.
- **Tarayıcı eklentisi (Zen ve Firefox):** eklenti bu siteden indirdiğin kurulum dosyasıyla kurulan KeyKey ile çalışır, Microsoft Store sürümüyle çalışmaz. Eklentiyi kurarsan tarayıcı ile KeyKey bilgisayarın içinde, yalnızca senin Windows kullanıcına açık bir bağlantıyla konuşur; ağa bir şey gitmez. Bir giriş kutusuna tıkladığında eklenti KeyKey'e yalnızca sayfanın adresini (`https://github.com` gibi, yol ve sorgu olmadan) ve kutunun türünü söyler. KeyKey eklentiye yalnızca o adresle eşleşen kayıtların adını ve kullanıcı adını gönderir; parola yalnızca listeden tıkladığın kayıt için ve yalnızca o sayfaya gider. Giriş, kayıt ya da şifre değiştirme formu gönderildiğinde (HTTPS sayfalarda ve localhost'ta; `http` sayfalar atlanır) eklenti, kaydetme önerisi için aynı bilgisayardaki KeyKey'e sayfanın adresini, kullanıcı adını ve şifreyi (şifre değiştirmede eski şifreyi de) gönderir; bu veriler yalnızca aynı bilgisayardaki KeyKey'e gider, hiçbir sunucuya gitmez. Kasadaki şifre aynıysa, site "Sorulmayacak siteler" listesindeyse ya da Ayarlar'daki "Yeni şifreleri kaydetmeyi öner" kapalıysa öneri kurulmaz. Kaydet, Güncelle ya da Düzenle'den birini seçmezsen (Şimdi değil, Bu sitede sorma, yanıt gelmemesi, 2 dakika dolması ya da KeyKey'in kapalı olması) hiçbir şey kaydedilmez ve şifre unutulur; Kaydet/Güncelle'yi seçersen kullanıcı adı ve parola kasaya yazılır, Düzenle'yi seçersen KeyKey'in kaydetme penceresi açılır ve kayıt ancak orada kaydedersen yazılır. KeyKey şifreyi 2 dakika ya da şerit kapanana kadar bellekte tutar; yanıt verilmese ya da tarayıcı kapansa da süre dolunca kendiliğinden siler. Düzenle seçildiyse ve kasa kilitliyse bekleyen düzenleme en çok 5 dakika tutulur; kasa açılmazsa süre dolunca kendiliğinden silinir. Eklenti de şifreyi KeyKey'den yanıt gelene kadar tutar, sonra unutur; kademeli girişte kullanıcı adı adımının kullanıcı adını aynı sekmede en çok 5 dakika bellekte tutar. 1.26.0'dan itibaren eklentinin güncellemesini tarayıcı Mozilla'nın eklenti sitesinden (addons.mozilla.org) alır; 1.25.2 ve öncesi GitHub'daki `updates.json` dosyasını okuyarak güncellenir. Eklenti diske hiçbir şey kaydetmez ve hiçbir sunucuya bağlanmaz; Mozilla'nın imzası için gönderilen yalnızca eklentinin kendi kodudur, senin verin değil. KeyKey bağlantıyı kurmak için `HKCU\Software\Mozilla\NativeMessagingHosts` altına bir kayıt ve kendi klasörüne küçük bir dosya yazar; kaldırınca ikisi de silinir. KeyKey kilitliyken de listede kayıtların görünmesi için (Ayarlar → Otomatik doldurma → "Kilitliyken siteleri göster", varsayılan açık) kayıtların adı, kullanıcı adı ve adresleri kasa klasöründeki `kilitli_oneriler.bin`'de, Windows'un senin hesabına bağlı şifrelemesiyle durur; parola yoktur. Senin Windows hesabınla çalışan bir program bu dosyayı açabilir. Ayarı kapatınca ve KeyKey'i kaldırınca silinir. "Bu sitede sorma" dediğin sitelerin listesi de kasa klasöründeki `sorulmayacak_siteler.bin`'de, Windows'un senin hesabına bağlı şifrelemesiyle durur; yalnızca alan adlarını içerir. Senin Windows hesabınla çalışan bir program bu dosyayı açabilir. Siteleri Ayarlar → Otomatik doldurma → "Sorulmayacak siteler"den tek tek kaldırabilirsin; KeyKey'i kaldırınca dosya silinir.
- **Güncelleme denetimi:** bu siteden indirdiğin kurulum dosyasıyla kurduysan KeyKey açılıştan bir dakika sonra ve günde bir kez KeyKey'in sitesine (`audrqq.com/keykey`) son sürümünü sorar. Giden tek bilgi KeyKey'in sürüm numarasıdır; siteyi barındıran Cloudflare her istekte olduğu gibi IP adresini görür. Yeni sürümü kurmayı seçersen kurucu aynı siteden indirilir. 1.26.0 ve öncesi bunu GitHub'a sorar. Ayarlar → Hakkında → **Güncellemeleri denetle** ile kapatılır. Microsoft Store sürümünde bu denetim yok.
- **Bildirim alanı ve başlangıç:** "Windows açılınca başlat"ı açarsan Windows'un başlangıç listesine (`HKCU\...\Run`) KeyKey'in yolu yazılır; kapatınca ve kaldırınca silinir.
- **Kaldırmak:** Microsoft Store sürümünü kaldırınca, Windows'un ona ayırdığı klasörü kullanıyorsa verisi de silinir. Bu siteden indirdiğin kurulum dosyasıyla kurduysan kaldırıcı yalnızca programı siler; kasa klasörü yanlışlıkla silinmesin diye kalır, istersen kendin silersin.

## Bağlantılar

Bir kayıtta **Siteyi aç**'a ya da Ayarlar'ın Hakkında bölümündeki bir bağlantıya dokunursan KeyKey yalnızca o adresi tarayıcına verir, sayfayı tarayıcı yükler. Başka hiçbir şey aktarılmaz; sayfayı KeyKey değil tarayıcın yükler.

## Bu site

Bu site çerez kullanmaz ve ziyaretçi izleme betiği çalıştırmaz. Dil seçimini (`TR` / `EN`) hatırlamak için yalnızca tarayıcının yerel deposunda (`localStorage`) `dil` bilgisini tutar; bu bilgi cihazından çıkmaz. Siteyi barındıran Cloudflare, her web isteğinde olduğu gibi IP adresini ve açtığın sayfanın adresini görür.

## Değişiklikler

Bu bildirim değişirse yeni hâli bu sayfada yayımlanır ve uygulamanın sürüm notlarında yazar. İnternete çıkan yeni bir özellik eklenirse bildirimde açıkça yazar ve kullanım koşulları yeniden sorulur.

## İletişim

Sorular ve güvenlik bildirimleri için: [audrqq@gmail.com](mailto:audrqq@gmail.com).
