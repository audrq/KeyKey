import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/unlock_prompt.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_desktop_api.dart';
import '../../support/fake_vault_service.dart';

/// Windows'ta Hello kasa kendiliğinden kilitlenince ekrana çıkmaz; kullanıcı
/// KeyKey'i kullanmak isteyince sorulur (proje sahibi, 2026-12-08): açılışta,
/// pencere açılınca, kısayolla doldururken.
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeDesktopApi api;
  late DesktopBridge bridge;

  setUpAll(() async => sodium = await SodiumSumoInit.init());

  setUp(() {
    service = FakeVaultService(sodium)
      ..biometricSupportValue = BiometricSupport.available
      ..biometricEnabled = true
      ..nextBiometric = const BiometricCancelled();
    api = FakeDesktopApi();
    bridge = DesktopBridge(api, listen: false);
  });

  Future<void> pump(
    WidgetTester tester, {
    required VaultStatus status,
    bool background = false,
  }) async {
    await pumpKeyKey(
      tester,
      status: status,
      service: service,
      extraOverrides: [
        platformCapabilitiesProvider.overrideWithValue(
          PlatformCapabilities.windows,
        ),
        lockClockProvider.overrideWithValue(FakeLockClock()),
        desktopBridgeProvider.overrideWithValue(bridge),
        desktopSettingsProvider.overrideWith(
          () => FixedDesktopSettings(const DesktopSettings()),
        ),
        startedInBackgroundProvider.overrideWithValue(background),
      ],
    );
    await tester.pumpAndSettle();
  }

  Future<void> lockNow(WidgetTester tester) async {
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    container.read(vaultControllerProvider.notifier).lock();
    await tester.pumpAndSettle();
  }

  testWidgets('açılışta Hello bir kez kendiliğinden sorulur', (tester) async {
    await pump(tester, status: VaultLocked(service.header));
    expect(service.biometricPrompts, 1);
  });

  testWidgets('Windows açılırken arka planda başlayınca sorulmaz', (
    tester,
  ) async {
    await pump(tester, status: VaultLocked(service.header), background: true);
    expect(service.biometricPrompts, 0);
  });

  testWidgets('kasa kendiliğinden kilitlenince Hello ekrana çıkmaz', (
    tester,
  ) async {
    await pump(tester, status: VaultOpen(service.newSession()));
    await lockNow(tester);
    expect(find.text('Tekrar hoş geldin'), findsOneWidget);
    expect(service.biometricPrompts, 0);
  });

  testWidgets('kilitliyken pencere açılınca Hello sorulur', (tester) async {
    await pump(tester, status: VaultOpen(service.newSession()));
    await lockNow(tester);
    bridge.onShowRequested();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(service.biometricPrompts, 1);
  });

  testWidgets('kilitliyken kısayolla doldurma başlayınca Hello sorulur', (
    tester,
  ) async {
    await pump(tester, status: VaultOpen(service.newSession()));
    await lockNow(tester);
    bridge.onHotkey(
      QuickFillTargetInfo(
        exeName: 'steam.exe',
        title: 'Steam',
        focusKnown: true,
        field: QuickFillField.unknown,
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(service.biometricPrompts, 1);
  });

  // Zen eklentisi Hello'yu pencere açmadan sordu ve iptal edildi: ana
  // parola için açılan pencere Hello'yu yeniden sormaz.
  testWidgets('eklentiden Hello iptal edilince pencere yeniden sormaz', (
    tester,
  ) async {
    await pump(tester, status: VaultOpen(service.newSession()));
    await lockNow(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    container
        .read(quickFillControllerProvider.notifier)
        .openForFrame(
          BrowserFrame(
            connection: 1,
            tabId: 3,
            frameId: 0,
            origin: WebOrigin.parse('https://github.com')!,
          ),
          QuickFillField.password,
          biometricTried: true,
        );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(service.biometricPrompts, 0);
  });

  // "Hello az önce soruldu" yalnızca o seçim penceresi için geçerli.
  testWidgets('seçim penceresi kapandıktan sonra "Aç" Hello sorar', (
    tester,
  ) async {
    await pump(tester, status: VaultOpen(service.newSession()));
    await lockNow(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final quickFill = container.read(quickFillControllerProvider.notifier)
      ..openForFrame(
        BrowserFrame(
          connection: 1,
          tabId: 3,
          frameId: 0,
          origin: WebOrigin.parse('https://github.com')!,
        ),
        QuickFillField.password,
        biometricTried: true,
      );
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    await quickFill.cancel();
    await tester.pumpAndSettle();
    bridge.onShowRequested();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(service.biometricPrompts, 1);
  });
}
