# Play'e otomatik yükleme

Yayın zinciri imzalı AAB'yi, `mapping.txt`'yi ve "Yenilikler" metinlerini Google Play Developer API ile seçtiğin kanala kendisi yükler; Play Console'a elle dosya taşımazsın. Aşağıdaki 1-3. bölümler proje sahibinin **tek seferlik** adımlarıdır.

Erişim **anahtarsızdır**: GitHub Actions işi GitHub'ın OIDC belirtecini Google'a gösterir (Workload Identity Federation, WIF) ve servis hesabı adına kısa ömürlü bir belirteç alır. Kalıcı bir JSON anahtarı üretilmez, saklanmaz, sızamaz. Kuruluş politikası `iam.disableServiceAccountKeyCreation` olduğu gibi kalır; gevşetmen gerekmez.

Cloud ve Play Console'un menü adları Türkçe verilmiştir; konsol İngilizce açılırsa aynı sıradaki karşılıkları seç.

## 1. Google Cloud: anahtarsız erişim (Workload Identity Federation)

Servis hesabı zaten var: `keykey-play-yukleme`, e-postası `keykey-play-yukleme@keykey-516218.iam.gserviceaccount.com` (proje `keykey-516218`). Cloud rolü **yok**; yetkiyi Play Console'dan vereceksin (2. bölüm).

[console.cloud.google.com](https://console.cloud.google.com) → sağ üstte **Cloud Shell'i etkinleştir** → açılan terminale şu bloğu yapıştır:

```sh
PROJECT_ID=keykey-516218
SA=keykey-play-yukleme@keykey-516218.iam.gserviceaccount.com
REPO=audrq/KeyKey
gcloud config set project "$PROJECT_ID"
gcloud services enable androidpublisher.googleapis.com iamcredentials.googleapis.com sts.googleapis.com
gcloud iam workload-identity-pools create github --location=global --display-name="GitHub Actions"
gcloud iam workload-identity-pools providers create-oidc keykey-github \
  --location=global --workload-identity-pool=github --display-name="KeyKey yayin" \
  --issuer-uri="https://token.actions.githubusercontent.com" \
  --attribute-mapping="google.subject=assertion.sub,attribute.repository=assertion.repository,attribute.environment=assertion.environment" \
  --attribute-condition="assertion.repository_owner_id == '184309740' && assertion.repository == '$REPO' && assertion.environment == 'yayin'"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
gcloud iam service-accounts add-iam-policy-binding "$SA" \
  --role=roles/iam.workloadIdentityUser \
  --member="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository/${REPO}"
echo "gh variable set KEYKEY_PLAY_WIF_PROVIDER --env yayin --repo $REPO --body projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/providers/keykey-github"
echo "gh variable set KEYKEY_PLAY_SERVICE_ACCOUNT --env yayin --repo $REPO --body $SA"
```

Son iki satır iki `gh variable set` komutu yazdırır. Bunları kendi bilgisayarında (`gh` bağlıyken) çalıştır ya da Claude'a ver ([3. bölüm](#3-github-değişkenleri)).

Blok ne yapar:

- **`gcloud services enable ...`**: Play Developer API'yi (`androidpublisher`) açar. `sts` (Security Token Service) GitHub'ın OIDC belirtecini Google belirtecine çevirir; `iamcredentials` (IAM Credentials API) bu belirteçle servis hesabının kimliğine bürünmeyi sağlar. İkisi kapalıysa giriş adımı hata verir.
- **`workload-identity-pools create github`**: dış kimlikleri (burada yalnızca GitHub) toplayan havuzu açar.
- **`providers create-oidc keykey-github`**: havuza GitHub'ın OIDC yayıncısını (`https://token.actions.githubusercontent.com`) tanıtır. `attribute-mapping` belirtecin içindeki depo ve ortam bilgisini Google tarafında okunur kılar. `attribute-condition` yalnızca `audrq/KeyKey` deposundan ve `yayin` ortamında çalışan işleri kabul eder; başka depo ya da ortam, hatta aynı depodan `yayin` dışındaki bir iş, belirteç alamaz. `repository_owner_id` (`184309740`, hesabın değişmeyen kimliği; ad `aaudraa` iken de aynıydı) koşulu, hesap adı bir gün başkasına geçerse aynı adla açılan bir deponun belirteç almasını engeller. `yayin` ortamı da yalnızca `v*` etiketlerine açıktır.
- **`add-iam-policy-binding ... roles/iam.workloadIdentityUser`**: havuzdaki bu depoyu servis hesabına bağlar; yani depo, servis hesabı adına belirteç isteyebilir. Servis hesabının kendisine Cloud rolü verilmez; Play'de yapabildikleri 2. bölümdeki izinlerle sınırlıdır.
- **`echo` satırları**: proje numarasını hesaplayıp iki `gh variable set` komutunu yazdırır; elle numara aramazsın.

**Kullanıcı adı değişince (2026-12-20, `aaudraa` → `audrq`):** depo adı belirteçte değiştiği için koşul ve bağ eski adla kalır, `play` işi `unauthorized_client ... rejected by the attribute condition` hatası verir (1.24.1'de oldu). Cloud Shell'de koşulu ve bağı yeni ada çevir, eski bağı kaldır:

```sh
PROJECT_ID=keykey-516218
SA=keykey-play-yukleme@keykey-516218.iam.gserviceaccount.com
gcloud config set project "$PROJECT_ID"
PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
POOL="principalSet://iam.googleapis.com/projects/${PROJECT_NUMBER}/locations/global/workloadIdentityPools/github/attribute.repository"
gcloud iam workload-identity-pools providers update-oidc keykey-github --location=global --workload-identity-pool=github \
  --attribute-condition="assertion.repository_owner_id == '184309740' && assertion.repository == 'audrq/KeyKey' && assertion.environment == 'yayin'"
gcloud iam service-accounts add-iam-policy-binding "$SA" --role=roles/iam.workloadIdentityUser --member="${POOL}/audrq/KeyKey"
gcloud iam service-accounts remove-iam-policy-binding "$SA" --role=roles/iam.workloadIdentityUser --member="${POOL}/aaudraa/KeyKey"
```

Sonra yayın çalışmasının düşen işini yeniden çalıştır: `gh run rerun <id> --failed`.

Notlar:

- Bloğu yeniden çalıştırırsan havuz ve sağlayıcı satırları "zaten var" (`ALREADY_EXISTS`) hatası verir; o satırları atla, gerisi güvenle yeniden çalışır.
- Kuruluş politikası `iam.workloadIdentityPoolProviders` sağlayıcı oluşturmayı engelleyebilir (hata mesajında bu politika adı geçer). O zaman izin verilen sağlayıcılara `https://token.actions.githubusercontent.com` eklenmelidir.

## 2. Play Console'da izin

1. Play Console → **Kullanıcılar ve izinler → Yeni kullanıcıları davet et**.
2. E-posta: servis hesabının adresi (`...@...iam.gserviceaccount.com`).
3. **Uygulama izinleri** sekmesi → **Uygulama ekle** → yalnızca KeyKey. Şunları işaretle:
   - **Sürümleri test kanallarına yayınla** (Release apps to testing tracks): iç ve kapalı test yüklemeleri için.
   - **Sürümleri üretime yayınla, cihazları hariç tut ve Play App Signing'i kullan** (Release to production, exclude devices, and use Play App Signing): production'a yükleme, ilk yayın, oranı değiştirme ve durdurma için.
   - Uygulamayı görmek için gereken izin (**Uygulama bilgilerini görüntüle ve rapor indir**, View app information and download bulk reports) zaten seçili gelir; kalsın.
4. **Hesap izinleri** sekmesinde hiçbir şey seçme.
5. **Kullanıcıyı davet et**.

Notlar:

- Menü ve izin adları Play Console'da değişebilir; parantez içindeki İngilizce adlar aramak içindir.
- İznin etkili olması 24 saate kadar sürebilir. Hemen denersen API yetki hatası verir; bekleyip yeniden dene.
- Üretim izni isteğe bağlıdır: vermezsen `production` kanalına yükleme, `play-ilk-yayin`, `play-oran` ve `play-durdur` API'de yetki hatasıyla durur, test kanalları çalışmaya devam eder. İstersen yalnızca **Sürümleri test kanallarına yayınla** ile başla, üretime geçince üretim iznini sonradan ekle. Üretim iznini ileride yine Play Console'dan geri alabilirsin.

## 3. GitHub değişkenleri

Bunlar anahtar değil, kimlik sağlayıcısının adı ve servis hesabının e-postasıdır; gizli değildir, bu yüzden **secret** değil **değişken** (variable) olarak tutulur. İkisi de `yayin` ortamındadır; ortam yalnızca `v*` etiketlerine açıktır. Yükleme ve dağıtım işleri de bu ortamda çalışır; ortamda onaylayıcı tanımlıysa her iş onay bekler.

| Değişken (`yayin` ortamı) | Değer |
|---|---|
| `KEYKEY_PLAY_WIF_PROVIDER` | `projects/<proje numarası>/locations/global/workloadIdentityPools/github/providers/keykey-github` |
| `KEYKEY_PLAY_SERVICE_ACCOUNT` | `keykey-play-yukleme@keykey-516218.iam.gserviceaccount.com` |

Cloud Shell bloğunun son iki satırı hazır komutları yazdırır; kendi bilgisayarında çalıştır:

```sh
gh variable set KEYKEY_PLAY_WIF_PROVIDER --env yayin --repo audrq/KeyKey --body projects/<proje numarası>/locations/global/workloadIdentityPools/github/providers/keykey-github
gh variable set KEYKEY_PLAY_SERVICE_ACCOUNT --env yayin --repo audrq/KeyKey --body keykey-play-yukleme@keykey-516218.iam.gserviceaccount.com
```

Ya da GitHub → repo **Settings → Environments → yayin → Environment variables → Add variable**.

Değişkenlerden biri yoksa:

- `yayin.yml`'in `play` işi uyarı verip yüklemeyi atlar ve yeşil biter; AAB'yi taslak GitHub sürümünden elle yüklersin.
- `play-ilk-yayin`, `play-oran` ve `play-durdur` hata verip durur.

## 4. Kanal ve oran

Kanal ve oran depo değişkeni değil, yayını başlatırken verdiğin girdilerdir. Etiketi gönderdikten sonra yayını elle başlat:

| Girdi | Anlamı | Varsayılan |
|---|---|---|
| `kanallar` | Virgülle ayrılmış Play kanalları: `internal` (iç test), `alpha` (Play'in varsayılan kapalı test kanalının API adı), `production` ya da Play Console'da adı verilmiş özel bir kapalı test kanalının adı (harf, rakam, `-`, `_`). | `alpha` |
| `oran` | Yalnızca `production` için başlangıç oranı (ör. `0.2`). | boş (`0.2`) |

```sh
# Yalnızca kapalı test (varsayılan)
gh workflow run yayin.yml --ref v1.24.0

# İç test ve kapalı test, aynı sürüm tek koşuda
gh workflow run yayin.yml --ref v1.24.0 -f kanallar=internal,alpha

# Üretim: %20 ile başlar
gh workflow run yayin.yml --ref v1.24.0 -f kanallar=production -f oran=0.2
```

GitHub arayüzünden: **Actions → Yayın → Run workflow** → **Use workflow from** listesinden etiketi (`v1.24.0`) seç → girdileri doldur → **Run workflow**. `main` seçilirse zincir sürüm uyuşmazlığıyla durur (`yayin` ortamı da yalnızca etiketlere açıktır).

Kurallar:

- Test kanallarında sürüm herkese (`completed`) açılır; `oran` verilirse uyarıyla yok sayılır.
- `production` her zaman kademeli başlar ([ilk yayın](#ilk-herkese-açık-yayın) dışında) ve listede tek başına olmalıdır (yükleme adımı tek bir durumu bütün kanallara uygular). `oran` boşsa `0.2`; en çok `0.5`: daha büyük bir değer (`1` dahil) uyarıyla `0.5`'e indirilir. Geçersiz değer (`0`, `abc`, `1.5`) zinciri onaydan önce durdurur.
- Özel kapalı test kanalının adını Play Console'da **Test → Kapalı test** altında, kanalın adından oku. API adının büyük küçük harfi birebir aynı olmayabilir; emin değilsen ilk denemede hata mesajına bak ve gerekirse küçük harfle dene.
- Aynı sürüm kodu ikinci koşuda yeniden yüklenemez: tüm kanalları tek koşuda ver (`kanallar=internal,alpha`). Kapalı testteki bir sürümü sonradan üretime almak için Play Console'u kullan: **Üretim → Yeni sürüm → Kitaplıktan ekle** (Play'e daha önce yüklenen AAB'yi seçersin). İlk herkese açık yayın için aşağıdaki iş akışı var.

### İlk herkese açık yayın

Google kademeli dağıtıma yalnızca güncellemelerde izin verir; uygulamanın ilk üretim yayınında oran seçilemez ([Google'ın yardım sayfası](https://support.google.com/googleplay/android-developer/answer/9859348)). Yayın zinciri production'a hep kademeli (`inProgress`) yüklediği için ilk yayında `kanallar=production` kullanılmaz. İlk yayın seçili ülkelerdeki **herkese** açılır. Sıra:

1. Play Console → **Üretim → Ülkeler/bölgeler**: uygulamanın açılacağı ülkeleri seç. İş akışı ülke seçmez.
2. Sürümü test kanallarına yükle: `gh workflow run yayin.yml --ref v1.26.0 -f kanallar=internal,alpha`. Play'den kurup [denetle](test.md#denetim-listesi).
3. Aynı etiketle üretime yükselt: `gh workflow run play-ilk-yayin.yml --ref v1.26.0`. Girdi yok; sürüm kodu etiketteki `pubspec.yaml`'dan okunur.

İş akışı (`play-dagitim.sh ilk-yayin <sürüm kodu>`) alpha'da bu kodu içeren `completed` sürümün adını, sürüm kodlarını ve "Yenilikler" metinlerini alıp production'a `completed` olarak yazar; ülke hedefleme ve oran yazmaz. Production'daki taslaklar (draft) korunur. Alpha'da bu kod yoksa ya da production'da `completed`, `inProgress` veya `halted` bir sürüm varsa hiçbir şey değiştirmeden durur. Google isteği reddederse iletisi günlükte aynen görünür; iş başka bir ayarla kendiliğinden yeniden denemez.

Sonraki güncellemeler yine `kanallar=production` ile %20'den başlar.

### Kademeli dağıtımı yönetmek

Production'daki dağıtımı Play Console'dan (**Üretim → Sürümler → Dağıtımı yönet**) ya da bu iş akışlarıyla yönet. İkisi de `yayin` ortamında çalıştığı için bir `v*` etiketi üzerinde başlatılır: son yayının etiketini ver. İş akışı dosyaları o etikette bulunmalı; yani bu özellikten sonra çıkan sürümlerin etiketlerini kullan.

```sh
# Oranı %50'ye çıkar
gh workflow run play-oran.yml --ref v1.24.0 -f oran=0.5

# Herkese aç (%100)
gh workflow run play-oran.yml --ref v1.24.0 -f oran=1

# Dağıtımı durdur (halted)
gh workflow run play-durdur.yml --ref v1.24.0

# Durdurulmuş dağıtımı yeniden başlat (oranı yeniden ver)
gh workflow run play-oran.yml --ref v1.24.0 -f oran=0.2
```

Üretimde ilk oran çoğunlukla `0.2`'dir; sorun görünmüyorsa oranı artır, görünüyorsa durdur. `play-oran` ve `play-durdur` yalnızca production kanalına bakar.

## 5. Nasıl çalışır

[`yayin.yml`](../../.github/workflows/yayin.yml) elle başlatılır (etiket gönderilmesi tek başına yayın başlatmaz):

1. **Derleme işi** (onaydan önce, anahtarsız): kanal ve oran doğrulanır ([`play-ayarlari.sh`](../scripts/play-ayarlari.sh)). Hatalı girdi, onay beklemeden durdurur. Yayın provası da bunu çalıştırır; provada Play'e hiçbir şey yüklenmez.
2. **İmza işi** (`yayin` ortamı): imzalar ve denetler. Bu işte Play erişimi yoktur.
3. **`play` işi** (zincir bitince, yine `yayin` ortamı): GitHub'dan OIDC belirteci alır, Google STS'ye gösterir ve servis hesabı adına kısa ömürlü bir belirteç edinir; kalıcı anahtar yoktur. Sonra `dist` artifact'indeki imzalı AAB'yi, `mapping.txt`'yi ve `fastlane/metadata/android/{en-US,tr-TR}/changelogs/<derleme numarası>.txt` metinlerini yükler. `KEYKEY_PLAY_WIF_PROVIDER` ya da `KEYKEY_PLAY_SERVICE_ACCOUNT` yoksa iş uyarı verip yüklemeyi atlar, yeşil biter; AAB'yi taslak GitHub sürümünden elle yüklersin. Taslak sürüm `play` işinden bağımsız oluşur.

Başarısız bir yüklemeyi yeniden denerken dikkat: Play'e bir kez kabul edilen derleme numarası (`versionCode`) bir daha yüklenemez. Yükleme hiç kabul edilmediyse (ör. izin hatası) iş akışını yeniden çalıştırmak yeter. Dosya kabul edildi ama kanala atama yarıda kaldıysa Play Console'dan elle tamamla ya da derleme numarasını artırıp yeni sürüm çıkar.

### Yöntem

Yükleme [`r0adkll/upload-google-play`](https://github.com/r0adkll/upload-google-play) action'ıyla yapılır; commit SHA'sına sabitlidir (v1.1.5, `e738b9dd8f2476ea806d921b64aacd24f34515a5`), yani etiket sonradan başka koda taşınamaz. Dependabot (`github-actions`) yeni sürümleri PR olarak önerir.

Girişi [`google-github-actions/auth`](https://github.com/google-github-actions/auth) yapar (v3.1.0, `9f7340860df7cdfaba9f643d21e26ff0024a5e77`, aynı şekilde SHA'ya sabit). `play` işi için `create_credentials_file: true` ile bir `external_account` kimlik dosyası üretir (kalıcı anahtar yok; iş sürdükçe geçerli GitHub OIDC istek belirteci içerir) ve yolunu `serviceAccountJson` girdisine verir. Bunun çalıştığı şöyle doğrulandı: upload action'ı verilen yolu `GOOGLE_APPLICATION_CREDENTIALS` yapar ve `google.auth.GoogleAuth` ile (Application Default Credentials) oturum açar; paketlenmiş `lib/index.js` `google-auth-library` 9.15.1 içerir ve `external_account`, `IdentityPoolClient` ile `service_account_impersonation_url` desteği o pakette vardır. Action yalnızca `serviceAccountJsonPlainText` verildiğinde kendi dosyasını siler; bizim dosyamızı `play` işinin son adımı, iş düşse de siler (`export_environment_variables: false` iken auth'un kendi temizliği çalışmaz).

`play-ilk-yayin`, `play-oran` ve `play-durdur` ise `token_format: access_token` ile `androidpublisher` kapsamlı, 600 saniyelik bir erişim belirteci ister ve onu betiğe `PLAY_ACCESS_TOKEN` olarak verir; betik belirteci yalnızca umask 077'li geçici bir başlık dosyasına yazar. Üç iş akışında da `id-token: write` izni yalnızca ilgili işe verilmiştir.

Fastlane yerine bu action seçildi: fastlane çalışma anında Ruby ve yaklaşık 80 gem kurar, kökte `Gemfile` ve `Gemfile.lock` ister. Action tek dosyadır, SHA ile değişmez, Dependabot güncelliyor. İlk yayın, oran ve durdurma için ayrı bir betik ([`play-dagitim.sh`](../scripts/play-dagitim.sh)) doğrudan Play Developer API'yi çağırır (`curl`, `jq`); ek bağımlılık yoktur.

## 6. Erişimi kesmek

Sızacak kalıcı bir anahtar olmadığı için "anahtarı yenile" adımı yoktur. Şüphelenirsen ya da erişimi kapatmak istersen:

1. Cloud Shell'de sağlayıcıyı kapat (yeniden açmak için aynı komutu `--no-disabled` ile çalıştır):

   ```sh
   gcloud iam workload-identity-pools providers update-oidc keykey-github --location=global --workload-identity-pool=github --disabled
   ```

   Ya da servis hesabındaki `roles/iam.workloadIdentityUser` bağlamasını kaldır. Bu noktadan sonra hiçbir iş yeni belirteç alamaz; zaten alınmış kısa ömürlü belirteçler süreleri dolunca kendiliğinden biter.
2. Play Console → **Kullanıcılar ve izinler**'den servis hesabını kaldır; yeniden davet etmeden Play'e yükleme çalışmaz.
