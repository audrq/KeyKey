import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/window_events.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';

import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_desktop_api.dart';
import '../../support/fake_vault_service.dart';

/// Windows'ta kasa bilgisayar kullanıldığı sürece açık kalır; bilgisayar
/// boşta kalınca kilitlenir. Tasarım: `resources/docs/
/// tarayici-eklentisi.md`, "Bilgisayarda kilit".
final class _FakeWindowEvents implements WindowEvents {
  final _controller = StreamController<WindowEvent>.broadcast();

  @override
  Stream<WindowEvent> get events => _controller.stream;

  void emit(WindowEvent event) => _controller.add(event);
}

void main() {
  const lockedTitle = 'Tekrar hoş geldin';
  const vaultText = 'Henüz parola yok. Eklemek için alttaki + düğmesine dokun.';

  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeDesktopApi api;
  late _FakeWindowEvents events;
  late DesktopBridge bridge;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    api = FakeDesktopApi();
    events = _FakeWindowEvents();
    bridge = DesktopBridge(api, listen: false);
  });

  Future<void> pumpOpen(
    WidgetTester tester, {
    DesktopLock lock = DesktopLock.idle15,
  }) async {
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      extraOverrides: [
        platformCapabilitiesProvider.overrideWithValue(
          PlatformCapabilities.windows,
        ),
        windowEventsProvider.overrideWithValue(events),
        lockClockProvider.overrideWithValue(FakeLockClock()),
        desktopBridgeProvider.overrideWithValue(bridge),
        desktopSettingsProvider.overrideWith(
          () => FixedDesktopSettings(
            const DesktopSettings().copyWith(lock: lock),
          ),
        ),
      ],
    );
    await tester.pumpAndSettle();
  }

  // Proje sahibi (2026-12-08): "15 dakika" seçiliyse KeyKey tepsiye
  // girince 15 dakika sonra kilitlenir, bilgisayar kullanılsa da.
  testWidgets('tepsiye girince 15 dakika sonra kilitleniyor, bilgisayar '
      'kullanılsa da', (tester) async {
    await pumpOpen(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    api.idle = const Duration(seconds: 3);
    await tester.pump(const Duration(minutes: 14, seconds: 50));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(vaultText), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    // Yeniden gizleyince süre baştan başlar.
    await tester.pump(const Duration(minutes: 14, seconds: 50));
    expect(find.text(vaultText), findsOneWidget);
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  testWidgets('süre dolduktan sonra açılırsa kilitli', (tester) async {
    await pumpOpen(tester, lock: DesktopLock.idle5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump(const Duration(minutes: 5, seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  testWidgets(
    'pencere açıkken bilgisayar 15 dakika boşta kalınca kilitleniyor',
    (tester) async {
      await pumpOpen(tester);
      api.idle = const Duration(minutes: 14, seconds: 50);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(vaultText), findsOneWidget);
      api.idle = const Duration(minutes: 15, seconds: 1);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(lockedTitle), findsOneWidget);
    },
  );

  testWidgets('5 dakikalık ayar', (tester) async {
    await pumpOpen(tester, lock: DesktopLock.idle5);
    api.idle = const Duration(minutes: 5, seconds: 1);
    await tester.pump(const Duration(seconds: 31));
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  testWidgets('Win+L ve uyku yine hemen kilitliyor', (tester) async {
    await pumpOpen(tester);
    events.emit(WindowEvent.values.first);
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  testWidgets('"KeyKey gizlenince" eski kurala döner: gizlenince hemen', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.onHide);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  // Windows'ta X pencereyi tepsiye gizler (SW_HIDE); Flutter'ın motoru bunu
  // `hidden` değil yalnızca `inactive` olarak bildirir (2026-12-08, gerçek
  // Windows'ta ölçüldü). Gizlemeyi C++ ayrıca bildirir.
  testWidgets('"KeyKey gizlenince": X ile tepsiye gizleyince kilitleniyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.onHide);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  testWidgets('süre kipinde X ile gizlemek hemen kilitlemiyor', (tester) async {
    await pumpOpen(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text(vaultText), findsOneWidget);
  });

  testWidgets(
    '"KeyKey gizlenince": pencere açıkken bilgisayar kullanılıyorsa açık',
    (tester) async {
      await pumpOpen(tester, lock: DesktopLock.onHide);
      // KeyKey penceresine 20 dakika dokunulmadı ama bilgisayar kullanılıyor.
      api.idle = const Duration(seconds: 3);
      await tester.pump(const Duration(minutes: 20));
      await tester.pumpAndSettle();
      expect(find.text(vaultText), findsOneWidget);
    },
  );

  testWidgets(
    '"KeyKey gizlenince": pencere açıkken bilgisayar 5 dakika boşta kalınca '
    'kilitleniyor',
    (tester) async {
      await pumpOpen(tester, lock: DesktopLock.onHide);
      api.idle = const Duration(minutes: 5, seconds: 1);
      await tester.pump(const Duration(seconds: 31));
      await tester.pumpAndSettle();
      expect(find.text(lockedTitle), findsOneWidget);
    },
  );

  // Zen eklentisinin "KeyKey kilitli" satırı Hello'yu pencereyi açmadan
  // ister: kasa pencere gizliyken açılır. Kilit süresi o an kurulmalı,
  // yoksa kasa bir sonraki gizlemeye kadar açık kalırdı.
  testWidgets('pencere gizliyken açılan kasa 2 dakika sonra kilitleniyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.onHide);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);

    api.windowShown = false;
    final container = ProviderScope.containerOf(
      tester.element(find.text(lockedTitle)),
    );
    container.read(quickFillGraceProvider.notifier).start();
    await container
        .read(vaultControllerProvider.notifier)
        .unlockWithPassword(FakeVaultService.correctPassword);
    await tester.pump();
    await tester.pump(const Duration(minutes: 1, seconds: 50));
    expect(container.read(vaultControllerProvider), isA<VaultOpen>());
    await tester.pump(const Duration(seconds: 11));
    await tester.pumpAndSettle();
    expect(container.read(vaultControllerProvider), isA<VaultLocked>());
  });

  testWidgets('pencere görünürken açılan kasa gizlenmeden kilitlenmiyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.onHide);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.text(lockedTitle)),
    );
    await container
        .read(vaultControllerProvider.notifier)
        .unlockWithPassword(FakeVaultService.correctPassword);
    api.idle = const Duration(seconds: 3);
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(container.read(vaultControllerProvider), isA<VaultOpen>());
  });

  // Gizli pencerede simgeye sağ tık pencereye odak verir; motor bunu
  // `resumed` diye bildirir, oysa pencere açılmadı.
  testWidgets('gizli pencerede simge menüsü gizleme kilidini iptal etmiyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.idle5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    api
      ..windowShown = false
      ..idle = const Duration(seconds: 3);
    await tester.pump(const Duration(minutes: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 4, seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  // Menü odağı pencerede bırakır: "Aç" yeni bir `resumed` üretmez, dönüşü
  // C++'ın gösterme isteği bildirir.
  testWidgets('simge menüsünden "Aç" gizleme kilidini kaldırıyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.idle5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    api
      ..windowShown = false
      ..idle = const Duration(seconds: 3);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    api.windowShown = true;
    bridge.onShowRequested();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 6));
    await tester.pumpAndSettle();
    expect(find.text(vaultText), findsOneWidget);
  });

  // "Ekranda mı" yanıtı beklenirken pencere yine gizlenirse geç gelen
  // "evet" bekleyen kilidi silmemeli.
  testWidgets('yanıt gecikirken yeniden gizlenen pencerede kasa kilitleniyor', (
    tester,
  ) async {
    await pumpOpen(tester, lock: DesktopLock.idle5);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    api
      ..shownGate = Completer<bool>()
      ..idle = const Duration(seconds: 3);
    await tester.pump(const Duration(minutes: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    bridge.onWindowHidden();
    await tester.pump();
    api.shownGate!.complete(true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 4, seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text(lockedTitle), findsOneWidget);
  });

  // Proje sahibi (2026-12-08): "Bilgisayar kilitlenince" Windows oturumu
  // açık kaldıkça kasayı açık tutar; Win+L, ekran ve uyku kilitler.
  group('"Bilgisayar kilitlenince"', () {
    testWidgets('gizleyince kilitlenmiyor', (tester) async {
      await pumpOpen(tester, lock: DesktopLock.untilSystemLock);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      bridge.onWindowHidden();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(const Duration(hours: 3));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(vaultText), findsOneWidget);
    });

    testWidgets('pencere açıkken bilgisayar boşta kalınca kilitlenmiyor', (
      tester,
    ) async {
      await pumpOpen(tester, lock: DesktopLock.untilSystemLock);
      api.idle = const Duration(hours: 3);
      await tester.pump(const Duration(hours: 3));
      await tester.pumpAndSettle();
      expect(find.text(vaultText), findsOneWidget);
    });

    testWidgets('Win+L kilitliyor', (tester) async {
      await pumpOpen(tester, lock: DesktopLock.untilSystemLock);
      events.emit(WindowEvent.values.first);
      await tester.pumpAndSettle();
      expect(find.text(lockedTitle), findsOneWidget);
    });
  });
}
