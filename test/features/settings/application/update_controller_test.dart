import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/release_client.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/terms_controller.dart';
import 'package:keykey/features/settings/application/update_controller.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../../support/fake_desktop_api.dart';
import '../../../support/fake_update_source.dart';
import '../../../support/fake_vault_service.dart';

void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeUpdateSource source;
  late FakeDesktopApi api;
  late DateTime now;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    source = FakeUpdateSource()..next = releaseOf('1.26.1');
    api = FakeDesktopApi();
    now = DateTime.utc(2026, 12, 8, 10);
  });

  Future<ProviderContainer> containerWith({
    DesktopSettings settings = const DesktopSettings(),
    PlatformCapabilities capabilities = PlatformCapabilities.windows,
    bool termsAccepted = true,
  }) async {
    final container = ProviderContainer(
      overrides: [
        initialTermsAcceptedProvider.overrideWithValue(termsAccepted),
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        platformCapabilitiesProvider.overrideWithValue(capabilities),
        desktopBridgeProvider.overrideWithValue(
          DesktopBridge(api, listen: false),
        ),
        updateSourceProvider.overrideWith((ref) async => source),
        updateClockProvider.overrideWithValue(() => now),
        updateStartDelayProvider.overrideWithValue(null),
        updateDownloadDirectoryProvider.overrideWithValue(
          () async => Directory('guncelleme'),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(desktopSettingsProvider.future);
    await container
        .read(desktopSettingsProvider.notifier)
        .change((_) => settings);
    return container;
  }

  UpdateController controller(ProviderContainer c) =>
      c.read(updateControllerProvider.notifier);

  test('ayar kapalıyken istek atılmaz', () async {
    final c = await containerWith(
      settings: const DesktopSettings(checkUpdates: false),
    );
    await controller(c).checkIfDue();
    expect(source.latestCalls, 0);
    expect(c.read(updateControllerProvider).available, isNull);
  });

  test('koşullar (sürüm 7) kabul edilmeden istek atılmaz', () async {
    final c = await containerWith(termsAccepted: false);
    await controller(c).checkIfDue();
    expect(source.latestCalls, 0);
    await c.read(termsAcceptedProvider.notifier).accept();
    await controller(c).checkIfDue();
    expect(source.latestCalls, 1);
  });

  test('Store paketinde hiç istek atılmaz', () async {
    final c = await containerWith(
      capabilities: PlatformCapabilities.windows.packaged(),
    );
    await controller(c).checkIfDue();
    expect(source.latestCalls, 0);
  });

  test('24 saat dolmadan istek atılmaz, dolunca atılır', () async {
    final c = await containerWith(
      settings: DesktopSettings(
        lastUpdateCheck: now.subtract(const Duration(hours: 23)),
      ),
    );
    await controller(c).checkIfDue();
    expect(source.latestCalls, 0);
    now = now.add(const Duration(hours: 2));
    await controller(c).checkIfDue();
    expect(source.latestCalls, 1);
    expect(c.read(updateControllerProvider).available?.version, '1.26.1');
    expect(c.read(desktopSettingsProvider).value?.lastUpdateCheck, now);
  });

  test('saat geri alınmışsa denetlenir', () async {
    final c = await containerWith(
      settings: DesktopSettings(
        lastUpdateCheck: now.add(const Duration(days: 3)),
      ),
    );
    await controller(c).checkIfDue();
    expect(source.latestCalls, 1);
  });

  test('atlanan sürümde şerit yok; kapatmak sürümü atlar', () async {
    final c = await containerWith(
      settings: const DesktopSettings(skippedVersion: '1.26.1'),
    );
    await controller(c).checkIfDue();
    expect(c.read(updateControllerProvider).available, isNull);

    source.next = releaseOf('1.26.2');
    await controller(c).checkNow();
    expect(c.read(updateControllerProvider).available?.version, '1.26.2');
    await controller(c).skip();
    expect(c.read(updateControllerProvider).available, isNull);
    expect(c.read(desktopSettingsProvider).value?.skippedVersion, '1.26.2');
  });

  test('ağ hatası sessizce geçer', () async {
    source.error = const UpdateException('bağlantı');
    final c = await containerWith();
    await controller(c).checkIfDue();
    expect(c.read(updateControllerProvider).available, isNull);
    expect(await controller(c).checkNow(), UpdateCheckResult.failed);
  });

  test('kur: indirir, kasayı kilitler, kurucuyu başlatır', () async {
    final c = await containerWith();
    await controller(c).checkIfDue();
    await controller(c).install();
    expect(source.downloads.single.version, '1.26.1');
    expect(
      source.downloads.single.installerUrl,
      Uri.parse(
        'https://audrqq.com/keykey/indir/KeyKey-1.26.1-windows-x64-kurulum.exe',
      ),
    );
    expect(c.read(vaultControllerProvider), isA<VaultLocked>());
    expect(
      api.calls.where((call) => call.startsWith('launchInstallerAndExit')),
      hasLength(1),
    );
  });
}
