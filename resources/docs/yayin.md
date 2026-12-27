# Yayın

KeyKey yalnızca Google Play'de dağıtılır. Bu belge anahtarları, sürüm numarasını ve bir sürümün nasıl çıkarıldığını anlatır.

## Anahtarlar

| Anahtar | Nerede | Ne işe yarar |
|---|---|---|
| **Uygulama imza anahtarı** | Google'da (Play App Signing). Bizde kopyası yok. | Kullanıcıların telefonuna giden APK'ları imzalar. Play Console bu anahtarın sertifika özetlerini (SHA-1, SHA-256) "Uygulama bütünlüğü" sayfasında gösterir; uygulamanın imzasına bağlı her şey (site doğrulaması, Google girişi) bu özetleri kullanır. |
| **Yükleme anahtarı** | GitHub'daki `yayin` ortamının gizli değerlerinde; şifreli arşivi D: diskinde ve Google Drive'da. | Play'e gönderilen AAB'yi imzalar. Play yalnızca bu anahtarla imzalı AAB'yi kabul eder. |
| **Play erişimi (anahtarsız)** | Saklanan bir anahtar yok: GitHub OIDC ile Workload Identity Federation (WIF). `yayin` ortamında iki değişken var: `KEYKEY_PLAY_WIF_PROVIDER` ve `KEYKEY_PLAY_SERVICE_ACCOUNT` (gizli değil). | Yayın zincirinin AAB'yi Google Play'e yüklemesini ve production dağıtımını yönetmesini sağlar; işler kısa ömürlü belirteç alır. Kurulum ve erişimi kesme: [api-yukleme](../google-play/api-yukleme.md). |
| Hata ayıklama anahtarı | Geliştiricinin bilgisayarında (`~/.android/debug.keystore`). | Yerel derlemeler ve emülatör denemeleri. |

### Yükleme anahtarı

[`yukleme-anahtari-olustur.sh`](../scripts/yukleme-anahtari-olustur.sh) anahtarı bir kez üretir:

- RSA 4096 bit, 30 yıl geçerli, takma adı `keykey-upload`.
- Anahtarın kendi parolası rastgele üretilir. Anahtar ve parolası, 7z ile AES-256 şifreli bir arşive girer (dosya adları da gizli). Arşivin parolasını proje sahibi seçer ve kâğıda yazar.
- Arşiv `D:\KeyKey-yukleme-anahtari\` klasörüne (USB bellek E: takılıysa oraya da) yazılır ve kopyaların özeti denetlenir. Proje sahibi arşivi Google Drive'a da yükler.
- Anahtar, `yayin` ortamına dört gizli değer olarak girer: `KEYKEY_UPLOAD_KEYSTORE_BASE64`, `KEYKEY_UPLOAD_KEYSTORE_PASSWORD`, `KEYKEY_UPLOAD_KEY_PASSWORD`, `KEYKEY_UPLOAD_KEY_ALIAS`. Sertifikanın SHA-256 özeti de depo değişkeni olur: `KEYKEY_UPLOAD_CERT_SHA256`. Şifresiz dosyalar silinir.

Betik Git Bash'te, ayrı bir pencerede çalıştırılır: `cd /d/Projeler/KeyKey && bash resources/scripts/yukleme-anahtari-olustur.sh`. `--deneme` bayrağıyla geçici bir klasöre yazar ve GitHub'a hiçbir şey göndermez.

**Yükleme anahtarı kaybolursa ya da sızarsa:** eski arşivi (`D:\KeyKey-yukleme-anahtari\keykey-yukleme-anahtari.7z`, E:'deki kopyası da) başka bir klasöre taşı; betik var olan bir arşivin üstüne yazmaz. Betiği yeniden çalıştır, yeni anahtarı üretip `yayin` ortamına yükler. Yeni arşivi açıp sertifikayı dışa aktar: `keytool -export -rfc -keystore keykey-yukleme-anahtari.jks -alias keykey-upload -file yukleme-sertifikasi.pem`. Play Console → Test ve yayın → Uygulama bütünlüğü → "Yükleme anahtarını sıfırla" ile `.pem` dosyasını gönder. Google onaylayınca (birkaç gün sürebilir) yeni anahtar geçerli olur. Uygulamanın imzası değişmez: kullanıcılar bir şey fark etmez.

## Sürüm numarası

`pubspec.yaml`'daki `version: <ad>+<derleme numarası>` satırı iki şey belirler:

- **Ad** (`versionName`) [anlamsal sürümdür](https://semver.org/lang/tr/): `BÜYÜK.KÜÇÜK.YAMA`. Kasa veya yedek biçimini eskisiyle açılamayacak şekilde değiştiren sürüm büyük numarayı artırır, yeni özellik küçük numarayı, yalnızca düzeltme yama numarasını.
- **Derleme numarası** (`versionCode`) her yayında 1 artar ve hiç azalmaz. **Play'e bir kez yüklenen numara bir daha kullanılamaz**, yükleme silinse bile. Bu yüzden Play'e yalnızca yayın iş akışının imzaladığı AAB yüklenir; deneme derlemeleri Play'e gitmez.
- Sürüm adında `-` olan etiketler (`v1.14.0-beta.1` gibi) ön sürüm sayılır.
- Değişiklikler [değişiklik günlüğüne](../CHANGELOG.md) "Yayımlanmamış" başlığı altında yazılır; yayında başlık sürümün adını alır.

### "Yenilikler" metinlerinin biçimi

Proje sahibi (2026-12-08), Store'un 1.22.0 metni için: "bu tip yenilik açıklamaları iyi, bütün platformlarda böyle hazırla". Play (`changelogs/<derleme numarası>.txt`), Microsoft Store ([`microsoft-store/`](../microsoft-store/)) ve GitHub yayın notunun baş kısmı aynı biçimde yazılır:

- Her değişiklik bir madde: kısa konu, iki nokta, sonra kullanıcının ne kazandığı ve nasıl kullanacağı (tuş, menü yolu: "Ayarlar → Kilit"). Senli, sıcak dil; teknik terim yok.
- Düzeltme, görünen sonucuyla anlatılır ("Windows Hello artık küçük pencerenin arkasında kalmıyor, her zaman en önde çıkıyor"), "hata düzeltildi" diye değil.
- O platformun aldığı son sürümden bu yana olan her şey (Store 1.17.0'dan 1.21.1'e geçerken aradaki her şey yazıldı).
- "Hata düzeltmeleri ve iyileştirmeler" gibi dolgu satırı yok. Türkçe ve İngilizce aynı maddeler.
- Örnek: `• Yeni kilit seçeneği "Bilgisayar kilitlenince": Windows oturumun açıkken kasa da açık kalır, kısayol hiç sormadan doldurur. Win+L, ekranın kapanması ve uyku kilitler.`

## Sürüm çıkarmak

1. `pubspec.yaml`'daki `version` satırını ve `extension/manifest.json`'daki `version`'ı (yalnızca ad, `+` olmadan) güncelle ve değişiklik günlüğündeki "Yayımlanmamış" başlığını sürümün adıyla değiştir (`## 1.14.0`). Etiket, bu satırdaki sürümün başına `v` eklenmiş hâli olmalı: `version: 1.14.0+21` için `v1.14.0`. Uyuşmazsa iş akışı durur.
2. Play'in "Bu sürümdeki yenilikler" metnini [yukarıdaki biçimde](#yenilikler-metinlerinin-biçimi) iki dilde yaz: `fastlane/metadata/android/{en-US,tr-TR}/changelogs/<derleme numarası>.txt` (en çok 500 karakter). Yoksa CI'daki `check-fastlane.py` durur.
3. Değişikliği `main`'e birleştir.
4. Etiketi at ve gönder: `git tag v1.14.0 && git push origin v1.14.0`. Etiket göndermek tek başına yayın başlatmaz.
5. Yayını etiket üzerinde elle başlat. Örneğin `gh workflow run yayin.yml --ref v1.27.0` varsayılan olarak yalnızca dahili teste (`internal`) yükler. Kapalı test (`alpha`) duraklatıldı. Kanal ve oran hatalıysa zincir onaydan önce, derleme işinde durur. `yayin` ortamında bilerek onaylayıcı yok (proje sahibinin kararı, 2026-12-22: yayın otomatik ilerlesin): zincir başlatılınca imzaya ve yüklemeye kendiliğinden geçer. Ortam yalnızca `v*` etiketlerinde çalışır.
6. Zincir bitince `play` işi AAB'yi, `mapping.txt`'yi ve "Yenilikler" metinlerini seçilen kanallara yükler; elle bir şey yapman gerekmez. `KEYKEY_PLAY_WIF_PROVIDER` ya da `KEYKEY_PLAY_SERVICE_ACCOUNT` yoksa iş uyarıyla atlanır; o zaman taslak sürümden `keykey-<sürüm>.aab`'yi indirip Play Console'da önce iç test kanalına yükle, "Yenilikler" metnini `fastlane/metadata/android/<dil>/changelogs/<derleme numarası>.txt`'den kopyala. Eşleme dosyasını elle yüklemek gerekmez: AAB içinde (`BUNDLE-METADATA/com.android.tools.build.obfuscation/proguard.map`) taşınır ve Play onu kendisi alır (1.16.0'da denetlendi); taslaktaki `keykey-<sürüm>-mapping.txt` yedek kopyadır.
   - Dahili testteki sürümü telefona Play'den kurup [dene](../google-play/test.md#denetim-listesi). Başarılıysa aynı etikette `gh workflow run play-yukselt.yml --ref v1.27.0` ile [üretime yükselt](../google-play/api-yukleme.md#dahili-testten-üretime-yükseltme). AAB'yi tekrar yükleme.
   - Dağıtım varsayılan olarak %20 ile başlar. Oranı `play-oran.yml` ile değiştir, sorun varsa `play-durdur.yml` ile durdur. Yükseltirken veya sonrasında yalnızca proje sahibi açıkça isterse `-f oran=1` ile %100'e aç.
7. Taslak yalnızca depo sahibine görünür. Taslak, iş akışı bitip dosyalar denetlenince yayımlanır (en son sürüm olarak); Store'u ya da Play'i beklemez. Store 2026-12-07'de bekletilmişti; 1.17.0 onaylanınca (2026-12-08) yeniden güncelleniyor: taslaktaki MSIX Partner Center'a yüklenir (aşağıda "Store'a yükleme"), Store'un "Bu sürümdeki yenilikler" metni [`microsoft-store/`](../microsoft-store/) altındaki açıklama dosyalarında. Taslağa gerekirse kısa bir Android bölümü eklenir. **Windows'ta 1.26.0 ve öncesinin uygulama içi güncelleme denetimi hâlâ GitHub yayınını kullanır.** Bu kurulumların yeni sürüme geçebilmesi için yayını GitHub'da da aç. 1.16.0 bu yolla 2026-12-05'te ilk herkese açık GitHub yayını oldu; daha eski taslaklar (1.13.0, 1.15.0, 1.15.1) aynı gün silindi, etiketleri duruyor.
   - **Taslakta `.xpi` ve `updates.json` yoksa taslak YAYIMLANMAZ; Mozilla onayı gelip `eklenti-ekle.yml` bitene kadar bekler ya da aşağıdaki yol izlenir.** Yayımlanırsa 1.25.2 ve öncesi kurulumların okuduğu `releases/latest/download/updates.json` 404 olur ve dosya sonradan eklenemez (iş akışı yalnızca taslağa yükler). Play yüklemesi bunu beklemez: `play` işi taslaktan bağımsızdır. (Ön sürümde eklenti zaten yoktur; ön sürüm "en son yayın" sayılmaz, bu kural ona uygulanmaz.)
   - **İnceleme uzarsa (1.26.0'da kullanıldı):** önceki yayının Mozilla imzalı `keykey-zen-<eski sürüm>.xpi` ve `updates.json` dosyaları değiştirilmeden taslağa eklenir (`gh release upload`), yayın notuna eklentinin eski sürüm olduğu yazılır, sonra taslak yayımlanır. Önce eski eklenti yeni uygulamayla gerçek tarayıcıda denenir (`zen_extension_test.dart`, `extension/` yerine eski `.xpi`'nin içi). `eklenti-ekle.yml` yayımlanmış sürüme yazmaz: onay gelince yeni imzalı eklenti ve `updates.json` bir sonraki sürümle ya da proje sahibinin onayıyla bu yayına elle konur.
   - **Eklenti nasıl gelir:** 1.26.0'dan itibaren eklenti Mozilla'nın listelenen kanalında (`--channel listed`) ve `resources/firefox-eklenti/magaza.json` meta verisiyle imzalanır ([tarayıcı eklentisi](tarayici-eklentisi.md#paketleme-ve-imza)). Zincir sürümü yalnızca gönderir (`web-ext sign --approval-timeout 0`), sonra [`imzali-al.mjs`](../scripts/eklenti/imzali-al.mjs) onayı en çok 10 dakika bekleyip imzalı dosyayı AMO API'sinden alır (dosya durumu `unreviewed` iken bekler, `public` olunca indirir, `disabled` olunca hata verir); listeleme incelemesi bundan uzun sürebilir. O zaman taslakta `keykey-zen-<sürüm>.xpi` ve `updates.json` eksik kalır: Mozilla onaylayınca [`eklenti-ekle.yml`](../../.github/workflows/eklenti-ekle.yml) iş akışını çalıştır: `gh workflow run eklenti-ekle.yml -f surum=<sürüm>`. İş akışı yalnızca taslak sürümlere ve var olan dosyaların üstüne yazmadan yükleme yapar. Günlükte "sürümü hiç oluşmadı" hatası varsa Mozilla gönderimi almamıştır (nedeni `web-ext sign` çıktısında); `eklenti-ekle.yml` de bulamaz. Mozilla gönderimi reddetse de `eklenti` işi uyarıyla yeşil biter. İşi yeniden koşma: ona bağlı `play` işi de koşar ve aynı sürüm kodu reddedilir. Bunun yerine paketi Mozilla'nın geliştirici sayfasından elle "listed" olarak yükle, onaydan sonra `gh workflow run eklenti-ekle.yml -f surum=<sürüm>` çalıştır. `updates.json` ve `keykey-zen-<sürüm>.xpi` 1.25.2 ve öncesi kurulumların son sürüme geçmesi içindir; sonrası Mozilla'dan güncellenir.
8. **GitHub yayını yayımlandıktan sonra siteyi güncelle.** `resources/site` dizininde sırasıyla `npm run build` ve `npx wrangler deploy` çalıştır. Cloudflare'daki [sürüm bilgisinde](https://audrqq.com/keykey/indir/surum.json) `surum`, `dosya`, `boyut` ve `sha256` alanlarını yayımlanan Windows kurucusuyla karşılaştır. `https://audrqq.com/keykey/indir/<dosya>` adresinden kurucunun indirilebildiğini doğrula. **Site güncellenmeden 1.26.1 ve sonraki sürümler yeni sürümü görmez.**

### Windows (1.15.0'dan)

Aynı etiket Windows dosyalarını da üretir ([`yayin-zinciri.yml`](../../.github/workflows/yayin-zinciri.yml)'deki "Windows paketleri" işi, `windows-2025`): Store'a gidecek imzasız `KeyKey-<sürüm>-windows-x64.msix` ve sitede dağıtılacak `KeyKey-<sürüm>-windows-x64-kurulum.exe`. İkisi de yayın denetiminden ([`check-windows-release.ps1`](../scripts/check-windows-release.ps1): beklenen DLL listesi, MSIX'te yalnızca `runFullTrust`) geçer ve taslağa girer; yayın notunun sonuna Windows bölümü ve SHA-256 özetleri eklenir ([`windows-surum-notu.sh`](../scripts/windows-surum-notu.sh)). Bu iş anahtar kullanmaz, onay beklemez.

- **Gerekenler:** GitHub sırları `GOOGLE_DESKTOP_CLIENT_ID` ve `GOOGLE_DESKTOP_CLIENT_SECRET` (Google Cloud'daki masaüstü istemcisinin JSON'ından), GitHub değişkenleri `KEYKEY_MSIX_IDENTITY_NAME`, `KEYKEY_MSIX_PUBLISHER` ve `KEYKEY_MSIX_PUBLISHER_DISPLAY_NAME` (Partner Center → Ürün kimliği). Biri eksikse gerçek yayın durur; prova deneme kimliğiyle ve Drive'sız derler. Sırlar düz metin olarak girilir: PowerShell'den boru ile verilen metnin başına görünmez U+FEFF (BOM) eklenebilir; 1.15.0'da böyle oldu ve Store sürümü Google'a bağlanamadı. Zincir baştaki ve sondaki BOM'u ve boşluğu atar, biçim yine tutmazsa durur; uygulama da kimliği kırparak kullanır.
- **Store'a yükleme:** taslaktan MSIX'i indir, Partner Center'da yeni gönderimin "Paketler" adımına yükle; Store metinleri ve formlar [`microsoft-store/`](../microsoft-store/) altında. Store paketi kendisi imzalar.
- **Yerelde:** `flutter build windows --release`, sonra `powershell -ExecutionPolicy Bypass -File resources/scripts/windows-paketle.ps1` (Windows SDK ve Inno Setup 6 gerekir). MSIX'i bu bilgisayarda denemek için [`windows-msix-deneme-imza.ps1`](../scripts/windows-msix-deneme-imza.ps1) (UAC onayı ister, iş bitince `-Kaldir`).

### Yayın iş akışı

[`yayin.yml`](../../.github/workflows/yayin.yml), bir `v*` etiketi üzerinde elle başlatılınca (`workflow_dispatch`; girdiler `kanallar` ve `oran`) [`yayin-zinciri.yml`](../../.github/workflows/yayin-zinciri.yml)'yi çağırır; zincir yalnızca okuma izniyle çalışır:

1. **Derleme** (anahtara erişmez): etiket `pubspec.yaml` ile uyuşuyor mu (main'den başlatılırsa burada durur; imza, eklenti gönderimi, taslak ve Play yüklemesi çalışmaz), mağaza metinleri Play'in sınırlarında mı, Play kanalları ve oranı geçerli mi ([`play-ayarlari.sh`](../scripts/play-ayarlari.sh); production her zaman kademeli ve tek başına); `flutter build appbundle --release`. Geçici Gradle indirme hatalarında (HTTP 429 veya `could not resolve plugin artifact`) derleme yeniden denenir ([`yeniden-dene.sh`](../scripts/yeniden-dene.sh)). Çıktı imzasız AAB ve `mapping.txt`. Gradle bağımlılıkları, `ci.yml`'deki Android işinin kaydettiği önbellekten yalnızca okunarak (`actions/cache/restore`) geri yüklenir; zincir önbelleğe yazmaz, böylece etiket ve PR koşuları imzalı derlemenin girdisini değiştiremez. Önbellek Maven Central'ın 429 (Too Many Requests) ve geçici eklenti indirme hatalarına karşı ilk savunmadır; yine de bu hatalar gelirse derleme 120 sn arayla 5 kez denenir. Beş deneme de düşerse (2026-12-13'te oldu) başarısız işi bir kez yeniden çalıştır: `gh run rerun <id> --failed`. `main`'in Gradle önbellek anahtarı 2026-12-06'dan beri değişmediği için önbellek tazelenmiyor; 429 tekrarlarsa önbelleği tazele.
2. **İmza ve denetim** (`yayin` ortamı; onay beklemez): anahtar parolalarla açılıyor mu; [`imzala.sh`](../scripts/imzala.sh) AAB'yi `jarsigner` ile imzalar ve doğrular; [`aab-sertifikasi.sh`](../scripts/aab-sertifikasi.sh) sertifika özetini `KEYKEY_UPLOAD_CERT_SHA256` ile karşılaştırır; bundletool AAB'den evrensel bir APK üretir (tek kullanımlık bir anahtarla imzalanır, yükleme anahtarı bundletool'a verilmez) ve [`check-release-apk.sh`](../scripts/check-release-apk.sh) onu denetler (izinler, şifresiz trafiğin ve derin bağlantının kapalı olması, R8, semboller, yayına girmemesi gereken dosyalar, deneme değerleri). Anahtar dosyası işin sonunda, iş düşse de silinir.
3. **Zen eklentisi:** lint ve testler ayrı, sırsız bir işte derlemeyle birlikte başlar. Mozilla'ya gönderim geri alınamadığı için yalnızca bu denetim, derleme, imza ve Windows işleri geçince, `yayin` ortamında yapılır (provada gönderilmez). İş yeniden çalıştırılırsa (`gh run rerun <id> --failed`) ve sürüm Mozilla'da zaten varsa `web-ext sign` hata verir, imzalı dosya yine AMO API'sinden alınır. Taslak ve Play yüklemesi zincirin bitmesini beklediği için Mozilla en çok yaklaşık 15 dakika geciktirir.
4. **Play'e yükleme** (`yayin.yml`'deki `play` işi, `yayin` ortamı; zincir bitince, taslaktan bağımsız): [`r0adkll/upload-google-play`](https://github.com/r0adkll/upload-google-play) imzalı AAB'yi, `mapping.txt`'yi ve "Yenilikler" metinlerini seçilen kanallara yükler. Anahtar yoksa uyarıyla atlanır. Onaylayıcı tanımlıysa `yayin` ortamı bu işte de onay bekler. Ayrıntılar ve gerekçe (fastlane yerine action, SHA sabitleme): [api-yukleme](../google-play/api-yukleme.md#5-nasıl-çalışır).
5. **Taslak sürüm** (`yayin.yml`'deki tek yazma izinli iş): `keykey-<sürüm>.aab` ve `keykey-<sürüm>-mapping.txt`; notlar değişiklik günlüğünün o sürüme ait bölümü ([`surum-notu.sh`](../scripts/surum-notu.sh)). Taslak yalnızca depoya yazma yetkisi olanlara görünür. Ara dosyalar (artifact) en çok 1 gün, imza onayını bekleyen imzasız AAB 30 gün tutulur.

### Yayın provası

[`yayin-provasi.yml`](../../.github/workflows/yayin-provasi.yml) aynı zinciri tek kullanımlık bir anahtarla çalıştırır: yayın dosyalarına dokunan her PR'da, haftada bir ve elle. Gerçek anahtara erişmez, taslak oluşturmaz. Play'e yüklemez ama varsayılan kanal ve oranın geçerli olduğunu doğrular. Betik testleri ([`yeniden-dene-test.sh`](../scripts/yeniden-dene-test.sh), [`surum-notu-test.sh`](../scripts/surum-notu-test.sh), [`play-ayarlari-test.sh`](../scripts/play-ayarlari-test.sh), [`play-dagitim-test.sh`](../scripts/play-dagitim-test.sh)) ve değişiklik günlüğünde güncel sürümün bölümü olduğu da burada denetlenir. Etiket bu yüzden ilk kez çalışan bir zinciri tetiklemez.

Flutter sürümü `ci.yml` ve `yayin-zinciri.yml`'de aynı olmalı; CI'daki "Sürüm uyumu" adımı denetler.

## Play'e ilk yükleme ve testler

Play Console'daki adımlar, mağaza metinleri ve formların cevapları [`resources/google-play/`](../google-play/) klasöründe. AAB'nin Play'e API ile otomatik yüklenmesi (servis hesabı, izinler, kanal ve oran): [api-yukleme](../google-play/api-yukleme.md).
