# Veri güvenliği formu

Play Console → Politika ve programlar → Uygulama içeriği → **Veri güvenliği**. Form, mağaza sayfasındaki "Veri güvenliği" bölümünü oluşturur ve [gizlilik bildirimiyle](https://audrq.github.io/KeyKey/gizlilik/) çelişemez. Uygulama yeni bir ağ özelliği kazanırsa bu belge ve form yeniden gözden geçirilir.

## Cevaplar

| Soru | Cevap |
|---|---|
| Uygulamanız, zorunlu kullanıcı veri türlerinden herhangi birini topluyor ya da paylaşıyor mu? | **Hayır** |
| Uygulamanızın topladığı bütün kullanıcı verileri aktarım sırasında şifreleniyor mu? | Soru "Hayır" cevabında sorulmaz. İleride bir veri türü beyan edilirse **Evet**: bütün bağlantılar HTTPS (`lib/core/network/secure_url.dart`). |
| Kullanıcılar verilerinin silinmesini isteyebiliyor mu? | Soru "Hayır" cevabında sorulmaz. Hesap olmadığı için hesap silme bağlantısı da gerekmez. |

"Hayır" cevabı mağaza sayfasında "Veri toplanmıyor" ve "Üçüncü taraflarla veri paylaşılmıyor" olarak görünür.

## Gerekçe

Play'in tanımında cihazdan çıkan veri "toplanmış" sayılır. Şu iki durum toplama sayılmaz ([Play Console yardımı](https://support.google.com/googleplay/android-developer/answer/10787469)):

- uçtan uca şifreli olup gönderen ve alıcıdan başka kimsenin, geliştiricinin de okuyamadığı veri,
- yalnızca bellekte, isteği karşılayacak kadar işlenip saklanmayan veri.

Kullanıcının kendi başlattığı aktarım ise "paylaşım" sayılmaz; toplama için ayrı bir istisna değildir. KeyKey'de cihazdan çıkan her şey yukarıdaki iki durumdan birine giriyor ya da Play'in veri türlerinden hiçbirini taşımıyor:

| Özellik | Ne gider, nereye | Neden beyan dışı |
|---|---|---|
| Senkron (kullanıcı açarsa) | Kasanın ana parolayla şifrelenmiş kopyası, kullanıcının girdiği WebDAV sunucusuna | Uçtan uca şifreli: anahtar yalnızca kullanıcının telefonlarında. Sunucuyu kullanıcı seçer, bizim sunucumuz yoktur. |
| Google Drive senkronu (kullanıcı açarsa, 1.14.0) | Aynı şifreli kopya, kullanıcının seçtiği Google hesabının Drive'ındaki gizli uygulama klasörüne (`drive.appdata`); izin her seferinde Google Play hizmetlerinden | Uçtan uca şifreli. Kullanıcının kendi hesabına, kendi başlattığı aktarım; bize hiçbir şey gelmez. Hesabın e-postası Drive'dan yalnızca iznin doğru hesaba ait olduğunu denetlemek için okunur ve telefonda, kasanın içinde şifreli kalır. |
| Sızıntı kontrolü (kullanıcı dokununca) | Parolanın SHA-1 özetinin ilk 5 onaltılık karakteri, Have I Been Pwned'a | Parola ve tam özet gitmez; aynı önek yüzlerce parolada ortaktır (k-anonimlik), kişiye ya da parolaya bağlanamaz; Play'in veri türlerinden birini taşımaz. Hizmet o önekle başlayan özetlerin listesini döndürür, karşılaştırma telefonda yapılır. |
| Site doğrulama (kullanıcı açarsa) | Bir alan adına `/.well-known/assetlinks.json` isteği | Kasadan ve kullanıcıdan hiçbir veri gitmez; herkese açık bir dosya okunur. |

Uygulamada analitik, reklam, hata raporu ya da üçüncü taraf SDK'sı yoktur. Bunu [bağımlılıklar](../docs/bagimliliklar.md) listesi ve ağ kodunun beş dosyada kaldığını denetleyen test gösterir. Android'in bulut yedeği kapalıdır (`android:allowBackup="false"`).

## İleride

"Hayır" cevabında formun "Güvenlik uygulamaları" kısmı sorulmaz. Bir gün bir veri türü beyan edilirse orada yalnızca doğru olan seçilir: aktarımda şifreleme doğru (yalnızca HTTPS); bağımsız güvenlik incelemesi işaretlenmez, KeyKey bağımsız bir denetimden geçmedi. Faz 2'deki Google Drive senkronu da uçtan uca şifreli dosya gönderdiği için cevabı değiştirmemeli; o fazın sonunda bu belge yeniden gözden geçirilir.
