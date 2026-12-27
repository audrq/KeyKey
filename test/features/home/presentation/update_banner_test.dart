import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/web_links.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/update_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../../support/fake_desktop_api.dart';
import '../../../support/fake_update_source.dart';
import '../../../support/fake_vault_service.dart';

/// Ana sayfanın güncelleme şeridi ve Ayarlar → Hakkında'daki denetim
/// (resources/docs/masaustu-doldurma.md, "Güncelleme").
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeUpdateSource source;
  late FakeDesktopApi api;
  late RecordingWebLinks links;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    source = FakeUpdateSource()..next = releaseOf('1.19.0');
    api = FakeDesktopApi();
    links = RecordingWebLinks();
  });

  Future<ProviderContainer> open(
    WidgetTester tester, {
    String location = AppRoutes.home,
    Locale locale = const Locale('tr'),
    PlatformCapabilities capabilities = PlatformCapabilities.windows,
  }) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      location: location,
      locale: locale,
      logins: FakeLoginRepository(
        items: [
          FakeLoginRepository.item(const LoginContent(name: 'Steam'), id: 1),
        ],
      ),
      extraOverrides: [
        webLinksProvider.overrideWithValue(links),
        platformCapabilitiesProvider.overrideWithValue(capabilities),
        desktopBridgeProvider.overrideWithValue(
          DesktopBridge(api, listen: false),
        ),
        updateSourceProvider.overrideWith((ref) async => source),
        updateDownloadDirectoryProvider.overrideWithValue(
          () async => Directory('guncelleme'),
        ),
      ],
    );
    return ProviderScope.containerOf(
      tester.element(find.byType(MaterialApp).first),
    );
  }

  Future<void> found(WidgetTester tester, ProviderContainer c) async {
    await c.read(updateControllerProvider.notifier).checkNow();
    await tester.pumpAndSettle();
  }

  testWidgets('yeni sürüm şeritte görünür', (tester) async {
    final c = await open(tester);
    expect(find.text('KeyKey 1.19.0 çıktı'), findsNothing);
    await found(tester, c);
    expect(find.text('KeyKey 1.19.0 çıktı'), findsOneWidget);
    await tester.tap(find.text('Yenilikler'));
    await tester.pumpAndSettle();
    expect(links.opened, [Uri.parse('https://audrqq.com/keykey/yenilikler/')]);
  });

  testWidgets('İngilizce şerit İngilizce yenilikleri açar', (tester) async {
    final c = await open(tester, locale: const Locale('en'));
    await found(tester, c);
    await tester.tap(find.text("What's new"));
    await tester.pumpAndSettle();
    expect(links.opened, [
      Uri.parse('https://audrqq.com/keykey/en/whats-new/'),
    ]);
  });

  testWidgets('kapatınca şerit gider, sürüm atlanır', (tester) async {
    final c = await open(tester);
    await found(tester, c);
    await tester.tap(find.byTooltip('Bu sürümü atla'));
    await tester.pumpAndSettle();
    expect(find.text('KeyKey 1.19.0 çıktı'), findsNothing);
    expect(c.read(desktopSettingsProvider).value?.skippedVersion, '1.19.0');
  });

  testWidgets('Kur önce onay ister, onaylanınca kurucu başlar', (tester) async {
    final c = await open(tester);
    await found(tester, c);
    await tester.tap(find.widgetWithText(FilledButton, 'Kur'));
    await tester.pumpAndSettle();
    expect(find.textContaining('kapanıp yeniden açılacak'), findsOneWidget);
    expect(source.downloads, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Kur ve yeniden aç'));
    await tester.pumpAndSettle();
    expect(source.downloads.single.version, '1.19.0');
    expect(
      api.calls.where((call) => call.startsWith('launchInstallerAndExit')),
      hasLength(1),
    );
    expect(c.read(vaultControllerProvider), isA<VaultLocked>());
  });

  testWidgets('Hakkında: anahtar ve Şimdi denetle', (tester) async {
    final c = await open(tester, location: AppRoutes.settings);
    expect(find.text('Güncellemeleri denetle'), findsOneWidget);
    await tester.tap(find.text('Güncellemeleri denetle'));
    await tester.pumpAndSettle();
    expect(c.read(desktopSettingsProvider).value?.checkUpdates, isFalse);

    source.next = null;
    await tester.tap(find.text('Şimdi denetle'));
    await tester.pumpAndSettle();
    expect(find.text('KeyKey güncel'), findsOneWidget);
    expect(source.latestCalls, 1);
  });

  testWidgets('Store paketinde denetim satırları yok', (tester) async {
    await open(
      tester,
      location: AppRoutes.settings,
      capabilities: PlatformCapabilities.windows.packaged(),
    );
    expect(find.text('Güncellemeleri denetle'), findsNothing);
    expect(find.text('Şimdi denetle'), findsNothing);
  });
}
