import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_switch.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/web_links.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_setup.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/theme_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/settings/data/theme_preference.dart';
import 'package:keykey/features/settings/presentation/settings_screen.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

void main() {
  const newPassword = 'yepyeni-Ana-Parola-58';

  late SodiumSumo sodium;
  late FakeVaultService service;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
  });

  Future<void> pumpSettings(WidgetTester tester) async {
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
  }

  // Yalnızca klavyeyle gezen biri aşağı inince Tab başa dönmeli. Tembel
  // liste ekrandan çıkan üst satırları atıyordu; Tab ve Shift+Tab onlara
  // hiç ulaşamıyordu.
  testWidgets('aşağı kaydırınca üst satırlar odak ağacında kalıyor', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpSettings(tester);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -5000));
    await tester.pumpAndSettle();
    expect(
      find.text('Ana parolayı değiştir', skipOffstage: false),
      findsOneWidget,
    );
  });

  testWidgets('anahtar Boşluk ile değişince odak satırda kalıyor', (
    tester,
  ) async {
    await pumpSettings(tester);
    final title = find.text('2FA kodlarını göstermeden önce doğrula');
    await tester.ensureVisible(title);
    final row = Focus.of(tester.element(title))..requestFocus();
    await tester.pumpAndSettle();
    expect(row.hasPrimaryFocus, isTrue);

    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<KkSwitchTile>(
            find.ancestor(of: title, matching: find.byType(KkSwitchTile)),
          )
          .value,
      isTrue,
    );
    expect(
      FocusManager.instance.primaryFocus,
      row,
      reason: '${FocusManager.instance.primaryFocus}',
    );
  });

  // Yalnızca klavyeyle gezen biri Tab ile sayfanın başına dönünce ekran da
  // oraya kaymalı; ileri giderken Flutter yukarıdaki öğeyi göstermiyordu.
  testWidgets('odak yukarıdaki satıra geçince ekran oraya kayıyor', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 700)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      extraOverrides: [
        platformCapabilitiesProvider.overrideWithValue(
          PlatformCapabilities.windows,
        ),
      ],
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -6000));
    await tester.pumpAndSettle();
    final title = find.text('Ana parolayı değiştir', skipOffstage: false);
    expect(tester.getRect(title).bottom, lessThan(0));

    FocusManager.instance.highlightStrategy =
        FocusHighlightStrategy.alwaysTraditional;
    addTearDown(
      () => FocusManager.instance.highlightStrategy =
          FocusHighlightStrategy.automatic,
    );
    Focus.of(tester.element(title)).requestFocus();
    await tester.pumpAndSettle();

    expect(tester.getRect(title).top, greaterThanOrEqualTo(0));
  });

  Future<void> openChangePassword(WidgetTester tester) async {
    await pumpSettings(tester);
    await tester.tap(find.text('Ana parolayı değiştir'));
    await tester.pumpAndSettle();
  }

  Future<void> submitChange(
    WidgetTester tester, {
    required String current,
    String next = newPassword,
  }) async {
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), current);
    await tester.enterText(fields.at(1), next);
    await tester.enterText(fields.at(2), next);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Parolayı değiştir'));
    await tester.pumpAndSettle();
  }

  // Ayarlarda birden çok anahtar var, parmak izi anahtarı adıyla bulunur.
  final biometricSwitch = find.widgetWithText(KkSwitchTile, 'Parmak iziyle aç');

  group('ana parola değiştirme beklemesi', () {
    testWidgets('yanlış paroladan sonra bekleme dakika:saniye sayılıyor', (
      tester,
    ) async {
      service.waitAfterReject = const Duration(minutes: 15);
      await openChangePassword(tester);
      await submitChange(tester, current: 'yanlis-parola-1');

      expect(
        find.text('Çok fazla hatalı deneme. 15:00 sonra yeniden dene.'),
        findsOneWidget,
      );
      await tester.pump(const Duration(seconds: 1));
      expect(
        find.text('Çok fazla hatalı deneme. 14:59 sonra yeniden dene.'),
        findsOneWidget,
      );
      final save = tester.widget<FilledButton>(
        find.widgetWithText(FilledButton, 'Parolayı değiştir'),
      );
      expect(save.onPressed, isNull);

      await tester.pump(const Duration(minutes: 15));
      expect(find.textContaining('Çok fazla hatalı deneme'), findsNothing);
    });

    testWidgets('bekleme sürerken açılan ekran da sayıyor', (tester) async {
      service.currentWait = const Duration(seconds: 90);
      await openChangePassword(tester);
      await submitChange(tester, current: FakeVaultService.correctPassword);

      expect(
        find.text('Çok fazla hatalı deneme. 1:30 sonra yeniden dene.'),
        findsOneWidget,
      );
      expect(service.changedPassword, isNull);
    });
  });

  testWidgets('anahtar türetme bellek yüzünden başarısızsa bellek mesajı '
      'gösteriliyor', (tester) async {
    service.kdfFails = true;
    await openChangePassword(tester);
    await submitChange(tester, current: FakeVaultService.correctPassword);

    expect(find.textContaining('belleği yetmediği için'), findsOneWidget);
    expect(service.changedPassword, isNull);
  });

  group('düzen', () {
    // Telefon denemesi 5: başlık üst çubukta sabit, kaydırınca değişmez.
    testWidgets('başlık çubukta sabit durur', (tester) async {
      await pumpSettings(tester);
      final screen = find.byType(SettingsScreen);
      final bar = find.descendant(
        of: find.descendant(of: screen, matching: find.byType(AppBar)),
        matching: find.text('Ayarlar'),
      );
      expect(bar, findsOneWidget);
      final before = tester.getRect(bar);

      await tester.drag(
        find.descendant(of: screen, matching: find.byType(Scrollable)).first,
        const Offset(0, -400),
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(bar), before);
    });

    List<String> sectionTitles(WidgetTester tester) => [
      for (final section in tester.widgetList<KkSection>(
        find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.byType(KkSection, skipOffstage: false),
        ),
      ))
        section.title,
    ];

    void expectRowsUnder(
      WidgetTester tester,
      String section,
      List<String> rows,
    ) {
      final box = find.ancestor(
        of: find.text(section, skipOffstage: false),
        matching: find.byType(KkSection, skipOffstage: false),
      );
      for (final row in rows) {
        expect(
          find.descendant(
            of: box,
            matching: find.text(row, skipOffstage: false),
          ),
          findsOneWidget,
          reason: '$row → $section',
        );
      }
    }

    testWidgets('Android: bölümler sırayla, satırlar yerinde', (tester) async {
      await pumpSettings(tester);
      expect(sectionTitles(tester), [
        'Kilit',
        'Gizlilik',
        'Otomatik doldurma',
        'Yedek',
        'Senkron',
        'İçe ve dışa aktar',
        'Görünüm',
        'Hakkında',
      ]);
      expectRowsUnder(tester, 'Kilit', [
        'Ana parolayı değiştir',
        'Yeni kurtarma anahtarı',
        'Arka planda kilitlenme',
        'Şimdi kilitle',
      ]);
      expectRowsUnder(tester, 'Gizlilik', [
        '2FA kodlarını göstermeden önce doğrula',
        'Gizli olmayan kutularda normal klavye',
      ]);
      expectRowsUnder(tester, 'Otomatik doldurma', [
        'Doldurduktan sonra 2FA kodunu kopyala',
        'Uygulamanın sitesini internetten doğrula',
      ]);
      expectRowsUnder(tester, 'Yedek', ['Yedekten geri yükle']);
      expectRowsUnder(tester, 'Senkron', ['Cihazlar arası eşitleme']);
      expectRowsUnder(tester, 'İçe ve dışa aktar', [
        'İçe aktar',
        '2FA hesaplarını içe aktar',
        'Şifresiz dışa aktar',
      ]);
      expectRowsUnder(tester, 'Görünüm', ['Tema']);
      expectRowsUnder(tester, 'Hakkında', ['Sürüm', 'Lisanslar']);

      for (final title in sectionTitles(tester)) {
        final header = find.descendant(
          of: find.byType(SettingsScreen),
          matching: find.text(title, skipOffstage: false),
        );
        await tester.scrollUntilVisible(header.first, 200);
        expect(
          tester.getSemantics(header.first).flagsCollection.isHeader,
          isTrue,
          reason: title,
        );
      }
    });

    testWidgets('Windows: otomatik doldurma bölümü kısayolla doldurmanın', (
      tester,
    ) async {
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        extraOverrides: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.windows,
          ),
        ],
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      expect(sectionTitles(tester), [
        'Kilit',
        'Gizlilik',
        'Otomatik doldurma',
        'Yedek',
        'Senkron',
        'İçe ve dışa aktar',
        'Görünüm',
        'Hakkında',
      ]);
      expect(find.text('Kısayolla doldurma'), findsOneWidget);
    });

    testWidgets('parmak izi satırında açıklama satırda değil, (i) ile '
        'açılan pencerede', (tester) async {
      service.biometricSupportValue = BiometricSupport.available;
      await pumpSettings(tester);
      const hint =
          'Telefona yeni parmak izi eklenirse bu kapanır ve ana parola '
          'istenir.';

      expect(find.text(hint), findsNothing);
      await tester.tap(
        find.descendant(
          of: biometricSwitch,
          matching: find.byTooltip('Açıklama'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(hint), findsOneWidget);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    for (final (title, url) in [
      ('Kaynak kod', 'https://github.com/audrq/KeyKey'),
      ('Sorun bildir', 'https://github.com/audrq/KeyKey/issues'),
      ('Gizlilik bildirimi', 'https://audrq.github.io/KeyKey/gizlilik/'),
    ]) {
      testWidgets('"$title" tarayıcıda açılıyor', (tester) async {
        final links = RecordingWebLinks();
        await pumpKeyKey(
          tester,
          status: VaultOpen(service.newSession()),
          service: service,
          extraOverrides: [webLinksProvider.overrideWithValue(links)],
        );
        await tester.tap(find.byIcon(Icons.settings_outlined));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text(title), 200);
        await tester.ensureVisible(find.text(title));
        await tester.pumpAndSettle();
        await tester.tap(find.text(title));
        await tester.pumpAndSettle();

        expect(links.opened, [Uri.parse(url)]);
      });
    }

    testWidgets('İngilizce arayüzde gizlilik bildirimi İngilizce', (
      tester,
    ) async {
      final links = RecordingWebLinks();
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        locale: const Locale('en'),
        extraOverrides: [webLinksProvider.overrideWithValue(links)],
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Privacy policy'), 200);
      await tester.ensureVisible(find.text('Privacy policy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Privacy policy'));
      await tester.pumpAndSettle();

      expect(links.opened, [
        Uri.parse('https://audrq.github.io/KeyKey/privacy/'),
      ]);
    });

    testWidgets("sürüm satırı sahte API'nin döndürdüğü sürümü gösterir", (
      tester,
    ) async {
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        packages: FakeAppPackages(version: '1.2.3'),
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('1.2.3'), 200);
      expect(find.text('1.2.3'), findsOneWidget);
      expect(find.text('Sürüm'), findsOneWidget);
    });

    for (final (name, inset) in [
      ('hareketle gezinme', 24.0),
      ('üç düğmeli gezinme', 48.0),
    ]) {
      testWidgets('$name: son satır yüzen menünün üstünde kalıyor', (
        tester,
      ) async {
        // Android 15+ uygulamayı kenardan kenara çizer; sistem çubuğu kadar
        // boşluk alttan gelir.
        tester.view.padding = FakeViewPadding(
          bottom: inset * tester.view.devicePixelRatio,
        );
        addTearDown(tester.view.reset);
        await pumpSettings(tester);

        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -6000),
        );
        await tester.pumpAndSettle();

        final last = tester.getRect(
          find.ancestor(
            of: find.text('Lisanslar'),
            matching: find.byType(ListTile),
          ),
        );
        final pill = tester.getRect(find.byKey(GlassNavBar.pillKey));
        expect(last.bottom, lessThanOrEqualTo(pill.top));
      });
    }

    testWidgets('satırlarda simge kutusu, açılan satırlarda ok var', (
      tester,
    ) async {
      await pumpSettings(tester);
      Finder row(String text) =>
          find.ancestor(of: find.text(text), matching: find.byType(ListTile));
      for (final text in ['Ana parolayı değiştir', 'Şimdi kilitle']) {
        expect(
          find.descendant(of: row(text), matching: find.byType(KkIconBox)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(
        find.descendant(
          of: row('Ana parolayı değiştir'),
          matching: find.byIcon(Icons.chevron_right_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('satırlar aynı boyda', (tester) async {
      service.biometricSupportValue = BiometricSupport.available;
      await pumpSettings(tester);

      final heights = <double>{
        for (final text in [
          'Ana parolayı değiştir',
          'Parmak iziyle aç',
          'Şimdi kilitle',
        ])
          tester
              .getSize(
                find.ancestor(
                  of: find.text(text),
                  matching: find.byType(ListTile),
                ),
              )
              .height,
      };
      expect(heights, hasLength(1));
    });
  });

  group('parmak izi', () {
    testWidgets('cihazda yoksa ayar görünmüyor', (tester) async {
      service.biometricSupportValue = BiometricSupport.noHardware;
      await pumpSettings(tester);

      expect(find.text('Parmak iziyle aç'), findsNothing);
    });

    testWidgets('parmak izi kayıtlı değilse yönlendirme çıkıyor', (
      tester,
    ) async {
      service.biometricSupportValue = BiometricSupport.notEnrolled;
      await pumpSettings(tester);

      expect(find.textContaining('parmak izi ekle'), findsOneWidget);
      expect(biometricSwitch, findsNothing);
    });

    testWidgets('açılıp kapatılabiliyor', (tester) async {
      service
        ..biometricSupportValue = BiometricSupport.available
        ..nextBiometric = const BiometricSuccess(null);
      await pumpSettings(tester);

      await tester.tap(biometricSwitch);
      await tester.pumpAndSettle();
      expect(service.biometricEnabled, isTrue);
      expect(tester.widget<KkSwitchTile>(biometricSwitch).value, isTrue);

      await tester.tap(biometricSwitch);
      await tester.pumpAndSettle();
      expect(service.biometricEnabled, isFalse);
    });

    testWidgets('pencere açıkken ekran kapanırsa hata çıkmıyor', (
      tester,
    ) async {
      // Parmak izi penceresi açıkken uygulama arka plana gidip kilitlendi;
      // pencere sonra iptal döndü.
      final gate = service.biometricGate = Completer<void>();
      service.biometricSupportValue = BiometricSupport.available;
      await pumpSettings(tester);

      await tester.tap(biometricSwitch);
      await tester.pump();
      ProviderScope.containerOf(tester.element(biometricSwitch))
          .read(vaultControllerProvider.notifier)
          .lock();
      await tester.pumpAndSettle();
      expect(find.text('Tekrar hoş geldin'), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('vazgeçilirse kapalı kalıyor', (tester) async {
      service.biometricSupportValue = BiometricSupport.available;
      await pumpSettings(tester);

      await tester.tap(biometricSwitch);
      await tester.pumpAndSettle();

      expect(service.biometricPrompts, 1);
      expect(tester.widget<KkSwitchTile>(biometricSwitch).value, isFalse);
    });

    testWidgets('etkinleşmezse mesaj çıkıyor', (tester) async {
      service
        ..biometricSupportValue = BiometricSupport.available
        ..nextBiometric = const BiometricFailed();
      await pumpSettings(tester);

      await tester.tap(biometricSwitch);
      await tester.pumpAndSettle();

      expect(
        find.text('Parmak iziyle açma etkinleştirilemedi.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('ayarlar okunamazsa hata ve yeniden dene gösteriliyor', (
    tester,
  ) async {
    final settings = FakeSettingsRepository()
      ..loadErrors.addAll(List.filled(4, const FileSystemException('meşgul')));
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      settings: settings,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(KkLoadFailed), findsOneWidget);
    expect(
      find.text(
        'Kayıtlar okunamadı. Cihazın depolamasında geçici bir sorun olabilir.',
      ),
      findsOneWidget,
    );
    expect(find.text('Yeniden dene'), findsOneWidget);
    // Hata ekranı normal ekranın yerine geçmiyor; yalnızca ayar kaydını
    // isteyen satırlar kapalı kalıyor.
    final changePassword = find.text(
      'Ana parolayı değiştir',
      skipOffstage: false,
    );
    expect(changePassword, findsOneWidget);
    expect(
      find.text('Yeni kurtarma anahtarı', skipOffstage: false),
      findsOneWidget,
    );
    expect(find.text('Yedekten geri yükle', skipOffstage: false), findsWidgets);
    expect(
      tester.getTopLeft(find.byType(KkLoadFailed)).dy,
      lessThan(tester.getTopLeft(changePassword).dy),
    );
    expect(
      tester
          .widget<KkSwitchTile>(
            find.widgetWithText(
              KkSwitchTile,
              '2FA kodlarını göstermeden önce doğrula',
            ),
          )
          .onChanged,
      isNull,
    );

    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();

    expect(find.byType(KkLoadFailed), findsNothing);
    expect(find.text('2FA kodlarını göstermeden önce doğrula'), findsOneWidget);
  });

  testWidgets('şimdi kilitle kasayı kilitliyor', (tester) async {
    await pumpSettings(tester);

    await tester.scrollUntilVisible(find.text('Şimdi kilitle'), 100);
    await tester.ensureVisible(find.text('Şimdi kilitle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Şimdi kilitle'));
    await tester.pumpAndSettle();

    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
  });

  testWidgets('doğru mevcut parolayla parola değişiyor', (tester) async {
    await openChangePassword(tester);

    await submitChange(tester, current: FakeVaultService.correctPassword);

    expect(service.changedPassword, newPassword);
    expect(find.text('Ana parola değiştirildi.'), findsOneWidget);
    // Eski yedekler eski parolayla açılır; kullanıcıya söylenir.
    expect(find.textContaining('eski parolayla açılmaya devam eder'), findsOne);
    // Not açıkken parola artık değişti; düğme ikinci kez gönderemez.
    expect(
      tester
          .widget<FilledButton>(
            find.widgetWithText(FilledButton, 'Parolayı değiştir'),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Sonra'));
    await tester.pumpAndSettle();
    // Ayarlar ekranına dönüldü.
    expect(find.text('Ana parolayı değiştir'), findsOneWidget);
  });

  testWidgets('not açıkken kasa kilitlenirse kilit ekranı gelir', (
    tester,
  ) async {
    await openChangePassword(tester);
    await submitChange(tester, current: FakeVaultService.correctPassword);
    expect(find.text('Sonra'), findsOneWidget);

    ProviderScope.containerOf(tester.element(find.text('Sonra')))
        .read(vaultControllerProvider.notifier)
        .lock();
    await tester.pumpAndSettle();

    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('parola değişince oradan yeni yedek alınabiliyor', (
    tester,
  ) async {
    final documents = FakeDocumentFiles();
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      documents: documents,
      backups: FakeBackupService(),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ana parolayı değiştir'));
    await tester.pumpAndSettle();
    await submitChange(tester, current: FakeVaultService.correctPassword);

    await tester.tap(find.text('Yeni yedek al'));
    await tester.pumpAndSettle();
    expect(documents.saves, 1);
    expect(find.text('Ana parolayı değiştir'), findsOneWidget);
  });

  group('arka plan kilidi ve klavye', () {
    Future<FakeSettingsRepository> pumpWith(WidgetTester tester) async {
      final settings = FakeSettingsRepository();
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        settings: settings,
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      return settings;
    }

    testWidgets('arka planda kilitlenme süresi seçiliyor', (tester) async {
      final settings = await pumpWith(tester);
      final row = find.widgetWithText(ListTile, 'Arka planda kilitlenme');
      await tester.scrollUntilVisible(row, 100);
      expect(
        find.descendant(of: row, matching: find.text('Hemen')),
        findsOneWidget,
      );

      await tester.tap(row);
      await tester.pumpAndSettle();
      for (final option in ['Hemen', '30 saniye', '1 dakika']) {
        expect(find.widgetWithText(ListTile, option), findsWidgets);
      }
      await tester.tap(find.widgetWithText(ListTile, '30 saniye').last);
      await tester.pumpAndSettle();

      expect(settings.settings.backgroundLock, BackgroundLock.seconds30);
      expect(
        find.descendant(of: row, matching: find.text('30 saniye')),
        findsOneWidget,
      );
    });

    testWidgets('açıklama platformun arka plan kuralını anlatıyor', (
      tester,
    ) async {
      for (final (capabilities, shown, hidden) in [
        (
          PlatformCapabilities.android,
          'Başka bir uygulamaya geçip',
          'simge durumuna',
        ),
        (
          PlatformCapabilities.windows,
          'KeyKey gizlendikten sonra',
          'Başka bir uygulamaya geçip',
        ),
      ]) {
        await pumpKeyKey(
          tester,
          status: VaultOpen(service.newSession()),
          service: service,
          extraOverrides: [
            platformCapabilitiesProvider.overrideWithValue(capabilities),
          ],
        );
        await tester.tap(find.byIcon(Icons.settings_outlined));
        await tester.pumpAndSettle();
        final row = find.widgetWithText(ListTile, 'Arka planda kilitlenme');
        await tester.scrollUntilVisible(row, 100);
        await tester.tap(row);
        await tester.pumpAndSettle();
        expect(find.textContaining(shown), findsOneWidget);
        expect(find.textContaining(hidden), findsNothing);
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('pencere seçilmeden kapanırsa süre değişmiyor', (tester) async {
      final settings = await pumpWith(tester);
      final row = find.widgetWithText(ListTile, 'Arka planda kilitlenme');
      await tester.scrollUntilVisible(row, 100);
      await tester.tap(row);
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(settings.settings.backgroundLock, BackgroundLock.immediately);
    });

    testWidgets('normal klavye anahtarı kaydediliyor', (tester) async {
      final settings = await pumpWith(tester);
      final tile = find.widgetWithText(
        KkSwitchTile,
        'Gizli olmayan kutularda normal klavye',
      );
      await tester.scrollUntilVisible(tile, 100);
      expect(tester.widget<KkSwitchTile>(tile).value, isFalse);

      await tester.tap(tile);
      await tester.pumpAndSettle();
      expect(settings.settings.plainKeyboard, isTrue);
      expect(tester.widget<KkSwitchTile>(tile).value, isTrue);
    });
  });

  testWidgets('parola değişince otomatik yedek klasörüne de yazılıyor', (
    tester,
  ) async {
    const folder = AutoBackupFolder(uri: 'content://x/tree/K', name: 'K');
    final folders = FakeBackupFolders()..granted.add(folder.uri);
    final backups = FakeBackupService();
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      folders: folders,
      backups: backups,
      settings: FakeSettingsRepository(
        AppSettings.defaults.withAutoBackupFolder(folder),
      ),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ana parolayı değiştir'), 100);
    await tester.tap(find.text('Ana parolayı değiştir'));
    await tester.pumpAndSettle();
    await submitChange(tester, current: FakeVaultService.correctPassword);

    expect(folders.files[folder.uri], hasLength(1));
  });

  testWidgets('parola değişirken geri basılsa da otomatik yedek yazılıyor', (
    tester,
  ) async {
    const folder = AutoBackupFolder(uri: 'content://x/tree/K', name: 'K');
    final folders = FakeBackupFolders()..granted.add(folder.uri);
    final gate = service.changeGate = Completer<void>();
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      folders: folders,
      settings: FakeSettingsRepository(
        AppSettings.defaults.withAutoBackupFolder(folder),
      ),
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Ana parolayı değiştir'), 100);
    await tester.tap(find.text('Ana parolayı değiştir'));
    await tester.pumpAndSettle();
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), FakeVaultService.correctPassword);
    await tester.enterText(fields.at(1), newPassword);
    await tester.enterText(fields.at(2), newPassword);
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Parolayı değiştir'));
    await tester.pump();
    await tester.tap(find.byTooltip('Geri'));
    await tester.pump(const Duration(milliseconds: 500));

    gate.complete();
    await tester.pumpAndSettle();

    expect(service.changedPassword, newPassword);
    expect(folders.files[folder.uri], hasLength(1));
  });

  testWidgets(
    'parola değişirken geri basılsa da ekran kalıyor ve sonucu söylüyor',
    (tester) async {
      final gate = service.changeGate = Completer<void>();
      await openChangePassword(tester);
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), FakeVaultService.correctPassword);
      await tester.enterText(fields.at(1), newPassword);
      await tester.enterText(fields.at(2), newPassword);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Parolayı değiştir'));
      await tester.pump();

      // Düğme dönerken pumpAndSettle süreyi ileri sarar ve kasayı kilitler;
      // birkaç kare yeter.
      await tester.tap(find.byTooltip('Geri'));
      await tester.pump(const Duration(milliseconds: 500));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 500));
      gate.complete();
      await tester.pumpAndSettle();

      expect(service.changedPassword, newPassword);
      expect(find.text('Ana parola değiştirildi.'), findsOneWidget);
      expect(
        find.textContaining('eski parolayla açılmaya devam eder'),
        findsOne,
      );
    },
  );

  testWidgets('kilitte yazılan parolalar alanlardan hemen siliniyor', (
    tester,
  ) async {
    // Arka planda kare çizilmez; ekran ancak öne gelince kapanır. Parolalar
    // o ana kadar alanlarda kalmamalı.
    await openChangePassword(tester);
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), FakeVaultService.correctPassword);
    await tester.enterText(fields.at(1), newPassword);
    await tester.enterText(fields.at(2), newPassword);
    final controllers = [
      for (var i = 0; i < 3; i++)
        tester.widget<TextField>(fields.at(i)).controller!,
    ];

    ProviderScope.containerOf(tester.element(fields.first))
        .read(vaultControllerProvider.notifier)
        .lock();

    expect(controllers.map((c) => c.text), everyElement(isEmpty));
    await tester.pumpAndSettle();
  });

  testWidgets('mevcut parola yanlışsa değişmiyor', (tester) async {
    await openChangePassword(tester);

    await submitChange(tester, current: 'yanlis-parola-99');

    expect(service.changedPassword, isNull);
    expect(find.text('Parola yanlış.'), findsOneWidget);
    expect(find.text('Ana parolayı değiştir'), findsOneWidget);
  });

  testWidgets('kısa yeni parolayla düğme kapalı', (tester) async {
    await openChangePassword(tester);

    final fields = find.byType(TextField);
    await tester.enterText(fields.at(0), FakeVaultService.correctPassword);
    await tester.enterText(fields.at(1), 'kisa');
    await tester.enterText(fields.at(2), 'kisa');
    await tester.pump();

    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Parolayı değiştir'),
    );
    expect(button.onPressed, isNull);
  });

  group('otomatik doldurma kurulumu', () {
    Future<FakeAutofillSetup> pumpWith(
      WidgetTester tester,
      AutofillSetupState state, {
      List<BlockedApp> blocked = const [],
    }) async {
      final setup = FakeAutofillSetup(state)..blocked.addAll(blocked);
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        autofillSetup: setup,
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      // Bölüm yedekleme girişlerinin altında; ekrana kaydırılır.
      await tester.scrollUntilVisible(find.text('Doldurma servisi'), 300);
      // Satır cam başlığın altında kalmasın diye ortaya getirilir.
      await Scrollable.ensureVisible(
        tester.element(find.text('Doldurma servisi')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      return setup;
    }

    testWidgets('kapalıysa söylüyor ve sistem ayarını açıyor', (tester) async {
      final setup = await pumpWith(
        tester,
        const AutofillSetupState(supported: true, enabled: false),
      );

      expect(find.text("Kapalı. Dokun ve KeyKey'i seç."), findsOneWidget);
      expect(find.text("Chrome'da otomatik doldurma"), findsNothing);
      await tester.tap(find.text('Doldurma servisi'));
      await tester.pump();
      expect(setup.opened, ['autofill']);
    });

    testWidgets('KeyKey seçiliyse ve Chrome yeniyse Chrome bağlantısı var', (
      tester,
    ) async {
      final setup = await pumpWith(
        tester,
        const AutofillSetupState(
          supported: true,
          enabled: true,
          chromeMajorVersion: 145,
        ),
      );

      expect(find.text('KeyKey seçili.'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text("Chrome'da otomatik doldurma"),
        100,
      );
      expect(find.textContaining('yeniden başlat'), findsOneWidget);
      await tester.tap(find.text("Chrome'da otomatik doldurma"));
      await tester.pump();
      expect(setup.opened, ['chrome']);
    });

    testWidgets('Chrome eskiyse güncellemesi söyleniyor, bağlantı yok', (
      tester,
    ) async {
      final setup = await pumpWith(
        tester,
        const AutofillSetupState(
          supported: true,
          enabled: true,
          chromeMajorVersion: 133,
        ),
      );

      await tester.scrollUntilVisible(
        find.textContaining("Chrome'u güncelle"),
        100,
      );
      expect(find.textContaining('sürüm 133'), findsOneWidget);
      await tester.tap(find.text("Chrome'da otomatik doldurma"));
      await tester.pump();
      expect(setup.opened, isEmpty);
    });

    testWidgets('önerilmeyen uygulama yoksa satırı da yok', (tester) async {
      await pumpWith(
        tester,
        const AutofillSetupState(supported: true, enabled: true),
      );

      expect(find.text('Önerilmeyen uygulamalar'), findsNothing);
    });

    testWidgets('önerilmeyen uygulamalar yeniden önerilebiliyor', (
      tester,
    ) async {
      final setup = await pumpWith(
        tester,
        const AutofillSetupState(supported: true, enabled: true),
        blocked: [
          BlockedApp(packageName: 'com.zhiliaoapp.musically', label: 'TikTok'),
          BlockedApp(packageName: 'org.example.app'),
        ],
      );

      await tester.scrollUntilVisible(
        find.text('Önerilmeyen uygulamalar'),
        100,
      );
      await Scrollable.ensureVisible(
        tester.element(find.text('Önerilmeyen uygulamalar')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      expect(find.text('2 uygulama'), findsOneWidget);
      await tester.tap(find.text('Önerilmeyen uygulamalar'));
      await tester.pumpAndSettle();

      expect(find.text('TikTok'), findsOneWidget);
      await tester.tap(find.text('Yeniden öner').first);
      await tester.pumpAndSettle();
      expect(find.text('TikTok'), findsNothing);
      expect(setup.blocked.map((app) => app.packageName), ['org.example.app']);

      await tester.tap(find.text('Yeniden öner'));
      await tester.pumpAndSettle();
      expect(find.text('Bütün uygulamalarda öneriliyor.'), findsOneWidget);

      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      // Ayarlar'a dönünce liste yeniden okunur; boşsa satır kalkar.
      expect(find.text('Önerilmeyen uygulamalar'), findsNothing);
    });

    testWidgets('passkey sağlayıcısı satırı yoksa görünmüyor', (tester) async {
      await pumpWith(
        tester,
        const AutofillSetupState(supported: true, enabled: true),
      );

      expect(find.text('Passkey sağlayıcısı'), findsNothing);
    });

    testWidgets('passkey sağlayıcısı satırı sistem ayarını açıyor', (
      tester,
    ) async {
      final setup = await pumpWith(
        tester,
        const AutofillSetupState(
          supported: true,
          enabled: true,
          passkeysSupported: true,
        ),
      );

      await tester.scrollUntilVisible(find.text('Passkey sağlayıcısı'), 100);
      await Scrollable.ensureVisible(
        tester.element(find.text('Passkey sağlayıcısı')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('tercih edilen hizmet'), findsOneWidget);
      await tester.tap(find.text('Passkey sağlayıcısı'));
      await tester.pump();
      expect(setup.opened, ['credentialProvider']);
    });

    testWidgets('ayar açılamazsa söylüyor', (tester) async {
      final setup = FakeAutofillSetup()..canOpen = false;
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        autofillSetup: setup,
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Doldurma servisi'), 300);
      // Satır cam başlığın altında kalmasın diye ortaya getirilir.
      await Scrollable.ensureVisible(
        tester.element(find.text('Doldurma servisi')),
        alignment: 0.5,
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Doldurma servisi'));
      await tester.pump();
      expect(find.text('Ayar açılamadı.'), findsOneWidget);
    });

    testWidgets('desteklenmiyorsa bunu söylüyor', (tester) async {
      await pumpWith(
        tester,
        const AutofillSetupState(supported: false, enabled: false),
      );

      expect(
        find.text('Bu cihaz otomatik doldurmayı desteklemiyor.'),
        findsOneWidget,
      );
    });
  });

  testWidgets('2FA kodu kopyalama ayarı kapatılıp açılabiliyor', (
    tester,
  ) async {
    final settings = FakeSettingsRepository();
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      settings: settings,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final copySwitch = find.widgetWithText(
      KkSwitchTile,
      'Doldurduktan sonra 2FA kodunu kopyala',
    );
    await tester.scrollUntilVisible(copySwitch, 100);
    await tester.ensureVisible(copySwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<KkSwitchTile>(copySwitch).value, isTrue);
    await tester.tap(copySwitch);
    await tester.pumpAndSettle();
    expect(settings.settings.autofillCopyOtp, isFalse);
    expect(tester.widget<KkSwitchTile>(copySwitch).value, isFalse);
  });

  testWidgets('site doğrulama ayarı kapalı başlıyor ve açılabiliyor', (
    tester,
  ) async {
    final settings = FakeSettingsRepository();
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      settings: settings,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();

    final verifySwitch = find.widgetWithText(
      KkSwitchTile,
      'Uygulamanın sitesini internetten doğrula',
    );
    await tester.scrollUntilVisible(verifySwitch, 100);
    await tester.ensureVisible(verifySwitch);
    await tester.pumpAndSettle();
    expect(tester.widget<KkSwitchTile>(verifySwitch).value, isFalse);
    await tester.tap(verifySwitch);
    await tester.pumpAndSettle();
    expect(settings.settings.autofillVerifySites, isTrue);
    expect(tester.widget<KkSwitchTile>(verifySwitch).value, isTrue);
  });

  group('tema', () {
    late _RecordingThemeStore store;

    setUp(() => store = _RecordingThemeStore());

    Future<void> pumpWithTheme(WidgetTester tester) async {
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        extraOverrides: [themePreferenceStoreProvider.overrideWithValue(store)],
      );
      await tester.tap(find.byIcon(Icons.settings_outlined));
      await tester.pumpAndSettle();
    }

    Finder themeRow() => find.widgetWithText(ListTile, 'Tema');

    /// Satırı listenin ortasına getirir; altta yüzen menünün arkasında
    /// kalmasın.
    Future<void> showThemeRow(WidgetTester tester) async {
      await tester.scrollUntilVisible(themeRow(), 200);
      Scrollable.ensureVisible(tester.element(themeRow()), alignment: 0.5);
      await tester.pumpAndSettle();
    }

    Finder option(String name) => find.descendant(
      of: find.byType(BottomSheet),
      matching: find.widgetWithText(ListTile, name),
    );

    ThemeMode appThemeMode(WidgetTester tester) =>
        tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode!;

    testWidgets('Görünüm grubunda Tema satırı seçili temayı gösterir', (
      tester,
    ) async {
      await pumpWithTheme(tester);
      await showThemeRow(tester);
      expect(find.widgetWithText(KkSection, 'Görünüm'), findsOneWidget);
      expect(
        find.descendant(of: themeRow(), matching: find.text('Sistem')),
        findsOneWidget,
      );
    });

    testWidgets('Koyu seçilince uygulanır, satırda yazar ve saklanır', (
      tester,
    ) async {
      await pumpWithTheme(tester);
      await showThemeRow(tester);
      await tester.tap(themeRow());
      await tester.pumpAndSettle();
      for (final name in ['Sistem', 'Açık', 'Koyu']) {
        expect(option(name), findsOneWidget);
      }
      expect(
        find.descendant(
          of: option('Sistem'),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );

      await tester.tap(option('Koyu'));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(appThemeMode(tester), ThemeMode.dark);
      expect(
        find.descendant(of: themeRow(), matching: find.text('Koyu')),
        findsOneWidget,
      );
      expect(store.written, [ThemeMode.dark]);
    });

    testWidgets('pencere seçmeden kapatılırsa tema değişmez', (tester) async {
      await pumpWithTheme(tester);
      await showThemeRow(tester);
      await tester.tap(themeRow());
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tester.tapAt(const Offset(20, 20));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(appThemeMode(tester), ThemeMode.system);
      expect(store.written, isEmpty);
    });
  });
}

class _RecordingThemeStore implements ThemePreferenceStore {
  final written = <ThemeMode>[];

  @override
  Future<void> write(ThemeMode mode) async => written.add(mode);
}
