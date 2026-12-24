# Windows'ta kısayolla doldurma (Faz 7)

Durum: onaylandı ve yapıldı (2026-12-07, 1.19.0); plan: [2026-12-07](../planlar/2026-12-07-faz-7-masaustu-doldurma.md). Takip: #36. Yazılınca yeni bir alt ajan kurucunun gözüyle okudu; bulguları işlendi.

## Neden

Proje sahibi bilgisayarda KeyKey'i kullanamıyor: otomatik doldurma yok, kullanıcı adı ve parola her seferinde kopyala-yapıştırla taşınıyor. Bilgisayarda Zen tarayıcısında (Firefox tabanlı) ve tarayıcı dışında Steam, Discord gibi uygulamalarda giriş yapıyor. Aynı gün alınan kararlar:

- Windows'ta dağıtım GitHub'daki kurulum dosyasıyla yürür, Microsoft Store bekletilir. Kurulum dosyasıyla güncelleme bugün elle yapılıyor; bundan sonraki sürümlerin kullanıcıya kendiliğinden ulaşması gerekiyor.
- Yaklaşım A seçildi: önce her pencerede çalışan genel kısayol (bu faz), Zen eklentisi sonra (Faz 8).

## Hedefler

1. Herhangi bir pencerede (Zen, Steam, Discord, başka uygulamalar) giriş kutusundayken bir kısayolla KeyKey'in küçük seçim penceresi açılır; seçilen kaydın kullanıcı adı ve parolası o pencereye yazılır.
2. KeyKey penceresi kapatılınca da kısayol çalışsın diye uygulama bildirim alanında çalışmaya devam edebilir ve Windows açılınca başlayabilir.
3. Kurulum dosyasıyla kurulan KeyKey yeni sürümü kendisi fark eder, indirir ve kurar.

## Hedef olmayanlar

- Tarayıcı eklentisi ve sitenin adresini kesin tanımak (Faz 8).
- Kayıt biçimine Windows uygulaması bağlamak (kayıt sürümü, yedek ve senkron dosyası sürümleri değişmez).
- Kart doldurma, passkey, yeni parola kaydetme önerisi.
- Microsoft Store sürümünün güncelleme ve başlangıç davranışını değiştirmek.
- Android'de herhangi bir değişiklik.

## Olmaması gerekenler

- KeyKey'in kullanıcı seçmeden bir şey yazması. Kısayol her zaman seçim penceresini açar; yazma yalnızca kullanıcının seçtiği kayıtla ve onun Enter'ı ya da tıklamasıyla başlar.
- Yanlış pencereye yazmak. Odak kısayoldan sonra başka bir pencereye geçtiyse hiçbir şey yazılmaz.
- Kasanın kısayol yüzünden kilitsiz kalması ya da kilit kurallarının gevşemesi.
- Doğrulanmamış bir dosyanın güncelleme diye çalıştırılması.

## Yaklaşımlar

| Yaklaşım | Artısı | Eksisi |
|---|---|---|
| **A. Önce genel kısayol, eklenti sonra** (seçilen) | Her pencerede çalışır; mağaza, hesap ya da eklenti gerekmez; en kısa sürede kullanılır. Güncelleme denetimi aynı fazda. | Site pencere başlığından tahmin edilir, kesin bilinmez; bu yüzden seçim penceresi her seferinde açılır. |
| B. Kısayol ve eklenti tek fazda | Sonuç aynı. | Faz iki kat uzar; bilgisayarda doldurma o kadar gecikir. |
| C. Yalnızca eklenti | Site kesin bilinir, tek tıkla doldurur. | Steam, Discord ve öteki uygulamalar dışarıda kalır. |

Proje sahibi A'yı seçti (2026-12-07).

## Kullanıcının gördüğü

### Kısayolla doldurma

1. Zen'de giriş sayfasında ya da Steam'in giriş penceresinde kullanıcı adı kutusuna tıklar.
2. **Ctrl+Shift+L**'ye basar (Ayarlar'dan değiştirilebilir).
3. Kasa kilitliyse önce kilit açılır (Windows Hello ya da ana parola). Sonra KeyKey küçük bir pencere olarak ekranın ortasında, en üstte açılır:

```
┌──────────────────────────────────────────────┐
│ Steam'e doldur                               │
│ steam.exe · "Steam'de oturum aç"             │
│ ┌──────────────────────────────────────────┐ │
│ │ 🔍 Ara                                    │ │
│ └──────────────────────────────────────────┘ │
│  Önerilen                                    │
│  ▸ Steam          furkan                  ↵  │
│  Bütün kayıtlar                              │
│    Discord        furkan@...                 │
│    GitHub         furkan                     │
│ ──────────────────────────────────────────── │
│ ↵ Kullanıcı adı + parola   Alt+U  Alt+P  Alt+K │
└──────────────────────────────────────────────┘
```

4. Enter: KeyKey penceresi çekilir, odak giriş penceresine döner, kullanıcı adı, Tab ve parola yazılır. Enter'a KeyKey basmaz; kullanıcı formu kendisi gönderir.
   - **Alt+U** yalnızca kullanıcı adını, **Alt+P** yalnızca parolayı yazar (kullanıcı adı ve parolayı ayrı sayfalarda isteyen girişler için).
   - **Alt+K** kayda bağlı 2FA kodunu yazar (Steam Guard dahil); kayıtta 2FA yoksa düğme görünmez.
   - Esc ya da pencerenin dışına tıklamak hiçbir şey yazmadan kapatır.

Başlık satırı, KeyKey'in neye göre tahmin ettiğini açıkça gösterir: programın dosya adı ve pencere başlığı. "Önerilen" bir tahmindir; altında küçük harfle "KeyKey siteyi pencere başlığından tahmin eder, adres çubuğuna bak" yazar (tarayıcı hedefinde).

### Ayarlar → Otomatik doldurma (Windows)

Bugün Android'e özgü olan "Otomatik doldurma" bölümü Windows'ta da görünür, içeriği Windows'a göredir:

- **Kısayolla doldurma** (açık/kapalı, varsayılan açık) ve **Kısayol** (Ctrl+Shift+L; değiştirmek için tuş kaydı penceresi). Windows kısayolu kaydedemezse (başka bir program aynı kısayolu kaydetmiş) bu söylenir. Programların kendi içinde kullandığı kısayollar görülemez, KeyKey'inki onları ezer; açıklama "başka bir programın kısayoluyla çakışırsa değiştir" der, çakışmayı yakalayacağını vaat etmez.
- **Kapatınca bildirim alanında çalış** (varsayılan açık). Pencerenin X'i KeyKey'i kapatmaz, bildirim alanına alır; bildirim alanı simgesinin menüsünde "Aç", "Kilitle" ve "Çık" vardır.
- **Windows açılınca başlat** (varsayılan kapalı). Açılınca KeyKey penceresiz, bildirim alanında başlar.
- **Yazma hızı**: hızlı (varsayılan) ve yavaş (karakter arası bekleme; harf kaçıran programlar için).
- Kısa bir açıklama kartı: nasıl kullanılır, tahminin sınırı, yönetici olarak çalışan pencerelere yazılamadığı.

### Güncelleme (yalnızca kurulum dosyasıyla kurulan KeyKey)

- Ayarlar → Hakkında'da **Güncellemeleri denetle** (varsayılan açık) ve "Şimdi denetle" düğmesi.
- Yeni sürüm varsa ana sayfanın üstünde kapatılabilir bir şerit: "KeyKey 1.19.0 çıktı · Yenilikler · Kur". "Yenilikler" GitHub yayın sayfasını tarayıcıda açar.
- "Kur": dosya indirilir ve doğrulanır, kullanıcıya "KeyKey kapanıp yeniden açılacak" denir, onaylanınca kurucu çalışır, KeyKey kapanır, kurulum bitince yeniden açılır. Kasa yerinde kalır, açılınca kilitlidir.

## Nasıl çalışır

**Store (MSIX) sürümü** (kurucunun kararı): kısayolla doldurma, bildirim alanı ve X'in gizlemesi orada da çalışır; paket tam güvenle çalışıyor, `RegisterHotKey`, `SendInput` ve `Shell_NotifyIconW` paket kısıtı taşımaz. "Windows açılınca başlat" ve güncelleme denetimi orada görünmez. Store bekletildiği için MSIX yalnızca derlenir ve paket denetiminden geçer; elle deneme kurulum dosyasıyla yapılır.

### Kısayol ve hedef

- C++ tarafında `RegisterHotKey` ile genel kısayol (`MOD_NOREPEAT`). Kısayol yalnızca ayar açıkken kayıtlıdır; kayıt başarısızsa (başka program tutuyor) Dart'a bildirilir, ayarda gösterilir.
- Kısayol geldiğinde ilk iş hedefi yakalamak: `GetForegroundWindow` (KeyKey'in kendi penceresiyse yok sayılır), o pencerenin süreç kimliği (`GetWindowThreadProcessId`), program yolu (`QueryFullProcessImageNameW`) ve başlığı (`GetWindowTextW`). Hedef, yazma anına kadar C++'ta tutulur; Dart'a dosya adı, başlık ve "tarayıcı mı" bilgisi gider.
- Bilinen tarayıcılar (dosya adıyla): `zen.exe`, `firefox.exe`, `chrome.exe`, `msedge.exe`, `brave.exe`, `opera.exe`, `vivaldi.exe`. Listede olmayanlar uygulama sayılır.

### Seçim penceresi

- Flutter Windows'ta tek pencere var; ayrı bir pencere açılmaz. Ana pencere geçici olarak "hızlı doldurma" kipine girer: önceki boyutu, konumu ve durumu (simge, gizli, ekranı kaplayan) saklanır; pencere küçük (yaklaşık 480×420), ekranın ortasında, en üstte (`HWND_TOPMOST`) gösterilir ve öne getirilir. Dart tarafında kasa yönlendirmesinin üstünde ayrı bir hızlı doldurma ekranı açılır.
- Kipten çıkınca (yazma, Esc, odağın başka bir programa geçmesi) pencere önceki durumuna döner. Windows Hello penceresi ya da KeyKey'in kendi açtığı bir pencere odağı alınca kip kapanmaz (Hello kendi penceresini öne getirir, `biometric_api.cpp`). Dönüşte önceden gizli ya da simge durumundaysa yeniden gizlenir. Bu dönüş "Arka planda kilitlenme" ayarını tetikler; "Hemen" seçiliyse kasa kilitlenir. Kilit kuralları değişmez. Kısayolla yazma sürerken bu kilit yazma bitene kadar (en çok 1 dakika) bekler: C++ yazmadan önce pencereyi gizler, o an gelen kilit yazmayı keserdi.
- **Doldurmadan sonra 2 dakika** (proje sahibinin kararı, 2026-12-07): kısayolla bir doldurma yapıldıktan sonra pencere gizli de olsa kasa 2 dakika açık kalır, sonra kilitlenir. Süre, kilidin kısayolla açıldığı andan (kasa zaten açıksa ilk kısayol doldurmasından) başlar; aradaki doldurmalar onu uzatmaz. Süre bitince sonraki kısayol yine Windows Hello ister. Böylece iki sayfalı girişler ve art arda doldurmalar tek Windows Hello onayıyla geçer. Süre "Arka planda kilitlenme" ayarındaki gibi iki saatle (duvar saati ve `GetTickCount64`) denetlenir. Bu süre yalnızca kısayolun açtığı ya da kullandığı kasaya uygulanır; KeyKey penceresini kullanıcı kendisi açıp gizlerse bugünkü ayar geçerlidir. Win+L, ekranın kapanması ve uyku her durumda hemen kilitler. Bedeli: o 2 dakikada bilgisayarın başına geçen biri kısayolla doldurabilir (ana pencereyi açmak ise bugünkü ayara bağlı kalır: bu sürede ana pencere bildirim alanından ya da ikinci açılışla gösterilirse ve ayar "Hemen" ise kasa önce kilitlenir, kilit ekranı gelir). Güvenlik tasarımına Otomatik kilit bölümünde istisna olarak girer.
- Kasa kilitliyse hızlı doldurma kipi önce kilit ekranını gösterir (aynı küçük pencerede); kilit açılınca seçim gelir. Kilit açma, oturum kilidi, uyku gibi bütün kurallar bugünküyle aynı.
- Ana pencerede açık bir form ya da ekran varsa kip onu bozmaz: kip kapanınca kullanıcı bıraktığı yere döner.

### Öneri (tahmin)

Kayıt biçimi değişmediği için Windows uygulaması kayda bağlanmaz; öneri sıralaması:

1. **Bu hedefte son seçilen kayıt.** Cihaza özel, kasa anahtarıyla şifreli bir eşleme: anahtar uygulamada program dosya adı, tarayıcıda program adı ve başlığın site kısmı (başlığın son " — Zen Browser" gibi tarayıcı eki atılır). Senkronlanmaz, yedeğe girmez; en çok 200 girdi, en eski düşer. Kayıt silinirse girdisi düşer.
2. **Adla ya da adresle uyuşan kayıtlar.** Hedefin sözcükleri (uygulamada dosya adı ve başlık, tarayıcıda başlık) kaydın adıyla ve adreslerindeki kayıt edilebilir alan adının ilk etiketiyle (`store.steampowered.com` → `steampowered`; gömülü Public Suffix List ile) karşılaştırılır; Türkçe büyük-küçük harf kuralları ve sözcük sınırı Faz 6'daki yardımcılarla.
3. Geri kalan bütün kayıtlar ada göre; arama hepsinde.

Öneriler yalnızca sıralamadır, hiçbiri kendiliğinden yazılmaz. Tarayıcı hedefinde başlığı site belirler: sahte bir site başlığına "GitHub" yazabilir. Bu bugünkü kopyala-yapıştırla aynı risktir; uyarı satırı bunu söyler ve kesin eşleşme Faz 8'in eklentisiyle gelir. Güvenlik tasarımına bilinen sınır olarak girer.

### Yazma

- Seçimden sonra Dart, yazılacak metinleri (kullanıcı adı, parola ya da 2FA kodu) ve sırayı C++'a verir. C++:
  1. Hedefin yetki düzeyine bakar: `OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION)` ile hedefin belirtecindeki bütünlük düzeyi KeyKey'inkinden yüksekse (yönetici olarak çalışan pencere) yazmaz, "Bu pencere yönetici olarak çalışıyor, KeyKey yazamıyor" döner. `SendInput`'un dönüş değeri bu engeli (UIPI) göstermediği için önceden bakılır.
  2. Kısayolun ve seçimin tuşları (Ctrl, Shift, Alt) bırakılana kadar en çok 2 saniye bekler (`GetAsyncKeyState`); bırakılmazsa yazmaz. Bu bekleme odak değişmeden yapılır: tek başına bir Alt bırakması hedef pencereye ulaşırsa Zen ve birçok Win32 programı menü çubuğunu açar, yazılan metin menüye gider.
  3. KeyKey penceresini kip öncesi durumuna döndürür, hedef pencereyi öne getirir (`SetForegroundWindow`; Windows izin vermezse `AttachThreadInput` ile).
  4. Hedefin hâlâ öndeki pencere olduğunu ve süreç kimliğinin değişmediğini denetler; değilse yazmaz ve Dart'a "pencere değişti" döner.
     - Ardından kısayol anında hedefte odaklı olan öğeyi (UI Automation, `GetFocusedElement`; KeyKey öne gelmeden, en çok 250 ms, öğe hedefin sürecinden olmalı) yeniden odaklar. Discord ve Steam gibi bazı uygulamalar pencere odağı gidince kutuyu bırakır ve geri gelince kendiliğinden almaz; seçim penceresi araya girdiği için yazılanlar boşa giderdi (2026-12-07, proje sahibinin denemesi). Öğe bir yazı kutusuysa ortasına bir kez tıklanır ve fare eski yerine döner: Steam sayfayı ekran dışında çizdiği için UI Automation'ın odak vermesi klavyeye ulaşmaz. Tıklamadan önce noktanın hedef pencerenin içinde olduğu ve üstünde başka pencere olmadığı denetlenir; birincil düğmesi sağda olan farede sağ düğme kullanılır. Başka öğelere tıklanmaz, UI Automation ile odak verilir ve odağın geçmesi en çok 400 ms beklenir. Chromium erişilebilirlik ağacını ilk sorguda kurduğu için pano ya da sayfa dönerse kısa aralıklarla yeniden sorulur. Öğenin değeri okunmaz; pencere, pano ya da sayfanın kendisi tutulmaz. Bilinen sınır: kutuda yazı varsa tıklama imleci kutunun ortasına koyabilir.
  5. `SendInput` ile karakter karakter `KEYEVENTF_UNICODE` (klavye düzeninden bağımsız; Türkçe karakterler doğru gider), kullanıcı adı ile parola arasında `VK_TAB`. Her karakterden önce ön pencere yeniden denetlenir; değiştiyse yazma durur. "Yavaş" hızda karakter arası 20 ms.
  6. `SendInput`'un gönderdiği olay sayısı beklenenden azsa (başka bir program girdiyi engelledi) yazma durur ve hata döner.
- Metinler C++'ta yazıldıktan hemen sonra `SecureZeroMemory` ile silinir; Dart tarafı bugünkü pano yolu kadar temizler (Pigeon'un ara kopyaları hariç; pano bölümündeki sınırla aynı).
- Pano kullanılmaz.

### Kademeli giriş: Enter neyi yazar (2026-12-07)

Neden: Google ve Microsoft gibi siteler önce e-postayı, "İleri"den sonra parolayı ister. Enter her zaman "kullanıcı adı, Tab, parola" yazsaydı ilk sayfada parola Tab'ın vardığı öğeye yazılırdı; o öğe görünür bir yazı kutusuysa parola ekranda açık kalırdı. İkinci sayfada da kullanıcı adı parola kutusuna yazılırdı. Proje sahibinin onayı, 2026-12-07.

- Kısayol anında C++ odaklı kutuya bakar (UI Automation, içerik okunmaz) ve `QuickFillTargetInfo.field`'ı verir:
  - `password`: odaklı kutu parola kutusu (`IsPassword`). Enter yalnızca parolayı yazar.
  - `usernameOnly`: odaklı düz kutunun formunda (sayfaya ya da pencereye kadar) görünür parola kutusu yok (`IsPassword` ve `IsOffscreen` değil; gizli parola kutuları sayılmaz). Enter yalnızca kullanıcı adını yazar.
  - `usernameAndPassword`: düz kutu ve yakınında görünür parola kutusu. Enter kullanıcı adı, Tab, parola.
  - `unknown`: kutu yazı kutusu değil, görünmüyor ya da arama zaman aşımına uğradı. Enter bugünkü gibi ikisini yazar.
- Seçim penceresindeki Enter düğmesinin yazısı buna göre değişir ("Parola ↵", "Kullanıcı adı ↵"). Alt+U ve Alt+P etkilenmez.
- İkinci basışta (yukarıda) kutunun türü ikinci basış anındaki kutuya göre belirlenir.

### Kutuyu göremeyince: ikinci basış (2026-12-07)

Neden: KeyKey'in seçim penceresi öne gelince hedef odağı kaybeder. Klasik programlar ve tarayıcılar odağı kendileri geri verir; Discord ve Steam gibileri vermez, onlarda kutu yeniden odaklanır (yukarıda 4. adım). Ama odaklı kutuyu UI Automation'a hiç göstermeyen uygulamalar da var: Java, oyunların kendi ekranları, uzak masaüstü. Orada KeyKey körlemesine yazar ve yazı boşa gidebilir, fark da edilmez. Denenmemiş onlarca uygulama için genel kural (proje sahibinin onayı, 2026-12-07):

- Kısayol anında C++ odaklı öğeye bakar ve `QuickFillTargetInfo.focusKnown`'u Dart'a verir. **Biliniyor:** öğe bir yazı kutusu ya da pano, pencere ve sayfa dışında belirli bir öğe; ya da Chromium (`FrameworkId` "Chrome") ve Firefox ("Gecko") dışındaki bir programın kendi belge alanı (Not Defteri, Word; bunlar odağı kendileri geri verir). **Bilinmiyor:** yalnızca pano ya da pencere, Chromium/Firefox sayfasının kendisi (sayfada kutu odaklı değil) ya da UI Automation yanıt vermedi.
- Biliniyorsa her şey bugünkü gibi.
- Bilinmiyorsa seçim penceresi her zamanki gibi açılır; kayıt seçilince KeyKey yazmaz, pencerede "Giriş kutusuna tıkla, sonra {kısayol}'a yeniden bas" yazar. Bekleyen seçim (kayıt, eylem, varsa 2FA kodu) en çok **1 dakika** Dart belleğinde durur.
- Kullanıcı hedefe tıklayınca KeyKey'in penceresi kapanır, bekleyen seçim kalır.
- Bekleyen seçim varken kısayol: hedefin program adı aynıysa (tarayıcıda program adı ve site başlığı, son seçim anahtarıyla aynı) seçim penceresi açılmadan doğrudan yazılır ve bekleyen seçim silinir. Program farklıysa bekleyen seçim atılır ve o hedef için seçim penceresi her zamanki gibi açılır: parola başka bir programa asla yazılmaz.
- Esc, kilit ve sürenin dolması bekleyen seçimi siler.
- Yaklaşımlar: (A) seçim penceresi öne gelmeden klavyeyi düşük düzeyli kancayla dinlemek; KeyKey'i tuş kaydedici gibi yapar, antivirüs ve Türkçe giriş sorunları, reddedildi. (B) bu yol, seçildi. (C) her zaman ikinci basış; çalışan uygulamalarda da bir adım ekler, reddedildi.
- Kalan sınır: sahte tuş vuruşunu hiç kabul etmeyen programlar (yönetici penceresi dışında, hileye karşı korumalı bazı oyunlar) yine yazılamaz; KeyKey bunu fark edemez.

### Bildirim alanı ve başlangıç

- `Shell_NotifyIconW` ile simge; menü "Aç", "Kilitle", "Çık". X tuşu ayar açıksa pencereyi gizler (`WM_CLOSE` yakalanır); ayar kapalıysa bugünkü gibi kapatır. Simge eklenemediyse X uygulamayı kapatır; görünmeyen ve ulaşılamayan bir KeyKey kalmaz (1.26.0). Yalnızca kullanıcının X'i ve Alt+F4 gizler: oturum kapatma ve bilgisayarın kapanması (`WM_QUERYENDSESSION`, `WM_ENDSESSION`), Restart Manager, menüdeki "Çık" ve güncellemenin kendi çıkışı süreci gerçekten bitirir. Gizlenmek, simge durumuna küçültmek gibi "Arka planda kilitlenme" ayarını uygular.
- "Windows açılınca başlat": `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` altına `"<kurulum yolu>\keykey.exe" --background`. `--background` ile açılan KeyKey penceresini göstermez, bildirim alanında kilitli bekler. Kaldırıcı bu değeri siler. Store sürümünde bu ayar görünmez (paketli uygulama `Run` anahtarını kullanamaz; ileride `StartupTask` gerekir).
- Tek örnek kuralı aynı: ikinci açılış var olan pencereyi gösterir. Gizli pencere de bulunmalı (`FindWindowW` gizli pencereyi bulur; `ShowWindow(SW_SHOW)` yeterli).

### Güncelleme

- Yalnızca paketsiz kurulumda (`GetCurrentPackageFullName` `APPMODEL_ERROR_NO_PACKAGE` döner). Store sürümünde bölüm görünmez.
- Denetim: açılışta (kasa açık olsun olmasın, 1 dakika gecikmeyle) ve sonra 24 saatte bir, `GET https://api.github.com/repos/audrq/KeyKey/releases/latest` (kimliksiz, `User-Agent: KeyKey`). Taslak ve ön sürümler bu uçtan gelmez. Etiket `vX.Y.Z` biçiminde değilse ya da sürüm bugünkünden büyük değilse bir şey yapılmaz. Son denetim zamanı ve "bu sürümü gösterme" seçimi düz ayar dosyasında (gizli değil).
- İndirme: `KeyKey-<sürüm>-windows-x64-kurulum.exe` adlı varlık, yalnızca `https://github.com/audrq/KeyKey/releases/download/` ile başlayan adresten (yönlendirmeler GitHub'ın kendi alan adlarında). Boyut sınırı 100 MB. Dosya `%TEMP%\KeyKey-guncelleme\` altına.
- Doğrulama: GitHub API'nin varlık için verdiği `digest` (`sha256:<özet>`) ile indirilenin SHA-256'sı aynı olmalı; `digest` yoksa ya da tutmuyorsa dosya silinir, kurulmaz. Bu, yarım ya da bozuk indirmeye ve yanlış dosyaya karşıdır; GitHub hesabının ele geçirilmesine karşı değildir (kurucu imzasız; bilinen sınır 17 ile aynı). Ek olarak dosyanın Inno kurucusu olduğu (`MZ` başlığı) denetlenir.
- Kurulum: kurucunun `AppMutex` denetimi KeyKey'i açık bulursa sessiz kurulum iptal olur ya da bir kutu çıkar. Bu yüzden sıra şöyle: KeyKey kasayı kilitler, tek örnek kilidini (mutex) bırakır, kurucuyu `/SILENT /SUPPRESSMSGBOXES /NORESTART /relaunch` ile başlatır ve hemen çıkar; kurucunun `InitializeSetup`'ı KeyKey'in çıkmasını birkaç saniye bekler. Sessiz kipin bu sırayla gerçekten geçtiği planda denenerek kesinleşir. Inno'nun `[Run]` bölümüne, `/relaunch` verildiyse sessiz kurulumda da KeyKey'i açan bir satır eklenir; yeniden açmayı bu satır yapar (`/RESTARTAPPLICATIONS` yalnızca Restart Manager'ın kapattığı programları açar, burada işe yaramaz). Eski sürümlerde güncelleme denetimi olmadığından bu fazın sürümüne geçiş bugünkü gibi elle yapılır; sonraki güncellemeler uygulamanın içinden gelir. 1.22.0'dan itibaren `AppMutex` yok: elle çalıştırılan kurucu açık KeyKey'i kendisi kapatır ([windows.md](windows.md), "Elle güncelleme"); sessiz kurulumun beklemesi aynı kaldı.
- Ağ: GitHub'a giden bu istek kullanıcının IP adresini ve KeyKey sürümünü GitHub'a gösterir; gizlilik bildirimi bunu söyler ve ayar kapatılabilir. İstek kasadan hiçbir veri taşımaz.

## Etkilenen yerler

- `pigeons/platform_api.dart`: yeni `QuickFillApi` (HostApi: kısayolu kaydet/kaldır, hızlı kipi kapat, yaz, bildirim alanı ve başlangıç ayarları, paket durumu) ve `QuickFillEventsApi` (FlutterApi: kısayol geldi + hedef bilgisi, bildirim alanı menüsü seçimleri).
- `windows/runner/`: yeni `quick_fill_api.cpp` (kısayol, hedef, yazma), `tray.cpp` (bildirim alanı), `flutter_window.cpp` (`WM_HOTKEY`, `WM_CLOSE`, hızlı kip boyutu), `main.cpp` (`--background`).
- `lib/features/autofill/`: masaüstü hızlı doldurma ekranı, öneri sıralayıcı (saf Dart, testli), son seçim deposu; ayarlar bölümünün Windows hâli.
- `lib/core/platform/platform_capabilities.dart`: Windows'ta "kısayolla doldurma" ve "güncelleme denetimi" yetenekleri.
- `lib/core/network/`: GitHub yayın istemcisi, indirme ve doğrulama.
- `windows/packaging/keykey.iss`: `[Run]` satırı, kaldırırken `Run` değerinin silinmesi.
- `resources/scripts/surum-notu.sh`: yayın notundaki "Microsoft Store kendiliğinden güncellenir" satırı (Store bekletildiği için).
- Belgeler: güvenlik tasarımı (Windows, yeni "Kısayolla doldurma" ve "Güncelleme" bölümleri, bilinen sınırlar), `windows.md`, kılavuz, gizlilik bildirimi (GitHub isteği), değişiklik günlüğü, Play değil yalnızca GitHub yayın notu.

## Testler

- Birim: öneri sıralayıcı (son seçim, ad, alan adı etiketi, tarayıcı eki atma, Türkçe harfler), son seçim deposunun sınırı ve silinen kayıt, sürüm karşılaştırma, yayın yanıtının ayrıştırılması (eksik `digest`, yabancı adres, ön sürüm etiketi), özet denetimi.
- Widget: hızlı doldurma ekranı (Enter, Alt+U/P/K, Esc, arama, kilitli kasada kilit ekranı), Windows ayarlar bölümü, güncelleme şeridi.
- Platform: Android görünümünü sabitleyen testler değişmeden geçer; Windows'ta yeni bölümler görünür.
- Entegrasyon (Windows, CI): hızlı kipin açılıp kapanınca pencereyi önceki durumuna döndürmesi; yazma köprüsü bir deneme penceresine (Notepad yerine kendi küçük Win32 test penceresi) yazıp metni okuyarak.
- Elle (proje sahibinin bilgisayarı): Zen'de bir site, Steam ve Discord girişleri; yönetici penceresi uyarısı; bildirim alanı ve başlangıç; bir sonraki sürümle güncelleme.

## Kurucuya kalanlar

- Seçim penceresinin tam ölçüleri ve görünümü (bugünkü görsel dil ve Windows görünümü belgesine uyarak).
- Kısayol kaydı penceresinin ayrıntısı ve reddedilecek kısayollar (tek tuş, Alt+F4 gibi sistem kısayolları).
- Başlıktaki tarayıcı eklerinin listesi.
- C++ ve Dart arasındaki çağrıların tam imzaları.
