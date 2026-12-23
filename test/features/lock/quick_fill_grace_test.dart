import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_desktop_api.dart';
import '../../support/fake_vault_service.dart';

/// Kısayolla kilit açıldıktan sonraki 2 dakika (proje sahibinin kararı,
/// resources/docs/masaustu-doldurma.md, "Seçim penceresi").
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeLockClock clock;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    clock = FakeLockClock();
  });

  group('QuickFillGrace', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(
            VaultOpen(service.newSession()),
          ),
          lockClockProvider.overrideWithValue(clock),
        ],
      );
      addTearDown(container.dispose);
    });

    QuickFillGrace grace() => container.read(quickFillGraceProvider.notifier);

    test('1:59 etkin, 2:01 değil', () {
      grace().start();
      clock.advance(const Duration(minutes: 1, seconds: 59));
      expect(grace().active, isTrue);
      expect(grace().remaining, const Duration(seconds: 1));
      clock.advance(const Duration(seconds: 2));
      expect(grace().active, isFalse);
      expect(grace().remaining, Duration.zero);
    });

    test('ikinci start süreyi uzatmaz', () {
      grace().start();
      clock.advance(const Duration(minutes: 1));
      grace().start();
      clock.advance(const Duration(minutes: 1, seconds: 1));
      expect(grace().active, isFalse);
    });

    test('süre bitince yeni start başlatmaz; kilitten sonra başlatır', () {
      // Süre zincirlenemez: bittikten sonra açık seçim penceresinden
      // yapılan doldurma yeni 2 dakika vermez (son inceleme, 2026-12-07).
      grace().start();
      clock.advance(const Duration(minutes: 3));
      grace().start();
      expect(grace().active, isFalse);
      container.read(vaultControllerProvider.notifier).lock();
      grace().start();
      expect(grace().active, isTrue);
    });

    test('duvar saati geri alınınca etkin değil', () {
      grace().start();
      clock.advance(Duration.zero, wall: const Duration(minutes: -5));
      expect(grace().active, isFalse);
    });

    test('kasa kilitlenince temizlenir', () {
      grace().start();
      container.read(vaultControllerProvider.notifier).lock();
      expect(grace().active, isFalse);
    });
  });

  group('arka plan kilidiyle', () {
    const lockedTitle = 'Tekrar hoş geldin';

    void setLifecycle(WidgetTester tester, AppLifecycleState target) {
      const order = [
        AppLifecycleState.resumed,
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ];
      var index = order.indexOf(
        tester.binding.lifecycleState ?? AppLifecycleState.resumed,
      );
      final end = order.indexOf(target);
      while (index != end) {
        index += index < end ? 1 : -1;
        tester.binding.handleAppLifecycleStateChanged(order[index]);
      }
    }

    late DesktopBridge bridge;
    late FakeDesktopApi api;

    Future<ProviderContainer> pumpOpen(WidgetTester tester) async {
      api = FakeDesktopApi();
      bridge = DesktopBridge(api, listen: false);
      await pumpKeyKey(
        tester,
        status: VaultOpen(service.newSession()),
        service: service,
        extraOverrides: [
          platformCapabilitiesProvider.overrideWithValue(
            PlatformCapabilities.windows,
          ),
          lockClockProvider.overrideWithValue(clock),
          desktopBridgeProvider.overrideWithValue(bridge),
          // 2 dakika yalnızca "KeyKey gizlenince" kipinde anlamlı.
          desktopSettingsProvider.overrideWith(
            () => FixedDesktopSettings(
              const DesktopSettings().copyWith(lock: DesktopLock.onHide),
            ),
          ),
        ],
      );
      return ProviderScope.containerOf(
        tester.element(find.byType(MaterialApp).first),
      );
    }

    testWidgets('ayar "Hemen" + süre etkin: gizlenince hemen kilitlenmez, '
        'kalan sürenin sonunda kilitlenir', (tester) async {
      final container = await pumpOpen(tester);
      container.read(quickFillGraceProvider.notifier).start();
      clock.advance(const Duration(seconds: 30));
      setLifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
      clock.advance(const Duration(seconds: 89));
      await tester.pump(const Duration(seconds: 89));
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
      clock.advance(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    });

    testWidgets('süre içinde kısayol kipi pencereyi açarsa kasa açık kalır', (
      tester,
    ) async {
      final container = await pumpOpen(tester);
      container.read(quickFillGraceProvider.notifier).start();
      setLifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      bridge.onHotkey(
        QuickFillTargetInfo(
          exeName: 'steam.exe',
          title: 'S',
          focusKnown: true,
          field: QuickFillField.unknown,
        ),
      );
      await tester.pump();
      setLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(
        container.read(quickFillControllerProvider),
        isA<QuickFillActive>(),
      );
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
    });

    // Kısayolun penceresi açık, seçim yapıldı, yazma sürüyor. C++ yazmadan
    // önce pencereyi geri gizler.
    late Future<void> fill;
    Future<void> startTyping(
      WidgetTester tester,
      ProviderContainer container, {
      Duration waited = Duration.zero,
    }) async {
      api.typeGate = Completer();
      container.read(quickFillGraceProvider.notifier).start();
      bridge.onHotkey(
        QuickFillTargetInfo(
          exeName: 'steam.exe',
          title: 'S',
          focusKnown: true,
          field: QuickFillField.unknown,
        ),
      );
      await tester.pump();
      clock.advance(waited);
      fill = container
          .read(quickFillControllerProvider.notifier)
          .fill(
            LoginItem(
              id: Uint8List.fromList([1]),
              content: const LoginContent(name: 'S', password: 'p'),
              createdAt: DateTime(2026),
              updatedAt: DateTime(2026),
            ),
            QuickFillAction.both,
          );
      await tester.pump();
      expect(api.typed, hasLength(1));
      bridge.onWindowHidden();
      await tester.pump();
    }

    testWidgets('süre seçim penceresinde dolduysa yazma kesilmez, kasa '
        'yazma bitince kilitlenir', (tester) async {
      final container = await pumpOpen(tester);
      await startTyping(tester, container, waited: const Duration(minutes: 3));
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
      expect(api.calls, isNot(contains('exitQuickFill')));
      api.typeGate!.complete(TypeResult.ok);
      await tester.pump();
      await fill;
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    });

    testWidgets('süre yazma sürerken dolarsa kilit yazma bitince', (
      tester,
    ) async {
      final container = await pumpOpen(tester);
      await startTyping(
        tester,
        container,
        waited: const Duration(minutes: 1, seconds: 59),
      );
      clock.advance(const Duration(seconds: 2));
      await tester.pump(const Duration(seconds: 2));
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
      api.typeGate!.complete(TypeResult.ok);
      await tester.pump();
      await fill;
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    });

    testWidgets('yazma hiç bitmezse kasa yine kilitlenir', (tester) async {
      final container = await pumpOpen(tester);
      await startTyping(tester, container, waited: const Duration(minutes: 3));
      clock.advance(const Duration(minutes: 1, seconds: 1));
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
      api.typeGate!.complete(TypeResult.windowChanged);
      await tester.pump();
      await fill;
    });

    testWidgets('süre içinde ana pencere açılırsa ("Hemen") kasa kilitlenir', (
      tester,
    ) async {
      final container = await pumpOpen(tester);
      container.read(quickFillGraceProvider.notifier).start();
      setLifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      setLifecycle(tester, AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(lockedTitle), findsOneWidget);
    });
  });
}
