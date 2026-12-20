# Faz 9: Tarayıcıda şifre kaydetme, uygulama planı

> Uygulama: satır içi (benim), son inceleme taze bir alt ajanla. Adımlar `- [ ]` ile izlenir.

**Amaç:** Zen'de gönderilen giriş, kayıt ve şifre değiştirme formlarından sonra sayfanın sağ üstünde KeyKey'in kaydetme şeridi; ayrıca eklentinin kendini güncellemesi.

**Mimari:** İçerik betiği gönderimi yakalar (`fields.js` saf işlevleri + `content.js` olayları) → arka plan sekme başına bekleyen bir öneri tutar ve KeyKey'e `offer` sorar → KeyKey (`BrowserSaveOffers`, `BrowserBridge`'in yanında) kasayla karşılaştırıp `token` verir → arka plan sekmenin en üst çerçevesinde `save.html` şeridini açtırır → şeritteki tıklama `offerAction` olarak KeyKey'e gider, KeyKey kaydeder.

**Teknoloji:** Flutter/Dart (Riverpod), Firefox WebExtensions (Manifest V3), `node --test`, GitHub Actions.

**Tasarım:** [`docs/sifre-kaydetme.md`](../docs/sifre-kaydetme.md). Faz 8'in yapısı: [`docs/tarayici-eklentisi.md`](../docs/tarayici-eklentisi.md).

## Genel kısıtlar

- Sürüm `1.23.0+34`; `extension/manifest.json` sürümü aynı.
- Mesajlarda `v: 1`. Yeni mesajlar yalnızca `offer` (yanıt `offerState`), `offerAction` (yanıt `offerResult`), `offerDone`.
- `offerState`: `state` (`skip`, `new`, `update`, `locked`), `token`, `site` (kayıtlı alan adı), `name` (yalnızca `update`'te kaydın adı). `offerResult.result`: `saved`, `updated`, `same`, `failed`, `cancelled`.
- `offerAction.action`: `save`, `edit`, `dismiss`, `never`.
- Öneri ve token ömrü 2 dakika (`BrowserBridge.tokenLifetime`). Kademeli girişte kullanıcı adı en çok 5 dakika tutulur.
- Şerit yalnızca `https` kökenlerde ve `http://localhost`'ta (`WebOrigin.isSecure`).
- Şeritte şifre hiç görünmez; şifre eklentide token gelene kadar, KeyKey'de token düşene kadar durur.
- Kayıt her zaman `sender.url`'nin kökenine bağlanır; `update` yalnızca o kökenle eşleşen ve kullanıcı adı aynı olan kayda.
- `offerAction` yalnızca `link.api.isForeground(connection)` doğruysa işlenir (Faz 8'in `fill` denetimi).
- Sorulmayacak siteler kayıtlı alan adı olarak, DPAPI ile (`DesktopApi.protectForUser`) ayrı bir dosyada.
- Eklentiye yeni izin eklenmez (yalnızca `nativeMessaging`).
- `update_url`: `https://github.com/audrq/KeyKey/releases/latest/download/updates.json`.
- Metinler Türkçe ve İngilizce (`_locales`, `app_tr.arb`, `app_en.arb`).

## İnceleme odağı

1. Yanlış şifreyle gönderilen giriş: şerit çıkar (hedef dışı değil), ama kasadaki doğru şifreyle aynı kullanıcı adındaki kayıt `update` olur; "Güncelle"ye basılmadıkça hiçbir şey değişmez. Test: Görev 5, `update yalnızca tıklamayla`.
2. KeyKey'in kendi doldurduğu şifreyle giriş: şerit çıkmaz. Test: Görev 5, `aynı şifre skip`.
3. Aynı form için çift tetik (tıklama + submit): tek öneri. Test: Görev 2, `1 saniyede ikinci tetik sayılmaz`.
4. Şerit açıkken sekme başka siteye gider ve geri gelir: şerit o sitenin sayfasında çıkmaz, iki geçişte öneri düşer. Test: Görev 3, `iki farklı alan adı geçişinde düşer`.
5. Kasa şerit açıkken kilitlenir: `save` Hello sorar, kilit açılınca yeniden değerlendirir; eşleşmiyorsa yine `new`. Test: Görev 5, `kilitliyken save Hello sonra kaydeder`.

---

### Görev 1: Hangi şifre? (`fields.js`)

**Dosyalar:**
- Değiştir: `extension/fields.js` (yeni dışa açık işlevler `api`'ye eklenir)
- Test: `extension/test/fields.test.js`

**Arayüzler:**
- Üretir: `KeyKeyFields.submission(trigger, doc, view) → { username: string, password: string, kind: 'login'|'signup'|'change' } | null`; `KeyKeyFields.isSubmitLike(el) → boolean`.

- [ ] **Adım 1: Başarısız testler**

```js
test('tek parola: giriş', ...)            // user+pass → {username:'furkan', password:'p1', kind:'login'}
test('iki aynı parola: kayıt', ...)        // kind:'signup', password:'p1'
test('new-password kutusu öncelikli', ...) // autocomplete=new-password olan alınır
test('üç kutu, ikisi aynı: değiştirme', ...) // kind:'change', password = tekrarlanan
test('iki farklı parola, tekrar yok: null', ...)
test('boş ya da gizli parola: null', ...)
test('kullanıcı adı kutusu yoksa username boş', ...)
test('isSubmitLike: button[type=submit], input[type=submit], formdaki tipsiz button; type=button ve reset değil', ...)
```

- [ ] **Adım 2:** `node --test extension/test/fields.test.js` → yeni testler FAIL.
- [ ] **Adım 3:** `submission` ve `isSubmitLike`'ı yaz. Kapsam: tetiğin formu, yoksa belge; `isVisible` olan, değeri boş olmayan parola kutuları; kullanıcı adı `usernameBefore(ilk parola)`.
- [ ] **Adım 4:** test PASS.
- [ ] **Adım 5:** commit `özellik(eklenti): gönderilen formdan kaydedilecek şifre`.

### Görev 2: Gönderimi yakalamak (`content.js`)

**Dosyalar:**
- Değiştir: `extension/content.js`
- Test: `extension/test/capture.test.js` (yeni; `fake_dom.js` ile `content.js` yüklenir, `browser.runtime.sendMessage` taklit edilir)

**Arayüzler:**
- Tüketir: `submission`, `isSubmitLike` (Görev 1).
- Üretir: arka plana `{ kind: 'captured', username, password }`; en üst çerçevede `{ kind: 'pageReady' }` (yüklenince bir kez).

- [ ] **Adım 1: Başarısız testler:** `submit olayı captured gönderir`, `gerçek olmayan tıklama sayılmaz`, `parola kutusunda Enter captured gönderir`, `1 saniyede ikinci tetik sayılmaz`, `parola yoksa gönderilmez`, `en üst çerçeve pageReady gönderir, alt çerçeve göndermez`.
- [ ] **Adım 2:** FAIL.
- [ ] **Adım 3:** Yakalama evresinde `submit`, `click` (`isTrusted` ve `isSubmitLike` ya da formunda parola olan düğme), `keydown` Enter (`isTrusted`, odak parola kutusu). Aynı form (formsuzsa belge) için son tetik zamanı tutulur, 1000 ms içinde ikincisi atlanır.
- [ ] **Adım 4:** PASS.
- [ ] **Adım 5:** commit `özellik(eklenti): form gönderimini yakalama`.

### Görev 3: Arka planda bekleyen öneri (`background.js`)

**Dosyalar:**
- Değiştir: `extension/background.js`
- Test: `extension/test/offers.test.js` (yeni; bekleyen öneri mantığı `extension/offers.js`'e ayrılır, `background.js` onu `background.scripts`'te önce yükler)
- Değiştir: `extension/manifest.json` (`"scripts": ["offers.js", "background.js"]`)

**Arayüzler:**
- Tüketir: `captured`, `pageReady` (Görev 2); KeyKey'in `offerState` yanıtı (Görev 5).
- Üretir: `KeyKeyOffers` (`offers.js`): `capture(tabId, origin, data, now)`, `rememberUsername(tabId, origin, username, now)`, `siteChanged(tabId, origin) → 'keep'|'drop'`, `expire(now) → token[]`. KeyKey'e `{type:'offer', origin, tabId, username, password}` (`request` ile), `{type:'offerAction', token, action}`, `{type:'offerDone', token}`. Şerit çerçevesine `{ kind: 'showBar', session, host, username, state, name }`.

- [ ] **Adım 1: Başarısız testler (`offers.js`):** `sekme başına tek öneri, yenisi eskisinin yerine geçer (eskisi offerDone)`, `kullanıcı adsız parola, 5 dakika içindeki aynı köken kullanıcı adını alır`, `5 dakikadan eski kullanıcı adı alınmaz`, `iki farklı alan adı geçişinde düşer`, `2 dakikada düşer`, `http köken atlanır, localhost atlanmaz`.
- [ ] **Adım 2:** FAIL.
- [ ] **Adım 3:** `offers.js` yaz; `background.js`'te `captured` → `offer` isteği; `skip` ya da `null` (KeyKey kapalı) ise biter; değilse token saklanır, şifre nesneden silinir. Gösterim: 1500 ms sonra en üst çerçevenin içerik betiğine (`frameId: 0`) `{ kind: 'openBar', session }` gönderilir (kabı açar, Görev 4); ulaşmazsa ilk `pageReady`'de. Kap açılınca arka plan şerit çerçevesine `showBar` gönderir. Alan adı geçişleri `offerState.site` (KeyKey'in verdiği kayıtlı alan adı) ile `pageReady`'nin kökeni karşılaştırılarak sayılır; arka plan alan adını kendisi hesaplamaz.
- [ ] **Adım 4:** PASS.
- [ ] **Adım 5:** commit `özellik(eklenti): kaydetme önerisinin sekmedeki ömrü`.

### Görev 4: Şerit (`save.html`, `save.js`, `save.css`, `content.js`)

**Dosyalar:**
- Oluştur: `extension/save.html`, `extension/save.js`, `extension/save.css`
- Değiştir: `extension/content.js` (şerit kabı: Faz 8 listesinin `pin`/popover/kapalı gölge kök yapısı; yer `top: 12px; right: 12px`, genişlik 360 px), `extension/background.js` (`fromSavePage`: yalnızca içerik betiğinin açtığı çerçeveden, `listFrameId` gibi `barFrameId`), `extension/manifest.json` (`web_accessible_resources`'a `save.html`), `extension/_locales/{tr,en}/messages.json`
- Test: `extension/test/save.test.js`

**Arayüzler:**
- Tüketir: `showBar` (Görev 3), `frameIsClear`, `CLICK_GUARD_MS`.
- Üretir: şeritten arka plana `{ kind: 'barAction', session, action }`; arka plandan şeride `{ kind: 'barResult', session, result }`.

- [ ] **Adım 1: Başarısız testler:** `new: başlık "<site> için şifre kaydedilsin mi?", düğmeler Kaydet/Şimdi değil/Bu sitede sorma/Düzenle`, `update: başlık "<ad> kaydının şifresi güncellensin mi?", ilk düğme Güncelle`, `şifre DOM'da yok`, `saved: "Kaydedildi" ve 2 saniyede kapanma isteği`, `same: "Zaten kayıtlı"`, `failed: "Kaydedilemedi"`.
- [ ] **Adım 2:** FAIL.
- [ ] **Adım 3:** Şeridi yaz (Faz 4'ün renkleri, `prefers-color-scheme` ile açık/koyu; `suggest.css`'in değişkenleri). `barAction` arka planda `clickCounts` benzeri `barVisible` denetiminden geçer; geçmezse yok sayılır. `dismiss`/✕/2 dakika → `offerDone`.
- [ ] **Adım 4:** PASS; `npx web-ext lint` (`resources/scripts/eklenti`) uyarısız.
- [ ] **Adım 5:** commit `özellik(eklenti): kaydetme şeridi`.

### Görev 5: KeyKey'in kararı (`BrowserSaveOffers`)

**Dosyalar:**
- Oluştur: `lib/features/autofill/application/browser_save_offers.dart`, `lib/features/autofill/data/never_save_sites.dart`
- Değiştir: `lib/features/autofill/application/browser_bridge.dart` (`_onMessage`'a `offer`, `offerAction`, `offerDone`; `_unlockInPlace` ve `_matches` `BrowserSaveOffers`'a açılır), `lib/core/platform/desktop_settings.dart` (`offerSave`, varsayılan `true`), Windows `bootstrap`'ta `neverSaveSitesFileProvider`
- Test: `test/features/autofill/application/browser_save_offers_test.dart`, `test/features/autofill/data/never_save_sites_test.dart`

**Arayüzler:**
- Üretir: `NeverSaveSites(File file, DesktopApi api)`: `Future<Set<String>> read()`, `Future<void> add(String site)`, `Future<void> remove(String site)`; `neverSaveSitesProvider`.
- Üretir: `final class SaveOffer { WebOrigin origin; String site; String username; String password; Uint8List? existingId; LockInstant issued; }`; `BrowserSaveOffers.evaluate(int connection, Map json) → Future<Map<String,Object?>>` (yanıt gövdesi: `state`, `token`, `site`, `name`), `BrowserSaveOffers.act(int connection, Map json) → Future<String>` (sonuç), `BrowserSaveOffers.done(String token)`.
- Tüketir: `matchLogins`/`_matches`, `existingLoginFor` mantığı (kullanıcı adı karşılaştırması `trim`), `suggestedLoginName` mantığı (alan adı, `www.` olmadan), `LoginsController.add/update`.

- [ ] **Adım 1: Başarısız testler:** `ayar kapalı skip`, `listedeki site skip`, `http skip`, `eşleşme yok new (site, ad önerisi)`, `aynı kullanıcı adı farklı şifre update (kayıt adı)`, `aynı şifre skip`, `kilitliyken locked`, `save new kaydeder: ad, kullanıcı adı, şifre, urls [https://host]`, `update yalnızca tıklamayla ve yalnızca eşleşen kayda`, `kilitliyken save Hello sonra kaydeder`, `Hello geçilmezse cancelled`, `öndeki pencere Zen değilse yok sayılır`, `never siteyi ekler ve offerDone gibi şifreyi siler`, `2 dakika sonra token geçersiz`, `başka bağlantının tokenı geçersiz`, `kilit gelince tokenlar silinir`. `never_save_sites_test`: `yaz-oku`, `açılamayan dosya boş küme`, `kayıtlı alan adı olarak saklanır (www.github.com → github.com)`.
- [ ] **Adım 2:** `flutter test test/features/autofill` → FAIL.
- [ ] **Adım 3:** Yaz. Şifre `SaveOffer` içinde `String` olarak durur; `done`, süre dolumu ve kilitte nesne atılır (Dart dizgesi silinemez; bilinen sınır 21'e not).
- [ ] **Adım 4:** PASS.
- [ ] **Adım 5:** commit `özellik(doldurma): tarayıcıdaki yeni şifreyi kaydetme kararı`.

### Görev 6: Düzenle penceresi

**Dosyalar:**
- Değiştir: `lib/features/vault/presentation/login_edit_screen.dart` (yeni isteğe bağlı `LoginContent? draft`: yeni kayıtta alanlar ondan dolar; `idHex` ile birlikteyse kaydın alanlarının yerine taslak gösterilir), `lib/app/router.dart` (`vaultNew` ve `kayit/:id/duzenle` `state.extra is LoginContent` ise `draft`), `browser_save_offers.dart` (`edit`: pencereyi gösterir ve rotaya gider)
- Test: `test/features/vault/presentation/login_edit_screen_test.dart` (`taslakla açılır`), `browser_save_offers_test.dart` (`edit yeni kayıtta vaultNew'a taslakla gider`, `edit update'te kaydın düzenleme rotasına gider`)

**Arayüzler:**
- Pencereyi öne getirme: bildirim alanı simgesinin "Aç"ının kullandığı yol (`windows/runner`'da); Dart'tan çağrılamıyorsa `DesktopApi.showMainWindow()` Pigeon'a eklenir.

- [ ] Adım 1-5: test → FAIL → yaz → PASS → commit `özellik(doldurma): kaydetme şeridinden düzenleme`.

### Görev 7: Ayarlar ve eski eklenti uyarısı

**Dosyalar:**
- Değiştir: `lib/features/autofill/presentation/desktop_quick_fill_section.dart` ("Yeni şifreleri kaydetmeyi öner" anahtarı; "Sorulmayacak siteler" satırı → liste, tek tek silme; `extensionVersion` uygulamanın sürümünden eskiyse uyarı satırı ve indirme bağlantısı `https://github.com/audrq/KeyKey/releases/latest`), `lib/l10n/app_tr.arb`, `lib/l10n/app_en.arb`
- Test: `test/features/autofill/presentation/desktop_quick_fill_section_test.dart`

- [ ] **Adım 1: Başarısız testler:** `anahtar ayarı değiştirir`, `liste siteleri gösterir ve siler`, `eklenti 1.22.0, uygulama 1.23.0: uyarı`, `aynı sürüm: uyarı yok`, `sürüm bilinmiyor: uyarı yok`.
- [ ] Adım 2-5: FAIL → yaz (sürüm karşılaştırması sayısal, `1.9.0 < 1.10.0`) → PASS → commit `özellik(ayarlar): kaydetme önerisi ayarları ve eski eklenti uyarısı`.

### Görev 8: Eklentinin kendini güncellemesi

**Dosyalar:**
- Değiştir: `extension/manifest.json` (`update_url`), `.github/workflows/yayin.yml` (imzalı `.xpi` varsa `updates.json` üretir ve yayına koyar), `resources/scripts/eklenti/` içine `updates.mjs` (sürüm ve `.xpi` adından JSON üretir)
- Test: `resources/scripts/eklenti/updates.test.mjs` (`node --test`): çıktı `{"addons":{"keykey@aaudraa.github.io":{"updates":[{"version":"1.23.0","update_link":"https://github.com/audrq/KeyKey/releases/download/v1.23.0/keykey-zen-1.23.0.xpi"}]}}}`

- [ ] Adım 1-5: test → FAIL → yaz → PASS; `yayin-provasi` iş akışında `updates.json`'ın üretildiğini gör → commit `yapı(yayın): eklenti için updates.json`.

### Görev 9: Belgeler, sürüm ve uçtan uca deneme

**Dosyalar:**
- Değiştir: `pubspec.yaml` (`1.23.0+34`), `extension/manifest.json` (`1.23.0`), `resources/docs/tarayici-eklentisi.md` (mesaj tablosuna üç mesaj; "Hedef olmayanlar"dan kaydetme önerisi çıkar, bağlantı), `resources/docs/kullanim.md`, `resources/docs/guvenlik-tasarimi.md` (kaydetme yolu ve sorulmayacak siteler), `resources/CHANGELOG.md`, Store ve GitHub "Yenilikler" metinleri (1.22.0 biçimi), `resources/yol-haritasi.md` (Faz 9 satırı ve bölümü)
- Oluştur: `integration_test/` altındaki Zen uçtan uca betiğine yerel deneme sayfası (giriş, kayıt, değiştirme, formsuz tek sayfa)

- [ ] **Adım 1:** Kontroller: `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test`, `node --test extension/test/*.test.js` → hepsi geçer.
- [ ] **Adım 2:** Tek kullanımlık Zen profilinde (`web-ext run`) dört sayfa: şerit çıkar, Kaydet kaydeder, aynı şifreyle ikinci girişte çıkmaz, Güncelle şifreyi değiştirir, "sorma" sonrası çıkmaz, kilitliyken Hello.
- [ ] **Adım 3:** commit `belge(kaydetme): Faz 9 belgeleri ve 1.23.0`; `main`'e PR, gövdesinde `Closes #47`.
