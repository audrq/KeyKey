import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/core/platform/app_packages.dart';
import 'package:keykey/core/platform/browser_link.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/web_links.dart';
import 'package:keykey/features/autofill/data/never_save_sites.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../../support/fake_browser_api.dart';
import '../../../support/fake_desktop_api.dart';
import '../../../support/fake_vault_service.dart';

/// Ayarlar → Otomatik doldurma (Windows): resources/docs/masaustu-doldurma.md,
/// "Ayarlar → Otomatik doldurma (Windows)".
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeDesktopApi api;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    api = FakeDesktopApi();
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    PlatformCapabilities capabilities = PlatformCapabilities.windows,
    BrowserLink? browser,
    WebLinks? links,
    File? neverFile,
    String appVersion = '1.23.0',
  }) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      location: AppRoutes.settings,
      extraOverrides: [
        platformCapabilitiesProvider.overrideWithValue(capabilities),
        if (capabilities.quickFill)
          desktopBridgeProvider.overrideWithValue(
            DesktopBridge(api, listen: false),
          ),
        if (browser != null) browserLinkProvider.overrideWithValue(browser),
        if (links != null) webLinksProvider.overrideWithValue(links),
        if (neverFile != null)
          neverSaveSitesFileProvider.overrideWithValue(neverFile),
        appVersionProvider.overrideWith((ref) async => appVersion),
      ],
    );
    return ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp).first),
    );
  }

  DesktopSettings settingsOf(ProviderContainer container) =>
      container.read(desktopSettingsProvider).requireValue;

  Future<void> press(WidgetTester tester, List<LogicalKeyboardKey> keys) async {
    for (final key in keys) {
      await tester.sendKeyDownEvent(key);
    }
    for (final key in keys.reversed) {
      await tester.sendKeyUpEvent(key);
    }
    await tester.pumpAndSettle();
  }

  testWidgets("Windows'ta bölüm görünür", (tester) async {
    await open(tester);
    expect(find.text('Kısayolla doldurma'), findsOneWidget);
    expect(find.text('Ctrl+Shift+L'), findsOneWidget);
    expect(find.text('Windows açılınca başlat'), findsOneWidget);
  });

  testWidgets(
    'otomatik kilit: varsayılan "gizlenince", süre seçilince arka plan '
    'ayarı gizlenir',
    (tester) async {
      final container = await open(tester);
      expect(find.text('Otomatik kilit'), findsOneWidget);
      expect(find.text('KeyKey gizlenince'), findsOneWidget);
      expect(find.text('Arka planda kilitlenme'), findsOneWidget);
      await tester.tap(find.text('Otomatik kilit'));
      await tester.pumpAndSettle();
      // Seçenekler: önerilen ilk sırada, süreler kısadan uzuna.
      expect(find.text('KeyKey gizlenince (önerilen)'), findsOneWidget);
      await tester.tap(find.text('Gizlendikten 15 dakika sonra'));
      await tester.pumpAndSettle();
      expect(settingsOf(container).lock, DesktopLock.idle15);
      expect(find.text('15 dk sonra'), findsOneWidget);
      expect(find.text('Arka planda kilitlenme'), findsNothing);
    },
  );

  testWidgets('otomatik kilidin (i) düğmesi iki seçeneği anlatır', (
    tester,
  ) async {
    await open(tester);
    final row = find.widgetWithText(ListTile, 'Otomatik kilit');
    await tester.tap(
      find.descendant(of: row, matching: find.byIcon(Icons.info_outline)),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Ctrl+Shift+L ile'), findsOneWidget);
    expect(
      find.textContaining('bilgisayarı kullanıyor olsan da'),
      findsOneWidget,
    );
  });

  testWidgets("Android'de bölüm yok", (tester) async {
    await open(tester, capabilities: PlatformCapabilities.android);
    expect(find.text('Kısayolla doldurma'), findsNothing);
    expect(find.text('Otomatik kilit'), findsNothing);
  });

  testWidgets('Store paketinde "Windows açılınca başlat" yok', (tester) async {
    await open(tester, capabilities: PlatformCapabilities.windows.packaged());
    expect(find.text('Kısayolla doldurma'), findsOneWidget);
    expect(find.text('Windows açılınca başlat'), findsNothing);
  });

  testWidgets('anahtarlar ayarı değiştirir', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('Kapatınca bildirim alanında çalış'));
    await tester.pumpAndSettle();
    expect(settingsOf(container).closeToTray, isFalse);
    await tester.tap(find.text('Windows açılınca başlat'));
    await tester.pumpAndSettle();
    expect(settingsOf(container).runAtStartup, isTrue);
    await tester.tap(find.text('Yavaş yaz'));
    await tester.pumpAndSettle();
    expect(settingsOf(container).typingSpeed, TypingSpeed.slow);
  });

  testWidgets('Ctrl+Alt+K kaydedilemez', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('Ctrl+Shift+L'));
    await tester.pumpAndSettle();
    await press(tester, [
      LogicalKeyboardKey.controlLeft,
      LogicalKeyboardKey.altLeft,
      LogicalKeyboardKey.keyK,
    ]);
    expect(find.text('Ctrl+Alt+K'), findsOneWidget);
    expect(find.textContaining('AltGr'), findsOneWidget);
    final save = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Kaydet'),
    );
    expect(save.onPressed, isNull);
    expect(settingsOf(container).hotkey, Hotkey.defaults);
  });

  testWidgets('yeni kısayol kaydedilir', (tester) async {
    final container = await open(tester);
    await tester.tap(find.text('Ctrl+Shift+L'));
    await tester.pumpAndSettle();
    await press(tester, [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.keyK,
    ]);
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(
      settingsOf(container).hotkey,
      const Hotkey(modifiers: Hotkey.win | Hotkey.shift, virtualKey: 0x4B),
    );
    expect(find.text('Win+Shift+K'), findsOneWidget);
  });

  testWidgets('Windows kaydedemezse hata gösterilir, eski kısayol kalır', (
    tester,
  ) async {
    final container = await open(tester);
    await tester.tap(find.text('Ctrl+Shift+L'));
    await tester.pumpAndSettle();
    await press(tester, [
      LogicalKeyboardKey.metaLeft,
      LogicalKeyboardKey.shiftLeft,
      LogicalKeyboardKey.keyK,
    ]);
    api
      ..registerResult = false
      ..calls.clear();
    await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
    await tester.pumpAndSettle();
    expect(find.textContaining('kaydedemedi'), findsOneWidget);
    expect(settingsOf(container).hotkey, Hotkey.defaults);
    expect(api.calls, ['registerHotkey(12,75)', 'registerHotkey(6,76)']);
  });

  testWidgets('Tarayıcı eklentisi: köprü yoksa satır yok', (tester) async {
    await open(tester);
    expect(find.text('Tarayıcı eklentisi'), findsNothing);
  });

  testWidgets('Tarayıcı eklentisi Mozilla mağaza sayfasını açar', (
    tester,
  ) async {
    final links = RecordingWebLinks();
    await open(
      tester,
      browser: BrowserLink(FakeBrowserApi(), listen: false),
      links: links,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tarayıcı eklentisi'));
    await tester.pumpAndSettle();
    expect(links.opened, [
      Uri.parse(
        'https://addons.mozilla.org/firefox/addon/keykey-password-manager/',
      ),
    ]);
  });

  testWidgets('Tarayıcı eklentisi: bağlı değil, bağlanınca sürüm', (
    tester,
  ) async {
    final browser = FakeBrowserApi();
    final link = BrowserLink(browser, listen: false);
    await open(tester, browser: link, appVersion: '1.20.0');
    await tester.pumpAndSettle();
    expect(find.text('Tarayıcı eklentisi'), findsOneWidget);
    expect(find.text('Bağlı değil · kurmak için dokun'), findsOneWidget);
    link
      ..onConnection(1, true)
      ..onMessage(1, '{"v":1,"type":"hello","version":"1.20.0"}');
    await tester.pumpAndSettle();
    expect(find.text('Bağlı · sürüm 1.20.0'), findsOneWidget);
  });

  testWidgets('Tarayıcı eklentisi: başlatılamazsa (Store sürümü) satır yok', (
    tester,
  ) async {
    final browser = FakeBrowserApi()..startResult = false;
    await open(tester, browser: BrowserLink(browser, listen: false));
    await tester.pumpAndSettle();
    expect(find.text('Tarayıcı eklentisi'), findsNothing);
  });

  // Faz 9: kaydetme önerisi. Tasarım: resources/docs/sifre-kaydetme.md.
  testWidgets('kaydetme önerisi anahtarı ayarı değiştirir', (tester) async {
    final link = BrowserLink(FakeBrowserApi(), listen: false);
    final container = await open(tester, browser: link);
    await tester.pumpAndSettle();
    expect(settingsOf(container).offerSave, isTrue);
    await tester.tap(find.text('Yeni şifreleri kaydetmeyi öner'));
    await tester.pumpAndSettle();
    expect(settingsOf(container).offerSave, isFalse);
  });

  /// Gerçek dosya G/Ç'si sahte saatte ilerlemez: [done] doğru olana dek
  /// çerçeve çekilir ve gerçek zamanda kısa beklenir. Sabit bekleme yükte
  /// yetmediği için koşul beklenir; süre aşılırsa test açık mesajla düşer.
  Future<void> settleUntil(
    WidgetTester tester,
    FutureOr<bool> Function() done, {
    String what = 'beklenen durum',
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final deadline = DateTime.now().add(timeout);
    while (true) {
      await tester.pump(const Duration(milliseconds: 50));
      final ok = await tester.runAsync(() async => await done());
      if (ok ?? false) break;
      if (DateTime.now().isAfter(deadline)) {
        fail('$what ${timeout.inSeconds} sn içinde gerçekleşmedi');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
    }
    await tester.pumpAndSettle();
  }

  testWidgets('sorulmayacak siteler listelenir ve silinir', (tester) async {
    final dir = Directory.systemTemp.createTempSync('sorma');
    addTearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // Windows dosyayı hâlâ tutuyor olabilir; geçici klasör kalır.
      }
    });
    final file = File('${dir.path}/sorulmayacak.bin');
    final sites = NeverSaveSites(file, api);
    await tester.runAsync(() async {
      await sites.add('github.com');
      await sites.add('gitlab.com');
    });
    final link = BrowserLink(FakeBrowserApi(), listen: false);
    await open(tester, browser: link, neverFile: file);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Sorulmayacak siteler'));
    await settleUntil(
      tester,
      () =>
          find.text('github.com').evaluate().isNotEmpty &&
          find.text('gitlab.com').evaluate().isNotEmpty,
      what: 'iki sitenin listelenmesi',
    );
    expect(find.text('github.com'), findsOneWidget);
    expect(find.text('gitlab.com'), findsOneWidget);
    await tester.tap(find.byTooltip('github.com sitesini listeden çıkar'));
    await settleUntil(tester, () async {
      final kalan = await sites.read();
      return kalan.length == 1 && kalan.contains('gitlab.com');
    }, what: 'silme yazımının diske inmesi');
    expect(await tester.runAsync(sites.read), {'gitlab.com'});
    await settleUntil(
      tester,
      () => find.text('github.com').evaluate().isEmpty,
      what: 'silinen sitenin listeden kalkması',
    );
    expect(find.text('github.com'), findsNothing);
  });

  testWidgets('eklenti uygulamadan eskiyse uyarı, aynıysa yok', (tester) async {
    final link = BrowserLink(FakeBrowserApi(), listen: false);
    await open(tester, browser: link);
    link
      ..onConnection(1, true)
      ..onMessage(1, '{"v":1,"type":"hello","version":"1.22.0"}');
    await tester.pumpAndSettle();
    expect(
      find.text('Eski sürüm 1.22.0 · güncellemek için dokun'),
      findsOneWidget,
    );
    link.onMessage(1, '{"v":1,"type":"hello","version":"1.23.0"}');
    await tester.pumpAndSettle();
    expect(find.text('Bağlı · sürüm 1.23.0'), findsOneWidget);
  });
}
