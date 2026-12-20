# Faz 4: Yeni tasarım, uygulama planı

> **Uygulayan için:** Görevler sırayla, her biri kendi test döngüsüyle yürür. Proje sahibinin isteğiyle alt ajan kullanılmaz; uygulamayı ana oturum yapar, yalnızca en sondaki bütün dal incelemesi taze bir alt ajana verilir. Adımlar `- [ ]` ile işaretlenir. Takip: #14.

**Amaç:** KeyKey'in arayüzünü tasarım belgesindeki yeni görünüşe geçirmek: ana sayfa, tek Kasa sekmesi, yalnızca simgeli yüzen cam hap menü, renkli kayıtlar, Figtree, kasa kadranlı kilit ekranı. Sürüm 1.16.0.

**Mimari:** Ekranlar zaten ortak parçalardan kurulu (`KkScaffold`, `kkRootAppBar`, `KkCard`, `KkSection`, `GlassSurface`, `showKkSheet`, tema). Önce renkler, yazı ve ortak parçalar yenilenir; ekranların çoğu kendiliğinden yeni görünüme geçer. Sonra kabuk (dört sekme, yeni menü) ve yönlendirme değişir, ardından yeni ekranlar (ana sayfa, Kasa özeti, klasör, favoriler) ve yeniden düzenlenen ekranlar (ayrıntı, 2FA, ayarlar, kilit, + paneli) gelir. Veri katmanına yalnızca son kullanılanlar eklenir; kripto, kasa biçimi, yedek ve senkron dosyaları değişmez.

**Teknoloji:** Flutter 3.47.9, Dart 3.13.7, Riverpod, go_router (`StatefulShellRoute.indexedStack`), drift, libsodium (`sodium_sumo`), Figtree (SIL OFL 1.1, statik TTF).

**Tasarım:** [`resources/docs/yeni-tasarim.md`](../docs/yeni-tasarim.md); çizimler [`resources/design/yeni-tasarim/`](../design/yeni-tasarim/). Plan tasarımdan yola çıkar; ikisi birlikte okunur. Renk, ölçü ve metin değerleri tasarım belgesindedir; plan onları tekrar etmez, yalnızca hangi adın hangi değeri taşıdığını söyler.

## Genel kurallar

- Uygulama sürümü `1.16.0+24` (Android ve Windows), son görevde yazılır. Veritabanı şeması `3` kalır. Ayar kaydı, yedek içerik (7) ve senkron dosyası (6) sürümleri değişmez.
- **Tasarımdan sapma (planlarken verilen karar):** son kullanılanlar yeni bir tabloya değil, var olan `device_secrets` tablosuna, `son-kullanilanlar` adlı tek satıra yazılır. Bu tablo zaten "yalnızca bu cihazda, kasa anahtarından türetilen ayrı anahtarla şifreli, yedeğe ve senkrona girmez, kasa değişince silinir" kurallarıyla çalışıyor (`DeviceSecretCipher`, `VaultStore.replaceVault`). Şema artmaz, 1.15'e dönüş bozulmaz. Tasarım belgesinin ilgili satırları Görev 0'da buna göre düzeltilir.
- Turuncu arayüz öğesi olarak yalnızca K logosu, "+" ve 2FA halkasında. Ana düğme mürekkep renginde. `brand_usage_test` izin listesi değişmez (ana düğme artık temada turuncu değil, ama `theme.dart` K logosu ve menü için marka rengini tanımlamaya devam eder).
- Cam (`BackdropFilter`) yalnızca alt menüde ve + panelinde.
- Ekranların üstünde yan yana çip sırası yok; `FilterChip`, `ChoiceChip`, `InputChip` `lib/` içinde kullanılmaz.
- Ekranlar `Platform`'a bakmaz; yalnızca `platformCapabilitiesProvider` ve `kkIsWide`.
- Bütün yeni metinler Türkçe ve İngilizce (`lib/l10n/app_tr.arb`, `app_en.arb`; `flutter gen-l10n`). Örnek adlar `furkan` ve `keykey`.
- Commit, yorum ve belgeler Türkçe, kod adları İngilizce; commit biçimi `<tür>(<alan>): <açıklama>`, sonunda `Refs #14` ve `Co-Authored-By` satırı; e-posta `184309740+audrq@users.noreply.github.com`.
- Her görevin sonunda: `dart format --output=none --set-exit-if-changed lib test integration_test`, `flutter analyze`, `flutter test` temiz; gitleaks `~/tools/gitleaks-8.30.1/gitleaks.exe git --pre-commit --staged`; sonra push. `flutter test` derleme sürerken çalıştırılmaz.
- Her görevde değişen ekranlar Android emülatöründe (`-gpu host`) ve gerekiyorsa Windows'ta gözle denetlenir; ekran görüntüsü scratchpad'e alınır.
- Telefona dokunan her adımdan önce proje sahibine "telefonu bağlar mısın" denir ve ekranda ne açacağı söylenir.

## İnceleme odağı

Tasarımın ima ettiği, testlerin kendiliğinden yakalamayacağı ve en çok can yakacak beş durum; her birinin testi sahibi olan göreve eklendi:

1. **Kilit açılınca eski adres yeni rotalarda yok** (1.15'te `/kasa` parolalar listesiydi, kalınan yer bellekteydi; uygulama kapanmadan güncellenemez ama Windows'ta kilit sonrası dönüş ve testler eski adresleri kullanabilir) → `resumeLocationFor` bilinmeyen ya da eski bir adreste ana sayfaya, kayıt adresinde kaydın kendisine döner (Görev 6).
2. **Ayrıntı açıkken kayıt başka cihazdan silinir ya da çöpe gider** ve son kullanılanlarda, favorilerde, ana sayfanın 2FA bölümünde kalır → listelerden düşer, karo dokunulamaz durumda kalmaz; ayrıntı ekranı bugünkü "kayıt artık yok" davranışını korur (Görev 7, 9).
3. **Çok uzun kayıt adı, emoji ya da tek harfli ad** karo, satır, kart yüzü ve ayrıntı başlığında → taşma yok, baş harf emojiyi bölmez (`recordInitial`), ad üç noktayla kesilir; %200 yazı boyunda da (Görev 3, 9).
4. **Hızlı art arda kopyalama** (aynı kayıt on kez, ya da 2FA sekmesinde ardı ardına kodlar) → son kullanılanlar yazımları sıraya girer, kayıt tek kez ve en başta görünür, `device_secrets` satırı yarım yazılmaz (Görev 7).
5. **Dar telefon (320 dp) ve büyük ekran boyutu** → menünün beş yuvası 48 dp altına inmez; sığmazsa menü kenar boşluğunu daraltır, yuvalar küçülmez; ana sayfa ve Kasa'da yatay listeler kırpılmaz (Görev 5, 9).

---

### Task 0: Planın ve tasarım düzeltmesinin işlenmesi

**Dosyalar:**
- Değiştir: `resources/docs/yeni-tasarim.md` ("Son kullanılanlar" → "Saklama", "Şema"; "Sürüm" → "Veritabanı"; "Güvenlik tasarımı belgesi" satırı; "Testler"de "Göç"; "Dokunulacak yerler"de `vault_database.dart`)
- Değiştir: `resources/yol-haritasi.md` (Faz 4: "Tasarım belgesinin onayı" ve "Plan" işaretli, plan bağlantısı), issue #14

- [ ] **Adım 1:** Tasarım belgesinde son kullanılanların saklama yeri `device_secrets` tablosunun `son-kullanilanlar` satırı olarak yazılır: şifre `DeviceSecretCipher` (XChaCha20-Poly1305, kasa kimliği ve ad ek doğrulama verisinde), şema değişmez, 1.15'e dönüş desteklenir. "Proje sahibine sorulmadan verilen kararlar"a bir satır eklenir.
- [ ] **Adım 2:** Yol haritası ve #14 güncellenir.
- [ ] **Adım 3:** Commit: `belge(tasarım): uygulama planı; son kullanılanlar cihaz sırlarında`.

### Task 1: Renkler, ölçüler ve tema

**Dosyalar:**
- Değiştir: `lib/app/theme.dart` (`KkColors` yeni değerler; `AppTheme._build`: düğmeler, kutular, anahtar, alt pencere, bildirim, ayraç)
- Değiştir: `lib/app/ui/kk_glass.dart` (`KkGlass` alanları)
- Değiştir: `lib/app/ui/kk_metrics.dart`
- Test: `test/app/theme_test.dart`, `test/app/ui/kk_glass_test.dart`, `test/app/ui/kk_metrics_test.dart`, `test/accessibility/` içindeki kontrast testleri

**Arayüzler:**
- Üretir: `KkGlass` alanları: `ground`, `fill` (yüzey, belgedeki "Yüzey"), `surface2` (yeni, "Yüzey 2"), `raised`, `accent` (mürekkep), `muted` (yeni), `hairline`, `border`, `tint` ("Seçim örtüsü"), `lens` (yeni), `navFill` ("Menü dolgusu"), `panelFill` (yeni, "Panel dolgusu"), `brand`, `onBrand`, `brandStroke`, `glow` (yeni, "Sıcak ışık"), `good` (yeni), `warn` (yeni), `scrim`, `shadow`, `highlight`. `fillStrong`, `blobs`, `blobAlpha` ve `worstGrounds()` kalkar; kontrast testleri `ground`, `fill` ve `surface2`'ye karşı ölçer.
- Üretir: `KkMetrics`: `rootTitle = 32`, `detailTitle = 28`, `sectionTitle = 20`, `buttonHeight = 56`, `buttonHeightCard = 48`, `buttonHeightSmall = 44`, `cardRadius = 24`, `tileRadius = 20`, `fieldRadius = 16`, `sheetRadius = 28`, `panelRadius = 36`, `avatar = 44`, `avatarRadius = 14`, `recordRowHeight = 64`, `otpRowHeight = 72`, `rowHeight = 56`, `navHeight = 60`, `navSlotWidth = 56`, `navSlotHeight = 48`, `navPlus = 44`, `navBottomGap = 24`, `minTouch = 48`, `minFont = 11`. Kullanılmayan eski adlar (`rootBarHeight`, `navTab`, `addSize`, `buttonRadius`, `subTitle`, `cardTitle`…) kullanım yerleriyle birlikte güncellenir ya da kalkar.
- Üretir (tema): `FilledButton` mürekkep dolgulu hap (`StadiumBorder`, en az 56 yükseklik, ana düğme yazısı rengi); `OutlinedButton` artık `surface2` dolgulu, çerçevesiz ikincil düğme; `TextButton` mürekkep; giriş kutusu `surface2` dolgu, köşe 16, odakta 2 px mürekkep çerçeve, hata rengi; `Switch` 52×32 kuralı; `SegmentedButton` tek hap içinde.

- [ ] **Adım 1: Testler.** `theme_test.dart`'a: iki temada `FilledButton` dolgusu `scheme.onSurface`'e (mürekkep) eşit ve `KkColors.brandOrange`/`darkBrand` değil; `ground` koyuda `0xFF121214`, açıkta `0xFFF7F6F3`; giriş kutusunun odak çerçevesi 2 px mürekkep. Kontrast testi: yazı/zemin çiftleri (mürekkep ve soluk; `ground`, `fill`, `surface2` üstünde) ≥ 4.5, hata rengi ≥ 4.5, `good` ve `warn` kendi kart zeminlerinde ≥ 4.5.
- [ ] **Adım 2:** `flutter test test/app/theme_test.dart test/accessibility` → yeni beklentilerde KIRMIZI.
- [ ] **Adım 3:** Değerler tasarım belgesindeki "Renkler" tablolarından yazılır; `AppTheme._build` yeni alanlarla kurulur.
- [ ] **Adım 4:** Bütün testler çalıştırılır; kaldırılan alanları kullanan yerler (`kk_backdrop.dart`'taki lekeler dahil) derlenir hâle getirilir. Lekeler Görev 4'e kadar düz zemine düşer.
- [ ] **Adım 5:** Commit: `özellik(tema): yeni renkler, ölçüler ve düğmeler`.

### Task 2: Figtree

**Dosyalar:**
- Oluştur: `resources/assets/fonts/Figtree-{Regular,Medium,SemiBold,Bold,ExtraBold}.ttf`, `resources/assets/fonts/Figtree-OFL.txt`
- Sil: `resources/assets/fonts/BarlowCondensed-ExtraBoldItalic.ttf` (ve lisans dosyası, varsa)
- Değiştir: `pubspec.yaml` (`fonts:` yalnızca Figtree, ağırlıklar 400/500/600/700/800), `lib/app/theme.dart` (`fontFamily: 'Figtree'`, metin teması), `lib/app/ui/kk_bars.dart` (`kkTitleFont` ve büyük harf işlevi kalkar; kök başlık 32/40, harf aralığı -0.4, w700, cümle düzeni), `lib/app/licenses.dart` ve lisans kataloğu (Barlow → Figtree)
- Test: `test/app/licenses_test.dart`, `test/app/ui/kk_bars_test.dart`, yeni `test/app/font_glyphs_test.dart`

- [ ] **Adım 1:** Figtree statik TTF'leri resmi kaynaktan (Google Fonts deposu `ofl/figtree`) indirilip SHA-256'ları belgelenir; lisans metni eklenir.
- [ ] **Adım 2: Testler.** `font_glyphs_test.dart`: `FontLoader` ile Figtree yüklenir, "ğşıİçöüĞŞÇÖÜ" `TextPainter`'la çizilir; her karakterin genişliği `.notdef` (U+FFFF) genişliğinden farklı ve sıfırdan büyük. `kk_bars_test`: kök başlık metni büyük harfe çevrilmeden ("Kasa") ve 32 punto, w700 çizilir. `licenses_test`: katalogda Figtree var, Barlow yok.
- [ ] **Adım 3:** Uygulanır; testler YEŞİL.
- [ ] **Adım 4:** Commit: `özellik(tema): Figtree yazı tipi, Barlow kaldırıldı`.

### Task 3: Kayıt renkleri ve kutucuk avatar

**Dosyalar:**
- Oluştur: `lib/app/ui/kk_palette.dart`
- Değiştir: `lib/app/ui/record_avatar.dart` (çerçeveli daire → renkli kutucuk; uygulama simgesi varsa simge)
- Değiştir: `lib/features/vault/presentation/card_face.dart` (kartın renginden degrade)
- Test: yeni `test/app/ui/kk_palette_test.dart`, `test/app/ui/record_avatar_test.dart`

**Arayüzler:**
- Üretir: `enum KkItemColor { peach, blue, green, purple, pink, teal, yellow, red }`; `KkItemColor itemColorFor(Uint8List id)` (FNV-1a 32 bit, kimliğin baytları üzerinden, `% 8`); `final class KkItemTone { final Color bg; final Color fg; final Color faceStart; final Color faceEnd; final Color glow; }`; `KkItemTone itemToneOf(KkItemColor color, Brightness brightness)`.
- Üretir: `RecordAvatar({required Uint8List id, required String name, double size = KkMetrics.avatar, ...})` kutucuk köşesi `size * 14 / 44`, baş harf ağırlığı w800, boyu `size * 19 / 44`.

- [ ] **Adım 1: Testler.** `itemColorFor` aynı kimliğe hep aynı rengi verir, ad değişince değişmez (kimlik girdisi); 1000 rastgele kimlikte sekiz rengin her biri en az bir kez çıkar. İki temada her `bg`/`fg` çifti ≥ 4.5; her kart yüzü degradesinin iki ucunda beyaz yazı ≥ 4.5 (sarı ve camgöbeği dahil). `RecordAvatar`: emoji adında (`"🔑 Anahtar"`) baş harf tek grafem; boş adda `?`; ekran okuyucu avatarı okumaz.
- [ ] **Adım 2:** KIRMIZI görülür; `kk_palette.dart` belgedeki tablodan yazılır, kart yüzü tonları beyaz yazı kuralına göre seçilir.
- [ ] **Adım 3:** YEŞİL; liste, ayrıntı ve çöp ekranlarının yeni avatarla bozulmadığı `flutter test` ile görülür.
- [ ] **Adım 4:** Commit: `özellik(arayüz): kayıt renkleri ve kutucuk avatar`.

### Task 4: Zemin, ortak parçalar ve çip yasağı

**Dosyalar:**
- Değiştir: `lib/app/ui/kk_backdrop.dart` (`KkScaffold(glow: Color?)`: düz zemin + tepede radyal ışık; lekeler ve kayma saati kalkar; `glow: null` ışıksız)
- Değiştir: `lib/app/ui/kk_bars.dart` (`kkRootAppBar`: başlık 32/40; düğmeler 44'lük `tint` dolgulu daire; `kkAppBar` aynı daireler), `lib/app/ui/kk_card.dart` (kayıt satırı: 64 yükseklik, kutucuk avatar, ad 16/w600, alt satır 13.5 soluk; grup kutusunda kullanılır), `lib/app/ui/kk_section.dart` (grup kutusu köşe 24, satır 56, simge kutusu 36'lık renkli kare), `lib/app/ui/kk_sheet.dart` (üst köşe 28, tutamak, başlık 20/w700; `showKkConfirm` tam genişlik düğme + "Vazgeç"), `lib/app/ui/kk_snack.dart`, `lib/app/ui/kk_switch.dart`, `lib/app/ui/kk_menu.dart`, `lib/app/ui/kk_form.dart`, `lib/app/secret_field.dart` (arama: 52'lik hap, `surface2`)
- Oluştur: `lib/app/ui/kk_group.dart` (`KkGroup`, `KkSectionHeader`), `lib/app/ui/kk_tile.dart` (`KkTile` karo), `lib/app/ui/kk_round_action.dart`, `lib/app/ui/kk_status_card.dart`, `lib/app/ui/kk_empty_state.dart`
- Değiştir: `lib/features/authenticator/presentation/otp_edit_screen.dart` (`ChoiceChip` → `SegmentedButton`)
- Test: yeni `test/app/no_filter_chips_test.dart`, `test/app/backdrop_filter_rule_test.dart`, `test/app/ui/kk_group_test.dart`, `kk_tile_test.dart`, `kk_round_action_test.dart`, `kk_status_card_test.dart`; güncellenen `kk_backdrop_test`, `kk_bars_test`, `kk_card_test`, `kk_section_test`, `kk_sheet_test`

**Arayüzler:**
- Üretir: `KkGroup({required List<Widget> children, EdgeInsets? margin})` (yüzey dolgulu, köşe 24, satırlar arasında avatarın sağından başlayan ayraç); `KkSectionHeader({required String title, int? count, VoidCallback? onMore, String? moreLabel})` (20/w700, sayı soluk; `onMore` varsa satırın tamamı dokunulur, `moreLabel` ile okunur).
- Üretir: `KkTile({required Uint8List id, required String name, String? subtitle, required VoidCallback onTap})` 104×88 karo + altında ad ve alt satır.
- Üretir: `KkRoundAction({required IconData icon, required String label, required VoidCallback? onPressed, bool selected = false})` 52'lik daire, 72 genişlik.
- Üretir: `enum KkTone { good, warn, bad }`; `KkStatusCard({required KkTone tone, required IconData icon, required String title, String? subtitle, Widget? trailing, double? progress, Widget? action, VoidCallback? onTap, VoidCallback? onClose})`.
- Üretir: `KkEmptyState({required IconData icon, required String title, String? body, Widget? action})`.

- [ ] **Adım 1: Testler.** `no_filter_chips_test`: `lib/` altında `FilterChip(`, `ChoiceChip(`, `InputChip(` geçmez. `backdrop_filter_rule_test`: `BackdropFilter` yalnızca `lib/app/ui/kk_glass.dart`, `glass_nav_bar.dart`, `add_panel.dart` içinde. Parça testleri: `KkSectionHeader` `onMore` ile tek düğme olarak okunur ve 48 dp'den küçük değildir; `KkTile` uzun adda taşmaz (`tester.takeException()` null) ve %200 yazıda da; `KkRoundAction` `selected` iken `Semantics(toggled: true)`; `KkStatusCard` üç tonda doğru renkleri kullanır ve `progress` 0..1 dışını sınırlar; `KkScaffold(glow: …)` ışığı çizer, `glow: null` çizmez.
- [ ] **Adım 2:** KIRMIZI (çip testi `vault_screen.dart` ve `otp_edit_screen.dart`'ta düşer; `vault_screen` çipleri Görev 8'de kalkar, bu görevde test `vault_screen.dart`'ı geçici olarak dışarıda bırakmaz: çipler bu görevde şimdilik ⋮ menüsündeki "Klasör seç" penceresine taşınır, Görev 8 son hâline getirir).
- [ ] **Adım 3:** Parçalar ve yeniden çizimler uygulanır. Ekranların görünümü emülatörde iki temada denetlenir.
- [ ] **Adım 4:** YEŞİL. Commit: `özellik(arayüz): yeni zemin ve ortak parçalar, üstte çip yok`.

### Task 5: Yalnızca simgeli cam hap menü

**Dosyalar:**
- Değiştir: `lib/app/ui/glass_nav_bar.dart` (baştan)
- Test: `test/app/ui/glass_nav_bar_test.dart`

**Arayüzler:**
- Üretir: `GlassNavBar({required int selectedIndex, required ValueChanged<int> onSelected, required List<GlassNavItem> items, required VoidCallback onAdd, required String addLabel, bool tabsHidden = false, Axis axis = Axis.horizontal})`. `items` dört sekme; "+" sıranın ortasına (iki sekmeden sonra) yerleşir. Anahtarlar `GlassNavBar.pillKey`, `GlassNavBar.addKey`, `GlassNavBar.lensKey` kalır/eklenir. `navClearance(context)` yeni ölçülerle.
- Mercek, seçili yuvaya `KkMotion.base` ve yay eğrisiyle kayar (`AnimatedPositioned`/`AnimatedAlign`); animasyonlar kapalıysa süre sıfır.
- Her yuvada `Tooltip(message: label)` ve `Semantics(label, selected, button)`; okunuş "Ad\nSekme 1/4" (bugünkü gibi `MaterialLocalizations.tabLabel`).
- `axis: Axis.vertical` geniş pencerenin dikey hapıdır (aynı sıra).

- [ ] **Adım 1: Testler.** Beş yuva, ortadaki "+" (`addKey`) marka renginde 44'lük daire; görünür `Text` yok; her yuva ≥ 48×48; uzun basınca ipucu sekmenin adını gösterir; seçili sekme `Semantics.selected`; sekme değişince mercek yeni yuvanın merkezine gelir (`tester.getCenter(lensKey)`), `MediaQuery(disableAnimations: true)` ile tek karede; 320 dp genişlikte taşma yok ve yuvalar 48 dp'de kalır (inceleme odağı 5); hap ekran genişliğinden dar ve ortada.
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL.
- [ ] **Adım 3:** Commit: `özellik(menü): yalnızca simgeli tek parça cam hap`.

### Task 6: Dört sekme ve yönlendirme

**Dosyalar:**
- Değiştir: `lib/app/router.dart`, `lib/app/app_shell.dart`, `lib/app/desktop_shortcuts.dart`, `lib/app/ui/kk_split_view.dart` (`KkListPage` metni), `lib/features/backup/presentation/restore_screen.dart` (`go(AppRoutes.home)`)
- Oluştur: `lib/features/home/presentation/home_screen.dart` (bu görevde yer tutucu: başlık ve boş gövde), `lib/features/vault/presentation/kasa_screen.dart` (yer tutucu), `lib/app/ui/kasa_split.dart` (masaüstünde Kasa bölmesi)
- Test: `test/app/router_test.dart` (ya da rotaların bugünkü test dosyası), `test/app/wide_layout_test.dart`, `test/app/predictive_back_test.dart`, `test/app/desktop_shortcuts_test.dart`, `test/app/app_test.dart`

**Arayüzler:**
- Üretir `AppRoutes`: `home = '/ana-sayfa'`; `vault = '/kasa'` (artık Kasa özeti); `logins = '/kasa/parolalar'`; `favorites = '/kasa/favoriler'`; `folder(String name) => Uri(path: '/kasa/klasor', queryParameters: {'ad': name}).toString()`; `homeLogin(id) => '/ana-sayfa/kayit/$id'`, `homeCard(id) => '/ana-sayfa/kart/$id'`, `homeNote(id) => '/ana-sayfa/not/$id'`. Kalanlar (`vaultItem`, `cardItem`, `noteItem`, `trashOf`, `/kartlar`, `/notlar`, `/2fa`, `/ayarlar` ve alt yolları) değişmez.
- Dallar: 0 Ana sayfa (`/ana-sayfa` + üç ayrıntı yolu), 1 Kasa (`/kasa`, `/kartlar`, `/notlar` ve alt yolları), 2 2FA, 3 Ayarlar. `initialLocation` ve `resume`'ün başlangıcı `AppRoutes.home`; yeni kurulan kasa da ana sayfada açılır.
- Telefonda kayıt ayrıntıları (`kayit/:id`, `kartlar/:id`, `notlar/:id`, ana sayfanın üç ayrıntı yolu) kök gezginde açılır (`parentNavigatorKey: rootNavigatorKey`): menünün üstünü örterler, eylem çubuğu ekranın altına oturur. Masaüstünde ayrıntılar Kasa bölmesinin sağında kalır.
- `resumeLocationFor(String path)`: kayıt adresi (`^/(kasa/kayit|kartlar|notlar|ana-sayfa/(kayit|kart|not))/[0-9a-f]+$`) olduğu gibi; `/kasa`, `/kartlar`, `/notlar` altı → kendi listesinin kökü (`/kasa/parolalar` dahil); `/2fa` → `/2fa`; `/ayarlar` → `/ayarlar`; başka her şey → `AppRoutes.home`.
- `KasaSplit({required String location, required Widget detail})`: sol bölme `location`'a göre `KasaScreen`, `VaultScreen(kind)`, `FavoritesScreen` ya da `FolderScreen(name)`; liste olmayan adreslerde (ayrıntı, çöp, rapor) son liste kalır. `AppShell.innerNavigators` → `AppShell.kasaNavigator` (tek anahtar, 1. dal).
- Ctrl+N: `/ana-sayfa` ve `/kasa` → + paneli açılır (`DesktopCommands.add`); `/kasa/parolalar` → parola formu; `/kartlar` → kart; `/notlar` → not; `/2fa` → 2FA formu.

- [ ] **Adım 1: Testler.** Rota testleri: açılışta `/ana-sayfa`; dört dal ve menü sırası; `resumeLocationFor` için yukarıdaki her kural ve eski/bilinmeyen adres (`/kasa/eski`, `/xyz`) → `/ana-sayfa` (inceleme odağı 1); telefonda `/kasa/kayit/<id>` açılınca menü görünmez, geri hareketi Kasa'ya döner; ana sayfadan açılan ayrıntıdan geri ana sayfaya; etkin sekmeye dokunmak bir üst ekrana döner ve kaydedilmemiş formda sorar. Geniş pencere: `/kasa/parolalar`'da solda parolalar listesi, sağda boş bölme; bir kayda dokununca sol liste değişmez; `/kartlar`'a geçince solda kartlar.
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Uçtan uca testlerdeki bulucular yeni sekme sırasına göre düzeltilir (`integration_test/vault_flow_test.dart`, `card_note_test.dart`, `otp_flow_test.dart` ve öteki sekme geçişleri).
- [ ] **Adım 3:** Commit: `özellik(gezinme): dört sekme, ana sayfa ve tek Kasa sekmesi`.

### Task 7: Son kullanılanlar

**Dosyalar:**
- Oluştur: `lib/features/vault/application/recent_records.dart` (saf model), `lib/features/vault/data/recent_records_store.dart`, `lib/features/vault/application/recent_records_controller.dart`
- Değiştir: `lib/app/bootstrap.dart` (depo fabrikası), kopyalama ve açma noktaları: `vault_entry_tiles.dart`, `login_detail_screen.dart`, `card_detail_screen.dart`, `note_detail_screen.dart`, `detail_fields.dart`, `authenticator_screen.dart`/`otp_code_tile.dart`, `linked_otp_tile.dart`, otomatik doldurma (`autofill_pick_screen.dart`, `autofill_card_pick_screen.dart`)
- Değiştir: `resources/docs/guvenlik-tasarimi.md` (Depolama: `son-kullanilanlar` cihaz sırrı)
- Test: yeni `test/features/vault/recent_records_test.dart`, `recent_records_store_test.dart`, `recent_records_controller_test.dart`; `test/features/backup/` ve `test/features/sync/` içinde yedeğe/senkrona girmediği testi

**Arayüzler:**
- Üretir: `final class RecentUse { final Uint8List id; final DateTime usedAt; }`; `final class RecentRecords { final List<RecentUse> vault; final List<RecentUse> otps; static const vaultLimit = 20; static const otpLimit = 10; RecentRecords touch(Uint8List id, {required bool otp, required DateTime at}); RecentRecords retainWhere(bool Function(Uint8List id) exists); Uint8List encode(); static RecentRecords decode(Uint8List bytes); static const empty }`. Kodlama: JSON `{"v":1,"vault":[["<hex>",<ms>]…],"otp":[…]}`; bozuk girdi `empty`.
- Üretir: `RecentRecordsStore({required VaultStore store, required VaultSession session, required SodiumSumo sodium})` → `Future<RecentRecords> load()`, `Future<void> save(RecentRecords value)`; sır adı `son-kullanilanlar`; çözülemezse `empty`.
- Üretir: `recentRecordsStoreFactoryProvider` (`Provider<RecentRecordsStore Function(VaultSession)>`, varsayılanı hata; `bootstrap` ve testler doldurur); `recentRecordsProvider = NotifierProvider<RecentRecordsController, RecentRecords>`: kasa açılınca yükler, kilitte boşalır; `touch(Uint8List id, {bool otp = false})` belleği hemen günceller, yazımı sıraya koyar (aynı anda tek yazım, son durum yazılır). `markUsed(WidgetRef ref, Uint8List id, {bool otp = false})` kısayolu.
- Kullanım sayılanlar tasarım belgesindeki listedir; bağlı 2FA kodu kopyalanınca `touch(loginId)` ve `touch(otpId, otp: true)` birlikte.

- [ ] **Adım 1: Testler (model).** Yeni kullanım başa gelir; aynı kimlik tek kez; 21. kayıt en eskiyi düşürür; 2FA dokunuşları kayıt listesini itmez (11 2FA'dan sonra 20 kayıt yerinde); `retainWhere` silinenleri düşürür; `encode/decode` gidiş-dönüş; bozuk JSON → `empty`.
- [ ] **Adım 2: Testler (depo ve denetleyici).** Gerçek `VaultStore` (bellekte drift) ve `sodium_sumo` ile: yazılan satır düz metin kimlik içermez; başka kasa kimliğiyle çözülmez → `empty`; `replaceVault` sonrası satır yok; art arda 50 `touch` sonrası diskteki son durum bellekteki durumla aynı (inceleme odağı 4); kilitte durum boşalır. Yedek ve senkron dosyası üretilir, içinde `son-kullanilanlar` yok.
- [ ] **Adım 3:** KIRMIZI → uygulama → YEŞİL; kullanım noktaları bağlanır, her birine bir widget testi (ayrıntı açılınca, kopyalayınca, siteyi açınca kayıt başa gelir).
- [ ] **Adım 4:** Güvenlik tasarımı belgesi güncellenir. Commit: `özellik(kasa): son kullanılanlar, yalnızca bu cihazda şifreli`.

### Task 8: Kasa özeti, arama, klasör ve favoriler; tür listeleri

**Dosyalar:**
- Değiştir: `lib/features/vault/presentation/kasa_screen.dart` (yer tutucudan son hâle)
- Oluştur: `lib/features/vault/presentation/vault_search_results.dart`, `folder_screen.dart`, `favorites_screen.dart`, `wallet_card.dart` (Kasa'daki küçük kart yüzü 236×140)
- Değiştir: `lib/features/vault/presentation/vault_screen.dart` (çipler kalkar; ⋮: Sırala, Klasör seç, Seç, Parola raporu, Çöp kutusu; klasör seçilince başlığın altında ad ve temizleme düğmesi; yedek hatırlatması ve okunamayan uyarısı buradan kalkar)
- Değiştir: `lib/features/vault/presentation/vault_entry_tiles.dart` (satırlar `KkGroup` içinde, kopyala düğmesi sağda)
- Test: yeni `test/features/vault/kasa_screen_test.dart`, `vault_search_results_test.dart`, `folder_screen_test.dart`; güncellenen `vault_screens_test.dart`, `bulk_select_test.dart`

**Arayüzler:**
- Üretir: `VaultSearchResults({required String query, bool includeOtps = false})`: `vaultEntriesProvider` ve `filterEntries` ile türlere göre başlıklı gruplar (Parolalar, Kartlar, Notlar; `includeOtps` ise 2FA kodları `visibleOtps` ile); sonuç yoksa `l10n.vaultNoResults`.
- Kasa özeti bölümleri ve sınırları tasarım belgesinin "Kasa" bölümündedir (favoriler 10 karo, parolalar 5 satır, notlar 3 satır, kartlar yatay liste, klasörler, çöp kutusu satırları, okunamayan kayıt uyarısı).
- `FolderScreen(name)` ve `FavoritesScreen` aynı düzen: türlere göre bölümler, satırlar `KkGroup`'ta.

- [ ] **Adım 1: Testler.** Kasa: bölümler yalnızca kaydı varsa görünür; favori 11 olunca 10 karo ve başlıkta "›" → favoriler ekranı; arama yazınca bölümler yerine gruplu sonuçlar, temizleyince geri; klasör satırı klasör ekranını açar; çöp kutusu satırı sayıyla görünür ve türün çöpünü açar; okunamayan kayıtta uyarı kartı. Tür listesi: üstte çip yok; ⋮ → Klasör seç → klasör adı ve temizleme düğmesi; klasör boşalınca süzgeç kalkar; uzun basınca toplu seçim. Çöpe giden kayıt favorilerden ve klasörden hemen düşer (inceleme odağı 2).
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Commit: `özellik(kasa): Kasa özeti, gruplu arama, klasör ve favori ekranları`.

### Task 9: Ana sayfa ve kasa sağlığı

**Dosyalar:**
- Değiştir: `lib/features/home/presentation/home_screen.dart`
- Oluştur: `lib/features/home/application/greeting.dart`, `lib/features/vault/application/vault_health.dart`, `lib/features/home/presentation/home_otp_section.dart`
- Değiştir: `lib/features/backup/presentation/backup_reminder_banner.dart` (`KkStatusCard(tone: warn)` görünümü)
- Test: yeni `test/features/home/greeting_test.dart`, `test/features/vault/vault_health_test.dart`, `test/features/home/home_screen_test.dart`

**Arayüzler:**
- Üretir: `enum Greeting { morning, day, evening, night }`; `Greeting greetingAt(DateTime local)` (05-11, 12-17, 18-22, 23-04).
- Üretir: `final class VaultHealth { final int total; final int weak; final int reused; final int score; KkTone get tone; }`; `vaultHealthProvider = Provider.autoDispose<VaultHealth?>` (`passwordReportProvider`'dan; parolası boş ve çöpteki kayıtlar sayılmaz; sorunlu kayıt = zayıf ∪ tekrar eden kümesi; `score = round((total - sorunlu) / total * 100)`; `total == 0` ise `null`; ≥80 iyi, 50-79 orta, <50 kötü).
- Üretir: `List<OtpItem> homeOtps(OtpsLoaded state, RecentRecords recent)`: en çok 3; önce son kullanılan 2FA hesapları kullanım sırasıyla, sonra listenin sırasıyla tamamlanır; çöptekiler yok.
- Ana sayfanın sırası, metinleri, boş kasa ve yalnızca 2FA hesaplı kasa kuralları tasarım belgesinin "Ana sayfa" bölümündedir. Karolar telefonda `AppRoutes.homeLogin/homeCard/homeNote`'u açar; geniş pencerede Kasa'daki ayrıntıya gider (`kkIsWide`). Geniş pencerede ana sayfa ortada, en çok 720 genişliğinde tek sütundur.

- [ ] **Adım 1: Testler.** `greetingAt` sınırları (04:59 gece, 05:00 günaydın, 11:59, 12:00, 17:59, 18:00, 22:59, 23:00). `vaultHealth`: 0 parola → null; 10 parola 2 zayıf 1 tekrar (2 kayıt) → 60 ve orta; aynı kayıt hem zayıf hem tekrar → bir kez sayılır; eşikler 80 ve 50. `homeOtps`: son kullanılan önce, 3 sınır, çöptekiler yok. Ana sayfa: kayıt satırı "Kasanda 12 kayıt ve 8 2FA kodu var" ve tek tür hâlleri; boş kasada hoş geldin kartı; yalnızca 2FA hesaplı kasada hoş geldin kartı yok, 2FA bölümü var, sağlık kartı yok; ek onay açıkken kodlar gizli ve "Göster" kimlik doğrulama ister; sağlık kartına dokununca rapor açılır; ana sayfa sızıntı kontrolünü çağırmaz (`breachCheckProvider` sahte, çağrı sayısı 0); silinen kayıt karolardan düşer (inceleme odağı 2); 320 dp ve %200 yazıda taşma yok (inceleme odağı 3, 5).
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Commit: `özellik(ana-sayfa): selamlama, kasa sağlığı, son kullanılanlar ve 2FA kodları`.

### Task 10: Kayıt ayrıntıları

**Dosyalar:**
- Değiştir: `lib/features/vault/presentation/login_detail_screen.dart`, `card_detail_screen.dart`, `note_detail_screen.dart`, `detail_fields.dart`, `lib/features/authenticator/presentation/linked_otp_tile.dart`
- Oluştur: `lib/features/vault/presentation/detail_header.dart` (`DetailHeader`), `detail_action_bar.dart` (`DetailActionBar`)
- Test: `test/features/vault/vault_screens_test.dart`, `card_screens_test.dart`, `note_screens_test.dart`

**Arayüzler:**
- Üretir: `DetailHeader({required Uint8List id, required String name, String? subtitle, Widget? face})` (88'lik avatar ya da kart yüzü, başlık 28/36); `KkScaffold(glow: itemToneOf(...).glow)`.
- Üretir: `DetailActionBar({required String primaryLabel, required VoidCallback onPrimary, String? secondaryLabel, VoidCallback? onSecondary})`: ekranın altında sabit, ikincil solda, ana sağda ve geniş.
- Yuvarlak eylemler: Düzenle, Favori (dolu yıldız `selected`), türe özgü üçüncü (parolada adres varsa "Siteyi aç"). Ana ve ikincil düğmeler: parolada "Parolayı kopyala"/"Kullanıcı adı"; kartta "Numarayı kopyala"/"Son kullanma"; notta "Notu kopyala" (ikincil yok). Alt satır: klasör ve "29 Kasım'da değişti".

- [ ] **Adım 1: Testler.** Üç ayrıntı ekranında başlık, yuvarlak eylemler ve eylem çubuğu; favori düğmesi açıp kapatır ve okunuşu değişir; kopyalama son kullanılanlara yazar; kayıt başka yerden silinince ekran bugünkü gibi "kayıt artık yok"a döner; uzun ad başlıkta iki satırda kesilir.
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Commit: `özellik(kasa): yeni kayıt ayrıntıları`.

### Task 11: 2FA ve Ayarlar

**Dosyalar:**
- Değiştir: `lib/features/authenticator/presentation/authenticator_screen.dart`, `otp_code_tile.dart`, `otp_gate.dart`, `otp_ring.dart` (36'lık halka)
- Değiştir: `lib/features/settings/presentation/settings_screen.dart`, `lib/features/backup/presentation/backup_status_card.dart` (durum kartı: başlık, senkron satırı, yedek satırı, tek "Yedekle"), `lib/features/sync/presentation/sync_screen.dart` (satır görünümü)
- Test: `test/features/authenticator/`, `test/features/settings/`, `test/features/backup/` ilgili ekran testleri

- [ ] **Adım 1: Testler.** 2FA: satır 72, kod 26 punto eşit genişlikli rakamlar, üçlü gruplar; dokununca kopyalar ve son kullanılanlara (2FA listesine) yazar; ipucu metni; ek onay açıkken "Kodları göster" durum kartı; okunamayan hesap uyarısı. Ayarlar: durum kartı başlıkları ("Kasan yedekli", "Henüz yedek almadın", hata başlığı) ve tonları; senkron kapalıyken "Senkron kapalı"; hiçbir ayar satırı kaybolmadı (bugünkü testlerin bulucuları geçer).
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Commit: `özellik(arayüz): yeni 2FA ve Ayarlar ekranları`.

### Task 12: Kilit ekranı ve + paneli

**Dosyalar:**
- Oluştur: `lib/features/lock/presentation/lock_dial.dart` (`LockDial`)
- Değiştir: `lib/features/lock/presentation/lock_screen.dart`, `lib/app/ui/kk_unlock_reveal.dart` (topuzun büyüyerek açılması), `lib/app/ui/add_panel.dart`, `lib/features/generator/presentation/generator_sheet.dart` (tek başına açılış)
- Test: yeni `test/features/lock/lock_dial_test.dart`; `test/features/lock/lock_screen_test.dart`, `test/app/add_panel_test.dart`

**Arayüzler:**
- Üretir: `LockDial({required int turns, LockDialState state = LockDialState.idle, double size = 248})`; `enum LockDialState { idle, opening, rejected }`. Dış halka `turns * 5°` döner (72 çentik, her altıncısı uzun), işaret sabit; `opening`'de hızlı tur ve topuz büyür; `rejected`'de başa sarar ve sallanır (`KkShake`). Animasyonlar kapalıysa döndürme anında, sallanma yok. `ExcludeSemantics`.
- Kilit ekranı düzeni tasarım belgesinin "Kilit ekranı" bölümündedir; `turns` parola kutusunun karakter sayısıdır. Klavye açılınca kadran `size`'ı küçülür (en az 120) ve açıklama gizlenir. Geniş pencerede ekran ortada, en çok 420 genişliğinde.
- `AddPanel`: kenarlardan 8 içeride, köşe 36, `panelFill` + sigma 30; 2×2 kutu (Parola, 2FA kodu, Kart, Not), altta "Güçlü parola üret" (`AddChoice.generator`, yeni); 2FA kutusu ikinci sayfaya geçer (bugünkü seçenekler). Panel menünün üstünü örter.

- [ ] **Adım 1: Testler.** `LockDial`: `turns: 3` → halka 15° döner; animasyonlar kapalıyken `opening` tek karede biter; ekran okuyucu kadranı görmez. Kilit ekranı: yazdıkça `turns` artar, silince azalır; yanlış parolada `rejected`; parmak izi düğmesi yalnızca açıkken; 320×568 ekranda klavye açıkken taşma yok. + paneli: dört kutu ve üretici düğmesi; üretici parola üretip kopyalatır; 2FA kutusu ikinci sayfayı açar, geri ilk sayfaya döner; kayıtlar yüklenmeden kutular etkisiz; karartılmış alana dokunmak kapatır.
- [ ] **Adım 2:** KIRMIZI → uygulama → YEŞİL. Commit: `özellik(kilit): kasa kadranı; yeni + paneli`.

### Task 13: Çizilmeyen ekranlar ve uçtan uca testler

**Dosyalar:**
- Değiştir: tanıtım (`intro_art.dart`, `intro_screen.dart`, `terms_screen.dart`), kurulum ve kurtarma (`onboarding_screen.dart`, `new_password_screen.dart`, `recovery_screen.dart`, `recovery_key_steps.dart`, `unavailable_screen.dart`), formlar (`login_edit_screen.dart`, `card_edit_screen.dart`, `note_edit_screen.dart`, `otp_edit_screen.dart`), `password_report_screen.dart`, çöp ekranları, içe aktarma ekranları, `qr_scan_screen.dart`, `generator_sheet.dart`, senkron ekranları, lisanslar, `autofill_app.dart` ve `passkey_app.dart` kökleri (yeni tema ve Figtree), `autofill_sheet_frame.dart`, `RecoveryWarningCard` (kötü tonlu durum kartı)
- Test: ilgili ekran testleri; `integration_test/*.dart`

- [ ] **Adım 1:** Her ekran tasarım belgesinin "Çizilmeyen ekranlar" kurallarıyla geçirilir: başlık 28-32/w700 cümle düzeni, tek ana düğme altta, içerik `KkGroup`'larda, cam yok. Tanıtım çizimi yeni hap menüyü gösterir.
- [ ] **Adım 2:** `flutter test` ve `flutter test integration_test -d <emülatör>` bütünüyle; Windows'ta `flutter test integration_test -d windows` (geniş pencere, kısayollar, Hello sahte).
- [ ] **Adım 3:** Commit: `özellik(arayüz): kalan ekranlar yeni görünümde`.

### Task 14: Belgeler, görseller, sürüm ve yayın

**Dosyalar:**
- Değiştir: `pubspec.yaml` (`1.16.0+24`), `CHANGELOG.md` (ya da `resources/` altındaki değişiklik günlüğü), `resources/docs/kullanim.md` (sekmeler), `README.md` görselleri, `resources/design/kilavuz/`, Play ekran görüntüleri (Türkçe ve İngilizce yedişer), Microsoft Store ekran görüntüleri, `resources/yol-haritasi.md`, #14

- [ ] **Adım 1:** Belgeler ve görseller güncellenir (örnek adlar `furkan`, `keykey`; `FLAG_SECURE` yüzünden ekran görüntüleri ekran koruması kapalı test yapısıyla ya da emülatördeki deneme kasasıyla alınır).
- [ ] **Adım 2:** Taze bir alt ajan (opus, yüksek efor) bütün dalı tasarım belgesine ve bu plana göre inceler; bulgular düzeltilir.
- [ ] **Adım 3:** Proje sahibinin telefonunda deneme (önce "telefonu bağlar mısın"; ayrı `applicationId`'li test APK'sı taslak yayından).
- [ ] **Adım 4:** `v1.16.0` etiketi, yayın iş akışı, dağıtım onayı (proje sahibi), Play kapalı test kanalı ve Microsoft Store gönderimi.
- [ ] **Adım 5:** Faz sonu temizliği (CLAUDE.md) ve rapor.
