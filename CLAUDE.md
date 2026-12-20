# KeyKey için Claude Code kuralları

KeyKey, Android için hesapsız, sunucusuz ve açık kaynak bir parola yöneticisi ve 2FA uygulaması (Flutter). Android sürümü yalnızca Google Play'de, Windows sürümü Microsoft Store'da (ve GitHub yayınında kurucu olarak) dağıtılır.

Bu dosya yalnızca kuralları içerir. Durum, plan ve kararların tek kaynağı [`resources/yol-haritasi.md`](resources/yol-haritasi.md), işe başlamadan onu oku. Kripto işlerinde kod [`resources/docs/guvenlik-tasarimi.md`](resources/docs/guvenlik-tasarimi.md) ile çelişemez.

## Çalışma

- Küçük adımlarla ilerle ve commit'leri push'la. Proje sahibi yeni fazlara, sürüm çıkarmaya, taslağı yayınlamaya ve Play yüklemelerine kalıcı izin verdi (2026-12-13: "ben her zaman yayınlamana izin veriyorum"); bunlar için ayrıca onay bekleme. Play üretimi her zaman kademeli başlar (varsayılan %20, ilk adımda en çok %50), %100'e rapordan sonra çıkılır.
- Alt ajan, model ve harici araç seçimi genel kurallara (`~/.claude/CLAUDE.md`) göre yapılır; son incelemenin modeli yol haritasının "Çalışma düzeni" bölümünde. Buradaki kalıcı izinler ana sohbetin yaptığı yayın ve birleştirme içindir, harici araçların izin atlama bayraklarını (`--yolo`, `--dangerously-skip-permissions`) kapsamaz. Commit'i ve push'u ana sohbet yapar.
- Kullanıcıya görünen her değişiklik bir sürümle biter; iş ancak kullanıcıya ulaşınca bitmiş sayılır. Yol: [`resources/docs/yayin.md`](resources/docs/yayin.md).
- Her faz tek dalda yürür: `faz/<numara>-<kısa-ad>`. Biten dallar silinmez.
- Eksik bir araç varsa etrafından dolaşma, kur.
- Issue ve milestone'ları iş ilerledikçe güncel tut.

## Faz sonu temizliği

Bir faz, temizlik yapılıp kullanıcıya raporlanmadan bitmiş sayılmaz; sonraki faza geçilmez.

- Actions: başarısız koşuların nedenine bak, düzeldiyse başarısız, iptal ve atlanmış koşu kayıtlarını sil. Uyarıları gözden geçir.
- Önbellek: birleşmiş PR'ların kayıtlarını sil, `main`'de her anahtar ailesinin yalnızca en yenisini bırak.
- Artifact'leri sil; kalıcı dosyalar yayınlarda durur.
- Açık issue, PR, milestone, taslak yayın ve güvenlik uyarılarına bak.
- Birleşmiş Dependabot dallarını sil (`faz/` ve `bakim/` dalları kalır).
- Yerelde `flutter clean` çalıştır.

## Birleştirme

- `main`'e PR, fazın kodu bitip denenince açılır. Mağaza adımları (Play'in herkese açılması gibi) PR'ı bekletmez; faz issue'su o adımlar bitene kadar açık kalır, PR onu `Closes` ile kapatmaz.
- Kullanıcı PR'ları önceden onayladı: CI ve kontroller yeşilse PR ayrıca sorulmadan birleştirilir. Kullanıcıya verilen raporda hangi PR'ların birleştiği yazılır.
- GitHub'daki "Keep my email addresses private" ayarı proje boyunca açık; birleştirmeden önce yeniden sorma.
- Yalnızca şu komutla birleştir, başarısız olursa düz birleştirmeye dönme: `gh pr merge --merge --author-email 184309740+audrq@users.noreply.github.com`

## Depo düzeni

- Proje kodu olmayan her dosya `resources/` altına girer. Kökte yalnızca orada olmak zorunda olanlar kalır.
- Commit, issue, PR, belge ve kod yorumları Türkçedir. Kod adları İngilizce kalır. `Closes #n` da İngilizce kalmalı.
- Commit biçimi: `<tür>(<alan>): <kısa açıklama>`. Türler yol haritasının "Commit mesajları" bölümünde.

## Telefon ve cihaz testleri

- Telefon gereken bir adımdan önce proje sahibine telefonu bağlamasını ve ekranda ne yapacağını söyle. Bağlıyken her seferinde sorma, ama ne yapacağını tek satırla yaz.
- Kullanıcıya görünen akışlar gerçek kullanıcının yolundan denenir: uygulamayı açıp gerçek bağlantıya ya da düğmeye dokunarak, kullanıcının kuracağı gibi kurarak. `adb install`, `am start` gibi kısa yollar kullanıldıysa raporda yazılır.
- adb yalnızca gözlem (ekran görüntüsü, `uiautomator dump`, `dumpsys`) ve kullanıcının basacağı yere dokunmak için. İzin pencereleri ve kişisel seçimler proje sahibine bırakılır.
- Tek bir ekran görüntüsüne hızlıca bakmak ana sohbette kalabilir; çok sayıda ekran görüntüsünün yorumu ya da görsel karşılaştırma genel kurallardaki görsel satırına göre devredilir.
- Kablosuz deneme: test APK'sı ayrı bir applicationId ile derlenir ve GitHub'da taslak ön yayına (`deneme-<konu>-<n>`) yüklenir. Aynı konudaki küçük düzeltme aynı adlı APK'nın yerine geçer; konu bir sürümle yayınlanınca taslak silinir.
- Emülatör, otomatik doldurma ve derleme tuzakları: [`resources/docs/gelistirme-notlari.md`](resources/docs/gelistirme-notlari.md).

## Kontroller

```sh
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
flutter test integration_test -d <cihaz>
```
