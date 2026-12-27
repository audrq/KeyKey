# Google Drive senkronu

Faz 2'nin tasarımı. [Senkron](senkron.md) belgesinin üstüne kurulur: dosya biçimi, birleştirme, silme kayıtları, yuva birleştirme, tetikler, cihaz listesi, senkrondan kurma ve kasaya katılma orada tanımlı ve **değişmez**. Bu belge yalnızca yeni taşıyıcıyı, Google yetkilendirmesini ve ekranlardaki farkları anlatır.

## Neden

Bugünkü senkron, kullanıcının bir WebDAV sunucusu (Nextcloud gibi), adresi ve uygulama parolası olmasını istiyor. Çoğu Android kullanıcısında bunlar yok, ama hepsinde bir Google hesabı ve Drive var. Hedef: kullanıcı yalnızca Google hesabını seçer, iki telefonu (ya da telefon ve tableti) aynı kasada tutar; Drive yalnızca şifreli dosya görür.

İkinci neden Faz 3: Windows sürümü telefonla bu senkron üzerinden eşitlenecek. Aynı Google Cloud projesindeki bir masaüstü istemcisinin aynı uygulama klasörüne erişebilmesi gerekir; bu, kod yazılmadan önce doğrulanır ([Doğrulanacaklar](#doğrulanacaklar) 4).

## Hedefler

- Ayarlar → Senkron'da ve kurulumdaki **Senkrondan kur**'da **Google Drive** seçeneği. Sunucu adresi, kullanıcı adı ya da parola sorulmaz; Google'ın kendi hesap seçme ve izin ekranı kullanılır.
- Senkron dosyaları kullanıcının Drive'ında, **uygulamaya ayrılmış gizli klasörde** (`appDataFolder`) durur. KeyKey kullanıcının başka hiçbir Drive dosyasını göremez; kullanıcının öteki uygulamaları da bu klasörü göremez.
- Telefonda hiçbir Google parolası, yenileme jetonu ya da kalıcı kimlik bilgisi saklanmaz. Her eşitleme Android'den kısa ömürlü bir erişim izni alır, izin yalnızca bellekte durur.
- WebDAV senkronu olduğu gibi kalır. Dosya biçimi aynıdır.
- Bütün telefonlar kaybolursa son çare **Senkrondan kur**'dur. Uygulama klasörü Drive arayüzünde görünmediği için kullanıcı dosyayı Drive'dan indirip Geri yükle'de açamaz; [senkron](senkron.md#senkron-dosyası) belgesindeki "sunucudaki dosya son çare yedeğidir" cümlesi Drive'da bu yolla gerçekleşir. Ayrı bir "Drive'daki dosyayı kaydet" düğmesi yapılmaz; elle ve otomatik yedek bu iş için zaten var.
- Google'ın uzun uygulama incelemesine takılmamak: yalnızca **hassas olmayan** `drive.appdata` izni istenir.

## Hedef olmayanlar

- **Aynı kasada iki taşıyıcı birden.** Bir telefon ya WebDAV ya Drive ile eşitler. Aynı kasanın bir telefonu WebDAV, öteki Drive kullanırsa birbirlerini görmezler; ekran hangi yerin kullanıldığını açıkça yazar.
- **Drive'da görünen bir klasör** (`drive.file` ile "KeyKey" klasörü). Kullanıcının dosyayı yanlışlıkla taşıması, silmesi ya da paylaşması mümkün olurdu; gizli klasör bu riskleri kaldırır. Kullanıcı yine de Drive → Ayarlar → Uygulamaları yönet'ten klasörün boyutunu görebilir ve silebilir.
- **Google Play hizmetleri olmayan telefonlar** (Huawei gibi). Drive seçeneği orada açıklamayla kapalı görünür; WebDAV kalır.
- **Kasa kilitliyken ya da arka planda eşitleme** ([senkronla](senkron.md#hedef-olmayanlar) aynı).
- **Bir Google hesabındaki birden çok kasa.** Bir hesabın uygulama klasörü tek bir kasaya aittir; WebDAV'daki klasör kuralının aynısı.
- **Windows tarafı.** Faz 3'ün işi; bu faz yalnızca Android'i yapar ama Faz 3'ün önünü kapatacak bir seçim yapmaz.

## Karşı hedefler

Çalışsa bile başarısızlık sayılacaklar:

- Bir eşitlemenin kullanıcı fark etmeden **başka bir Google hesabına** yazması ya da okuması (çok hesaplı telefonda hesabın sessizce değişmesi).
- Erişim izninin, Google hesap adının ya da yenileme jetonunun günlüğe, hata mesajına, yedeğe veya senkron dosyasına girmesi.
- Kullanıcının dokunmadığı bir anda Google izin ekranının açılması (otomatik eşitlemede).
- Google Play hizmetleri olmayan bir telefonda uygulamanın çökmesi ya da WebDAV senkronunun bozulması.
- Drive'a şifresiz kayıt, parola, kayıt adı ya da kullanıcı adı gitmesi.

## Yaklaşımlar

### Google yetkilendirmesi

| Yaklaşım | Kazanç | Bedel |
|---|---|---|
| **1. Android'in yetkilendirme istemcisi (`AuthorizationClient`), Kotlin ve pigeon köprüsüyle** (seçilen) | Google'ın Android için bugün önerdiği yol. İzin ekranını ve hesap seçimini sistem gösterir. Kalıcı jeton yok: her seferinde kısa ömürlü erişim izni. Tek yeni bağımlılık `play-services-auth`. Drive ile konuşan kod tek bir Dart dosyasında, ağ denetimi altında. | Biraz Kotlin yazılır. Google Play hizmetleri gerekir. |
| 2. Hazır Flutter paketleri (`google_sign_in`, `googleapis`, `extension_google_sign_in_as_googleapis_auth`) | Daha az kod. | Daha çok bağımlılık; ağ kodu paketlerin içine dağılır ve ağ denetim testi kapsayamaz. Kimlik doğrulama (oturum açma) da gelir, bize yalnızca yetkilendirme gerekiyor. |
| 3. Tarayıcı üzerinden OAuth (AppAuth) | Play hizmetlerine bağlı değil. | Google, Android istemcilerinde özel adres şemasıyla dönüşü varsayılan olarak kapatıyor. Yenileme jetonunu telefonda saklamak gerekir. |

**Seçim 1.** Bir parola yöneticisinde en değerli şey saklanmayan kimlik bilgisidir; 1. yol hiçbir jeton saklamaz ve ağ kodunu denetlenebilir tek bir yerde tutar. Proje zaten pigeon ile Kotlin köprüleri kullanıyor (parmak izi, pano, doldurma).

### Drive'daki yer

| Yaklaşım | Kazanç | Bedel |
|---|---|---|
| **1. Uygulama klasörü (`appDataFolder`, `drive.appdata`)** (seçilen) | Hassas olmayan izin. Kullanıcı ve öteki uygulamalar dosyayı göremez, taşıyamaz, paylaşamaz. Aynı Cloud projesinin masaüstü istemcisinin de erişmesi beklenir (Faz 3; doğrulanacak). | Kullanıcı dosyaları Drive'da göremez (yalnızca boyutu ve "gizli uygulama verilerini sil"). |
| 2. Görünen klasör (`drive.file`) | Kullanıcı dosyaları görür. | Yanlışlıkla taşıma, silme, paylaşma. Başka cihazda oluşturulan dosyaları görmek için seçici gerekir; çok cihazlı senkronu zorlaştırır. |
| 3. Bütün Drive (`drive`) | Her şey mümkün. | Kısıtlı izin: Google'ın güvenlik değerlendirmesi, aylar ve ücret. Gereğinden fazla yetki. |

**Seçim 1.** Yol haritasındaki "uygulamanın kendi klasörü" kararıyla da aynı.

## Tasarım

### Yetkilendirme köprüsü

`pigeons/platform_api.dart`'a yeni bir `@HostApi` (`DriveAuthApi`); Kotlin tarafı `com.google.android.gms.auth.api.identity.Identity.getAuthorizationClient(activity)` kullanır. İstenen tek kapsam `https://www.googleapis.com/auth/drive.appdata`.

- `isAvailable()`: Google Play hizmetleri var ve yeterince yeni mi (`GoogleApiAvailability`). Değilse Drive seçeneği kapalı görünür: "Bu telefonda Google Play hizmetleri yok. Kendi sunucunla (WebDAV) eşitleyebilirsin."
- `chooseAccount()`: Android'in hesap seçicisi (`AccountManager.newChooseAccountIntent`, yalnızca `com.google` türü, her zaman liste gösterir; izin gerektirmez). Kullanıcının seçtiği hesabın e-postası döner, vazgeçerse "vazgeçildi". **Google hesabını seç** her seferinde buradan geçer; böylece senkronu kapatıp başka hesapla yeniden açan kullanıcı, Google'ın önceki izni sessizce kullanmasıyla eski hesaba düşmez.
- `authorize(account, interactive)`: `AuthorizationRequest` kapsamla kurulur ve verilen hesaba bağlanır.
  - Sonuç izin ekranı gerektirmiyorsa (`hasResolution() == false`) erişim izni döner.
  - Gerektiriyorsa ve `interactive` ise `PendingIntent` ana aktiviteden başlatılır, dönen sonuçtan erişim izni okunur. Kullanıcı vazgeçerse "vazgeçildi" döner.
  - Gerektiriyorsa ve `interactive` değilse "izin gerekiyor" döner; ekran açılmaz.
  - Dönen değer: yalnızca erişim izni. Yetkilendirme sonucu hesabın e-postasını taşımaz (deneme: `toGoogleSignInAccount()` boş); hesap denetimi Drive'dan yapılır (aşağıda). İzin yalnızca bellekte tutulur, hiçbir yere yazılmaz.
- `clearToken(token)`: Drive 401 dönünce eski izin Android'in önbelleğinden atılır, bir kez yeniden `authorize` denenir.
- Etkileşimli `authorize` yalnızca kullanıcının dokunduğu bir düğmeden çağrılır: **Google hesabını seç**, **Yeniden bağlan**, **Şimdi eşitle**. Otomatik tetikler (açılış, değişiklik, öne gelme) her zaman etkileşimsizdir. Ekran açmayan Play hizmetleri işleri 30 saniyede biter; Play hizmetleri yanıt vermezse eşitleme beklemede kalmaz, `unauthorized` ile durur. **Yeniden bağlan** başarısız olursa kısa bir bildirim söyler, vazgeçilirse sessiz kalır.
- Köprü hata ayrıntısını (istisna metni, hesap adı) Dart'a taşımaz; yalnızca tür döner: `ok`, `consentRequired`, `cancelled`, `unavailable`, `failed`.

### Hesabın sabitlenmesi

Çok hesaplı bir telefonda eşitlemenin sessizce başka hesaba geçmemesi için:

- İlk bağlanmada hesap seçicide seçilen e-posta senkron bilgilerine (kasanın içinde, şifreli) yazılır.
- Sonraki her `authorize` o hesapla istenir.
- Her eşitlemenin başında, erişim izninin gerçekten o hesaba ait olduğu Drive'dan doğrulanır (`about?fields=user(emailAddress)`, küçük harfe çevrilip karşılaştırılır). Farklıysa eşitleme hiçbir şey okumadan ve yazmadan durur ve durum satırı senkronu kapatıp Google Drive'a yeniden bağlanmayı söyler; **Yeniden bağlan** burada gösterilmez, çünkü aynı hesabı yeniden istemek bunu düzeltmez. Bu denetim, köprünün hesabı sabitleyemediği durumda da korur. Hesap adı ilk izinden önce de küçük harfe çevrilir; Android'de hesap eşitliği harf duyarlıdır ve sonraki eşitlemeler ayardaki küçük harfli adla izin ister.

Kısa bir deneme bu noktaları doğruladı (bkz. [Doğrulanacaklar](#doğrulanacaklar)); "başka hesaba sessizce yazmama" kuralı değişmez.

### Drive istemcisi

`lib/core/network/drive_client.dart`, `SyncTransport` arayüzünü uygular. Ağ denetim testi (`network_audit_test.dart`) bu dosyaya da izin verecek şekilde güncellenir. [WebDAV istemcisinin](senkron.md#webdav-istemcisi) kuralları aynen geçerli: `dart:io` `HttpClient`, yalnızca HTTPS ve sistem sertifikaları, yönlendirme izlenmez, `User-Agent: KeyKey`, çerez yok, bağlanma 10 saniyede zaman aşımı, gönderim ve alım gövdeye göre uzayan süreyle, liste yanıtı 1 MiB, dosya 64 MiB ve kapsayıcı payı. Yeni bağımlılık yok (JSON `dart:convert` ile).

- Adres sabittir: `https://www.googleapis.com/drive/v3/` ve yükleme için `https://www.googleapis.com/upload/drive/v3/`. Testler için yalnızca yerel adres (`127.0.0.1`, `localhost`, `::1`) verilebilir, WebDAV'daki kural.
- Kimlik: her istekte `Authorization: Bearer <izin>`. İzin, istemciye bir işlevle verilir (`Future<String> Function()`); istemci Kotlin'i bilmez.
- `ensureFolder()`: bir şey yapmaz; uygulama klasörü her zaman vardır.
- `list()`: `files?spaces=appDataFolder&q=name contains 'keykey-' and trashed=false&fields=nextPageToken,files(id,name,size,modifiedTime,md5Checksum)&pageSize=100`, sayfalar izlenir (1.17.0'dan önce `keykey-sync-`; önek [dur notlarını](senkron-durdurma.md#not-dosyaları) da görmek için genişledi). `RemoteFile.etag` = `md5Checksum`. Ad → kimlik eşlemesi istemcide tutulur.
- **Aynı adda birden çok dosya:** Drive buna izin verir. Okumada en son değişen kullanılır; bu telefon kendi dosyasını yazarken fazlalarını siler. Başka telefonun yinelenen dosyalarına dokunulmaz.
- `read(name)`: `files/<id>?alt=media`. Kimlik bilinmiyorsa önce listelenir.
- `write(name, bytes)`: Her zaman **sürdürülebilir yükleme** (`uploadType=resumable`), çünkü Drive tek istekli yüklemeyi (`media`, `multipart`) 5 MB'a kadar öneriyor, senkron dosyası 64 MiB'a kadar olabilir. Dosya varsa `PATCH upload/drive/v3/files/<id>?uploadType=resumable`, yoksa `POST upload/drive/v3/files?uploadType=resumable` (üst bilgi: ad ve `parents: ["appDataFolder"]`); yanıttaki `Location` oturum adresine bütün içerik tek `PUT` ile gönderilir; bu `PUT` 200 ya da 201 ile biter. Oturum adresi `https://www.googleapis.com/` ile başlamıyorsa (testte yerel adres) istek yapılmaz, `badResponse`. Yarıda kalan oturum sürdürülmez, bir sonraki yazma baştan başlar. Drive bir dosyanın içeriğini tek seferde değiştirir; öteki telefonlar yarım dosya görmez, ara dosya ve taşıma gerekmez. Yükleme isteği `fields=id,md5Checksum,headRevisionId` ister; dönen `md5Checksum` yerelde hesaplanan MD5 ile (`crypto` paketi, zaten bağımlılık) karşılaştırılır, farklıysa ya da yoksa `badResponse`.
- **Eski sürümler:** Drive bir dosyanın önceki içeriklerini bir süre sürüm olarak tutar. Eski sürüm eski üst bilgiyi, yani eski parolayla açılan kopyayı taşır ([senkron güvenliği](senkron.md#güvenlik)). Bu yüzden bu telefon kendi dosyasını yazdıktan sonra dosyanın önceki sürümlerini siler (`files/<id>/revisions`, yüklemenin bildirdiği `headRevisionId` hariç; Drive listenin sırasını belgelemediği için sıraya bakılmaz, yanıtta `headRevisionId` yoksa hiçbir sürüm silinmez). Silme başarısız olursa eşitleme başarısız sayılmaz; bir sonraki yazmada yeniden denenir.
- `delete(name)`: `DELETE files/<id>`; 404 sorun değildir.
- **Hatalar → `SyncFailureKind`:** bağlantı ya da zaman aşımı → `offline`; 401 (yeniden izin denendikten sonra) ve 403 `insufficientPermissions` → `unauthorized`; 403 `storageQuotaExceeded` → `insufficientStorage`; 403 `rateLimitExceeded` / `userRateLimitExceeded`, 429 ve 5xx → bir kez kısa beklemeyle yeniden denenir, sonra `server`; 404 → `notFound`; 3xx → `redirect`; sınırı aşan yanıt → `tooLarge`; anlaşılmayan JSON → `badResponse`. Hesap uyuşmazlığı için yeni tür: `accountMismatch`. İzin ekranı gerekiyorsa yeni tür: `consentRequired`.
- Hata mesajları ve günlükler erişim iznini, e-postayı ve dosya kimliklerini taşımaz.

### Senkron bilgileri

`SyncSettings`, iki türü olan kapalı bir sınıfa dönüşür: `WebDavSyncSettings` (bugünkü beş alan) ve `DriveSyncSettings` (`account`: e-posta, `lastSyncAt`, `lastDigest`). Ayar kaydı **sürüm 9**; JSON'da `"kind": "webdav"` ya da `"drive"`. Sürüm 7 ve 8'deki `kind` alanı olmayan senkron nesnesi WebDAV olarak okunur. Okuma bugünkü kadar katıdır (tam alan kümesi, boş olmayan e-posta, 254 karakter sınırı).

Ayar kaydının sürümü arttığı için [yedeğin içerik sürümü kuralı](guvenlik-tasarimi.md#yedek-biçimi) işler: elle ve otomatik yedek **içerik sürümü 7** ile yazılır ki 1.13.0 yeni yedeğe "bozuk" değil "daha yeni" desin. **Senkron dosyası sürüm 6'da kalır**, çünkü ayar kaydı taşımaz ve içeriği değişmez; böylece Play'de güncelleme yayılırken 1.13.0 ile 1.14.0 telefonları WebDAV'da birbirini okumaya devam eder (1.10.x'teki ayrımın aynısı). Bugün tek bir sabit (`BackupCodec.payloadVersion`) ikisini de belirliyor; yedek ve senkron dosyası için yeniden iki ayrı sürüm olur ve sürümleri sabitleyen test buna göre güncellenir.

`bootstrap.dart`'taki taşıyıcı fabrikası ayarın türüne göre `WebDavClient` ya da `DriveClient` kurar.

### Ekranlar

**Ayarlar → Senkron** (kapalıyken) iki seçenek gösterir, Drive üstte:

```text
Senkron
Kasanı başka telefonlarınla eşitle. Dosyalar ana parolanla şifreli gider.

[ Google Drive ]          Google hesabını seçmen yeter
[ Kendi sunucum (WebDAV) ] Nextcloud ya da başka bir WebDAV sunucusu
```

**Google Drive** seçilince:

1. [Senkronu açmadan önceki açıklama penceresi](senkron.md#senkronu-açmak), Drive'a uyarlanmış metinle: dosyalar ana parolayla şifreli gider; Google dosyanın adını, boyutunu, değişme zamanlarını, Google hesabını ve IP adresini görür, içeriği göremez; dosyayı ele geçiren ana parolayı çevrimdışı deneyebilir; senkron yedek değildir; kaybolan bir telefonu durdurmak için ne yapılacağı (aşağıda).
2. **Google hesabını seç** → Google'ın hesap ve izin ekranı → izin.
3. Hesap doğrulanır, uygulama klasörü okunur ve [senkrondaki dört durum](senkron.md#senkronu-açmak) aynen işler: boş, aynı kasa, başka kasa (katılma ya da vazgeç), birden çok kasa ("Bu Google hesabında birden çok KeyKey kasası var." Senkron açılmaz; çözüm olarak Drive → Uygulamaları yönet'ten gizli verileri silmek anlatılır).

**Ayarlar → Senkron** (açıkken) bugünkü durum ve cihazlar ekranıdır; üstte yer satırı eklenir:

```text
Senkron                         Açık
Yer                             Google Drive · furkan@gmail.com
Son eşitleme                    2 dakika önce
[ Şimdi eşitle ]
...
```

- Otomatik eşitleme izin ekranı gerektirirse (kullanıcı izni Google hesabından kaldırdıysa) eşitleme durur ve durum satırı "Google Drive erişimi gerekiyor" der, yanında **Yeniden bağlan**.
- **Senkronu kapat** penceresi WebDAV'dakiyle aynı ("Bu cihazın dosyasını da sil" ve 1.17.0'dan beri "Bütün cihazlarda kapat" kutuları; [senkron](senkron.md#durum-ve-cihazlar)). Kaldır ve Bütün cihazlarda kapat öteki cihazları dur notuyla durdurur, Google iznine dokunmaz ([Senkronu öteki cihazlarda durdurmak](senkron-durdurma.md)). Google erişimi otomatik kaldırılmaz, çünkü aynı hesabı kullanan **öteki telefonların** erişimi de giderdi; pencere, erişimin Google hesabı → Güvenlik → Üçüncü taraf bağlantıları'ndan kaldırılabileceğini söyler.

**Kurulum → Senkrondan kur** de aynı iki seçeneği gösterir. Drive'da hesap seçimi → uygulama klasöründeki en son değişen dosya → kilit açma adımı → kasa kurulur ([senkrondan kurma](senkron.md#yeni-telefonu-senkrondan-kurmak)).

Bütün yeni metinler Türkçe ve İngilizce; ekranlar mevcut ayar ekranlarının kalıbında ve erişilebilirlik kurallarında.

### Kaybolan telefon

WebDAV'da her telefonun ayrı uygulama parolası vardı, biri tek başına iptal edilebiliyordu. Drive'da bütün telefonlar aynı Google hesabının aynı uygulama iznini kullanır:

- Kaybolan telefonun eşitlemesini durdurmak için kullanıcı Google hesabında o cihazın oturumunu kapatır (Google hesabı → Güvenlik → Cihazların) ya da KeyKey'in iznini kaldırır; ikincisi öteki telefonları da durdurur, onlar **Yeniden bağlan** ile döner.
- Kılavuz ve açıklama penceresi bunu söyler. Güvenlik tasarımının tehdit modeline yazılır.

## Google Cloud kurulumu

Proje sahibinin yapacağı adımlar ayrı bir belgede, ekran ekran: `resources/google-cloud/oauth.md`. Özet:

1. Google Cloud'da "KeyKey" projesi; Google Drive API açılır. Faturalandırma gerekmez.
2. Google Auth Platform → Marka bilgileri: uygulama adı, destek e-postası, ana sayfa `https://audrqq.com/keykey/`, gizlilik ve koşullar bağlantıları. Logo ve marka doğrulaması 2026-12-27'de onaylandı ([ayrıntı](../google-cloud/oauth.md)).
3. Kitle: Harici, **üretimde** (hassas olmayan izinle doğrulama gerekmez; "test" durumunda izinler 7 günde düşer ve yalnızca test kullanıcıları girebilir).
4. Veri erişimi: yalnızca `drive.appdata`.
5. İstemciler, her biri "Android" türünde, paket `io.github.aaudraa.keykey`:
   - geliştirme: bu bilgisayarın hata ayıklama anahtarının SHA-1'i (şimdi);
   - Play: Play Console → Uygulama imzalama'daki **uygulama imzalama anahtarının** SHA-1'i (Play Console'da uygulama açılınca);
   - yükleme anahtarının SHA-1'i (taslak yayındaki AAB ile kurulan denemeler için).

Android istemcisinin gizli anahtarı yoktur; depoya hiçbir kimlik bilgisi girmez. İstemci kimliği de uygulamaya gömülmez: Android paketi ve imzadan istemciyi kendisi bulur.

## Güvenlik

[Güvenlik tasarımına](guvenlik-tasarimi.md) gelecekler:

- **Ağ bölümü:** sızıntı kontrolü, WebDAV senkronu ve `assetlinks.json` doğrulamasının yanına dördüncü ağ yolu olarak Google Drive (`www.googleapis.com`); ağ kodu dört dosyada.
- **Otomatik kilit istisnası:** Google'ın hesap seçicisi ve izin ekranı ayrı etkinliklerdir ve uygulamayı arka plana alabilir. [Dosya seçicisi istisnasına](guvenlik-tasarimi.md#otomatik-kilit) eklenirler: KeyKey'in kendi açtığı bu ekranlar açıkken arka plan kilidi en fazla 3 dakika ertelenir, dokunmama kilidi çalışmaya devam eder. Yoksa varsayılan "hemen kilitle" ayarında kasa izin ekranının altında kilitlenir ve bağlanma sonuçsuz kalır. Bedeli seçicilerdekiyle aynı: ekran açıkken telefon bırakılırsa kasa en çok 3 dakika açık kalır.
- **Tehdit modeli, yeni satır — Google ya da Google hesabını ele geçiren:** WebDAV sunucusuyla aynı: dosya adlarını, boyutları, zamanları, IP adresini görür; dosyaları silebilir, eskisiyle değiştirebilir; içeriği okuyamaz, değiştiremez, uyduramaz. Ayrıca hangi Google hesabının KeyKey kullandığını bilir.
- **Erişim izni** yalnızca bellekte, en çok bir eşitleme boyunca durur; yenileme jetonu yoktur. Hesap e-postası ayar kaydında, kasanın içinde şifreli; elle ve otomatik yedeğe girer (yedek şifreli).
- **Eski sürümler** her yazmadan sonra silinir; Drive çöp kutusu kullanılmaz (dosyalar doğrudan silinir). Yine de silinmeden önce Google'ın kendi yedeklerinde kalmış bir kopya KeyKey'in erişiminde değildir; parola değişikliği iptal değildir kuralı aynen geçerli.
- **Kaybolan telefon:** yukarıdaki bölüm; WebDAV'dan zayıf olduğu yer (izin hesap düzeyinde) bilinen sınırlara yazılır.
- **Gizlilik bildirimi ve kullanım koşulları:** Drive senkronu açılırsa şifreli kasa kopyasının kullanıcının kendi Google Drive'ına gittiği; KeyKey ve geliştiricilerinin oraya erişmediği; Google'ın gördükleri; Google API Hizmetleri Kullanıcı Verisi Politikası'nın "sınırlı kullanım" beyanı (KeyKey Drive'dan aldığı veriyi yalnızca senkron için kullanır, kimseye aktarmaz). Koşullar sürümü artarsa ilk açılışta yeniden sorulur.
- **Play veri güvenliği formu:** dosya uçtan uca şifreli ve kullanıcının kendi hesabına gittiği için cevabın değişmemesi beklenir; [veri güvenliği](../google-play/veri-guvenligi.md) belgesi fazın sonunda yeniden gözden geçirilir.

## Sürümler

- Uygulama 1.14.0.
- Ayar kaydı sürüm 9; yedek içerik sürümü 7; senkron dosyası sürüm 6'da kalır.
- Veritabanı şeması değişmez.
- Yeni Android bağımlılığı: `com.google.android.gms:play-services-auth` (Google'ın kapalı kaynak kütüphanesi; [bağımlılıklar](bagimliliklar.md) güncellenir). `check-release-apk.sh` yeni izin ya da yerel kütüphane getirirse gerekçesiyle izin verilir.

## Testler

Cihazsız:

- **Drive istemcisi** (yerel bir HTTP test sunucusu, Drive'ın JSON yanıtlarıyla): listeleme ve sayfalar; yinelenen adlar; okuma; ilk yazma (multipart) ve güncelleme (media); MD5 uyuşmazlığı; eski sürümlerin silinmesi ve bunun başarısızlığının eşitlemeyi bozmaması; 401 → izni temizleyip bir kez yeniden deneme; 403 kota, 403 hız sınırı, 429, 5xx, 404, 3xx; zaman aşımı; büyük yanıt; yerel olmayan `http://` reddi; hata mesajında izin, e-posta ve kimlik yok; hesap uyuşmazlığında hiçbir dosya isteği yapılmaması.
- **Ayar kaydı:** sürüm 9 yazma ve okuma; sürüm 7-8 senkron nesnesi WebDAV olarak okunur; bozuk `kind`, eksik ya da fazla alan reddedilir; içerik sürümü kuralını sabitleyen test güncellenir.
- **Akışlar** (sahte köprü ve sahte taşıyıcıyla): Drive ile açma (dört klasör durumu), vazgeçme, izin gerektiren otomatik eşitlemenin ekran açmaması ve durumun "Yeniden bağlan" göstermesi, hesap uyuşmazlığı, Play hizmetleri yokken seçeneğin kapalı olması, Drive'dan kurma, kapatma.
- **Ağ denetimi:** dört dosya izinli.
- **Erişilebilirlik:** yeni ekranlar 320 dp ve %200 yazıyla, etiketler.

Cihazda:

- Kotlin köprüsü için birim testi yapılabilen kısımlar (sonuç türlerinin eşlenmesi).
- **Gerçek kullanıcı yolu, gerçek Drive ile:** Android 17 ve 11 emülatörlerinde, proje sahibinin bir Google hesabıyla (ayrı bir deneme hesabı önerilir). WebDAV'daki gibi ikinci telefon aynı emülatörde silinip senkrondan kurularak taklit edilir: kayıt ekle → öteki görür; sil → geri gelmez; parola değiştir → öteki yeni parolaya geçer; izni Google hesabından kaldır → "Yeniden bağlan".
- Proje sahibinin telefonunda bir kez, Play'den kurulan sürümle (Play imza anahtarının istemcisi eklendikten sonra).

**Yayın koşulu:** Play'den kurulan uygulama yalnızca Play imza anahtarının istemcisiyle Google'a tanınır; o istemci yoksa her kullanıcıda Drive bağlanamaz. Bu yüzden 1.14.0, Play istemcisi açılıp Play'in dahili test kanalından kurulan sürümle telefonda Drive denenmeden yayımlanmaz. Faz 2 de ancak bu denemeyle biter. O zamana kadar geliştirme ve emülatör denemeleri hata ayıklama anahtarının istemcisiyle sürer; Drive seçeneği gizlenmez.

## Doğrulanacaklar

Yazılmadan önce küçük bir Kotlin denemesiyle (atılan kod, ayrı bir etkinlik) Medium_Phone_API_37.0 emülatöründe, tek Google hesabıyla, 2026-11-29'da doğrulandı:

1. **Hesaba bağlama: tutuyor.** `setAccount` ile kurulan istek seçilen hesabın izin ekranını açtı ve `drive.appdata` izni döndü. Hemen ardından aynı istek ekran açmadan (`hasResolution() == false`) izin döndürdü. Emülatörde tek hesap olduğu için başka hesaba düşme durumu denenemedi; bunu Drive'daki e-posta denetimi yakalar.
2. **`about` e-postası: tutuyor.** `about?fields=user(emailAddress)` `drive.appdata` izniyle 200 döndü ve e-posta seçilen hesapla eşleşti. Yetkilendirme sonucunda e-posta yok (yukarıda), bu yüzden hesap denetiminin tek kaynağı bu çağrı.
3. **Sürümler: tutuyor.** Bir dosya oluşturulup iki kez güncellenince 3 sürüm listelendi; en yenisi dışındakiler silindi (204), 1 sürüm kaldı. Yükleme yanıtında `fields=id,md5Checksum` ile `md5Checksum` geldi. `clearToken` başarılı.
4. **Faz 3: tutuyor.** Aynı Cloud projesindeki masaüstü istemcisi (tarayıcıyla giriş, aynı hesap) Android'in yazdığı dosyayı uygulama klasöründe gördü. Faz 3'ün planı değişmez.
5. **Yaşam döngüsü: istisna gerekiyor.** Hesap seçici yalnızca `onPause` getirdi (Flutter'da `inactive`), ama Google'ın izin ekranı `onStop` getirdi (`hidden`/`paused`). İzin ekranı açıkken kilitlenmemek için kilit istisnası (`ExternalActivityGate`) gerekir ve eklenir.

Denemeden kalan `keykey-sync-deneme.keykey` dosyası deneme hesabının uygulama klasöründe durur. Adı senkron dosyası kalıbına uyduğu için gerçek Drive denemesinden önce silinir; okunamayan bir dosyanın eşitlemeyi bozmadığı da o sırada görülür.

## Belgeler

Güvenlik tasarımı (ağ, tehdit modeli, bilinen sınırlar), senkron belgesi ("Hedef olmayanlar"daki Drive maddesi bu belgeye bağlanır), kullanım kılavuzu (Senkron bölümü), gizlilik bildirimi ve kullanım koşulları (Türkçe ve İngilizce), `resources/google-cloud/oauth.md`, Play veri güvenliği belgesi, bağımlılıklar, değişiklik günlüğü, mağaza sürüm notu, yol haritası.

## Uygulayana kalanlar

- Ekranların son düzeni ve metinlerin son hali, mevcut senkron ekranlarının kalıbıyla.
- `SyncSettings` kapalı sınıfının ve fabrikanın tam biçimi; mevcut WebDAV kodunun ne kadar ortaklaşacağı.
- Drive test sunucusunun yanıt örnekleri.
- Yeniden deneme bekleme süresinin değeri (kısa ve tek sefer).
