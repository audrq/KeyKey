import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/drive_auth.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/application/sync_join.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/presentation/sync_join_screen.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../core/storage/test_data.dart';
import '../../support/fake_sync_service.dart';
import '../../support/fake_vault_service.dart';

void main() {
  late SodiumSumo sodium;
  late FakeSyncService sync;
  late FakeSettingsRepository settings;
  late FakeSyncJoin join;
  late FakeDriveAuth drive;
  late FakeSyncMarks marks;

  final enabled = WebDavSyncSettings(
    folder: Uri.parse('https://bulut.example.com/dav/KeyKey/'),
    username: 'ayse',
    appPassword: 'uygulama-parolasi',
  );

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    sync = FakeSyncService();
    settings = FakeSettingsRepository();
    join = FakeSyncJoin();
    drive = FakeDriveAuth();
    marks = FakeSyncMarks();
  });

  Future<FakeVaultService> openSync(
    WidgetTester tester, {
    String route = AppRoutes.sync,
    PlatformCapabilities capabilities = PlatformCapabilities.android,
  }) async {
    final service = FakeVaultService(sodium);
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      settings: settings,
      driveAuth: drive,
      syncMarks: marks,
      extraOverrides: [
        platformCapabilitiesProvider.overrideWithValue(capabilities),
        syncServiceProvider.overrideWithValue(sync),
        syncJoinProvider.overrideWithValue(join),
        syncClockProvider.overrideWithValue(
          () => DateTime.utc(2026, 11, 20, 12, 2),
        ),
      ],
    );
    join.next = service.newSession;
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(route);
    await tester.pumpAndSettle();
    return service;
  }

  Future<void> fill(
    WidgetTester tester, {
    String folder = 'https://bulut.example.com/dav/KeyKey/',
  }) async {
    await tester.tap(find.text('Kendi sunucum (WebDAV)'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Klasörün adresi'),
      folder,
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Kullanıcı adı'),
      'ayse',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Uygulama parolası'),
      'uygulama-parolasi',
    );
    await tester.pump();
  }

  Future<void> connect(WidgetTester tester) async {
    await tester.tap(find.text('Bağlan'));
    await tester.pumpAndSettle();
  }

  testWidgets('ayarlar okunamazsa hata ve yeniden dene gösteriliyor', (
    tester,
  ) async {
    settings = FakeSettingsRepository()
      ..loadErrors.addAll(List.filled(4, const FileSystemException('meşgul')));
    await openSync(tester);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(KkLoadFailed), findsOneWidget);
    expect(find.text('Yeniden dene'), findsOneWidget);

    await tester.tap(find.text('Yeniden dene'));
    await tester.pumpAndSettle();

    expect(find.byType(KkLoadFailed), findsNothing);
    expect(find.text('Nereyle eşitlensin?'), findsOneWidget);
  });

  group('açma', () {
    testWidgets('ayarlarda kapalı görünüyor, satır ekrana götürüyor', (
      tester,
    ) async {
      await openSync(tester, route: AppRoutes.settings);
      await tester.scrollUntilVisible(
        find.text('Cihazlar arası eşitleme'),
        200,
      );
      expect(
        find.text(
          'Kapalı. Kasayı Google Drive ya da kendi WebDAV sunucun '
          'üzerinden cihazların arasında eşitler.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cihazlar arası eşitleme'));
      await tester.pumpAndSettle();
      expect(find.text('Nereyle eşitlensin?'), findsOneWidget);
    });

    testWidgets('boş klasör: pencere, açılır ve eşitlenir', (tester) async {
      await openSync(tester);
      await fill(tester);
      await connect(tester);

      expect(
        (sync.inspected.single as WebDavSyncSettings).folder,
        enabled.folder,
      );
      expect(find.text('Senkron açılsın mı?'), findsOneWidget);
      expect(settings.settings.sync, isNull);
      await tester.tap(find.text('Aç'));
      await tester.pumpAndSettle();

      final saved = settings.settings.sync! as WebDavSyncSettings;
      expect(saved.folder, enabled.folder);
      expect(saved.username, 'ayse');
      expect(saved.appPassword, 'uygulama-parolasi');
      expect(saved.lastDigest, FakeSyncService.digest);
      expect(sync.calls, 1);
      expect(find.text('Şimdi eşitle'), findsOneWidget);
      expect(find.text('Bu cihaz'), findsOneWidget);
    });

    // Tasarım: resources/docs/senkron-durdurma.md, "Senkronu yeniden açmak".
    testWidgets('açılırken eski dur notları siliniyor, açılış anı yazılıyor', (
      tester,
    ) async {
      marks.stopped = SyncStopped(by: 'b2c3d4', at: DateTime.utc(2026, 11));
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      await tester.tap(find.text('Aç'));
      await tester.pumpAndSettle();

      expect(sync.events.take(2), ['clearNotes', 'sync']);
      expect(marks.enabledAt, DateTime.utc(2026, 11, 20, 12, 2));
      expect(marks.stopped, isNull);
    });

    testWidgets('eski notlar silinemezse senkron açılmıyor', (tester) async {
      sync.clearError = const SyncTransportException(SyncFailureKind.offline);
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      await tester.tap(find.text('Aç'));
      await tester.pumpAndSettle();

      expect(settings.settings.sync, isNull);
      expect(marks.enabledAt, isNull);
      expect(sync.calls, 0);
      expect(
        find.text('Sunucuya ulaşılamadı. Bağlantını denetle.'),
        findsOneWidget,
      );
    });

    testWidgets('vazgeçilince bir şey yazılmıyor', (tester) async {
      sync.folder = const FolderSameVault();
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(settings.settings.sync, isNull);
      expect(sync.calls, 0);
      expect(sync.clearedNotes, 0);
    });

    testWidgets('yanlış kimlikte söyleniyor, ayar yazılmıyor', (tester) async {
      sync.inspectError = const SyncTransportException(
        SyncFailureKind.unauthorized,
      );
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      expect(
        find.text('Kullanıcı adı ya da uygulama parolası yanlış.'),
        findsOneWidget,
      );
      expect(find.text('Senkron açılsın mı?'), findsNothing);
      expect(settings.settings.sync, isNull);
    });

    testWidgets('https olmayan adres sunucuya sorulmuyor', (tester) async {
      await openSync(tester);
      await fill(tester, folder: 'http://bulut.example.com/dav/');
      await connect(tester);
      expect(find.text('Adres https:// ile başlamalı.'), findsOneWidget);
      expect(sync.inspected, isEmpty);
    });

    testWidgets('başka kasanın klasörü açılmıyor', (tester) async {
      final service = FakeVaultService(sodium);
      final codec = BackupCodec(sodium);
      final key = sodium.secureRandom(32);
      final bytes = await tester.runAsync(
        () => codec.encode(
          header: service.header,
          vaultKey: key,
          records: const [],
          createdAt: DateTime.utc(2026),
        ),
      );
      key.dispose();
      sync.folder = FolderOtherVault(codec.parse(bytes!));
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      expect(
        find.text('Bu klasörde başka bir KeyKey kasası var.'),
        findsOneWidget,
      );
      expect(find.text('Aç'), findsNothing);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(settings.settings.sync, isNull);
    });

    testWidgets('karışık klasörde açma düğmesi yok', (tester) async {
      sync.folder = const FolderMixedVaults();
      await openSync(tester);
      await fill(tester);
      await connect(tester);
      expect(find.text('Bu klasörde birden çok kasa var.'), findsOneWidget);
      expect(find.text('Boş bir klasör seç.'), findsOneWidget);
      expect(find.text('Aç'), findsNothing);
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();
      expect(settings.settings.sync, isNull);
    });
  });

  group('durma bilgisi', () {
    testWidgets('kapalıyken kim kapattıysa yazıyor, ✕ ile kalkıyor', (
      tester,
    ) async {
      marks.stopped = SyncStopped(
        by: 'd4e5f6',
        byName: 'Pixel 8',
        at: DateTime(2026, 12, 5, 14, 30),
      );
      await openSync(tester);
      expect(find.text('Senkron Pixel 8 cihazından kapatıldı'), findsOneWidget);
      expect(find.textContaining('2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Kapat'));
      await tester.pumpAndSettle();
      expect(find.text('Senkron Pixel 8 cihazından kapatıldı'), findsNothing);
      expect(marks.stopped, isNull);
    });

    testWidgets('adı yoksa kimliği yazıyor', (tester) async {
      marks.stopped = SyncStopped(
        by: 'd4e5f6',
        at: DateTime(2026, 12, 5, 14, 30),
      );
      await openSync(tester);
      expect(find.text('Senkron d4e5f6 cihazından kapatıldı'), findsOneWidget);
    });

    testWidgets('bilgi yoksa kutu yok', (tester) async {
      await openSync(tester);
      expect(find.textContaining('cihazından kapatıldı'), findsNothing);
    });
  });

  group('başka kasaya katılma', () {
    const warning =
        'Bu cihazın ana parolası ve kurtarma anahtarı artık geçmez; '
        'senkron kasasınınkiler geçer.';

    Future<void> toJoin(
      WidgetTester tester, {
      PlatformCapabilities capabilities = PlatformCapabilities.android,
    }) async {
      final codec = BackupCodec(sodium);
      final key = sodium.secureRandom(32);
      final bytes = await tester.runAsync(
        () => codec.encode(
          header: FakeVaultService(sodium).header,
          vaultKey: key,
          records: const [],
          createdAt: DateTime.utc(2026),
          sync: const SyncInfo(device: 'd4e5f6'),
        ),
      );
      key.dispose();
      sync.folder = FolderOtherVault(codec.parse(bytes!));
      await openSync(tester, capabilities: capabilities);
      await fill(tester);
      await connect(tester);
      await tester.tap(find.text('Bu cihazı o kasaya kat'));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester, String secret) async {
      await tester.enterText(find.byType(TextField), secret);
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Kasaya katıl'));
      await tester.pumpAndSettle();
    }

    testWidgets("Windows'ta katılınca Windows Hello yeniden açtırılıyor", (
      tester,
    ) async {
      join.onJoin = () =>
          settings.settings = AppSettings.defaults.withSync(enabled);
      await toJoin(tester, capabilities: PlatformCapabilities.windows);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();
      await submit(tester, 'O-Kasanin-Parolasi-1');

      expect(join.joins, 1);
      expect(
        find.text(
          'Bu cihazda artık senkron kasasının ana parolası geçerli. '
          'Windows Hello ile açmayı yeniden aç.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('uyarıdan sonra o kasanın parolasıyla katılıyor', (
      tester,
    ) async {
      join.onJoin = () =>
          settings.settings = AppSettings.defaults.withSync(enabled);
      await toJoin(tester);
      expect(find.text(warning), findsOneWidget);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();

      await submit(tester, 'O-Kasanin-Parolasi-1');

      expect(join.joins, 1);
      expect(join.secret, 'O-Kasanin-Parolasi-1');
      expect(join.isRecoveryKey, isFalse);
      expect((join.settings! as WebDavSyncSettings).folder, enabled.folder);
      expect(
        find.text(
          'Bu cihazda artık senkron kasasının ana parolası geçerli. '
          'Parmak iziyle açmayı yeniden aç.',
        ),
        findsOneWidget,
      );
      expect(find.text('Şimdi eşitle'), findsOneWidget);
      expect(sync.calls, greaterThanOrEqualTo(1));
    });

    testWidgets('katılırken eski dur notları siliniyor, açılış anı yazılıyor', (
      tester,
    ) async {
      join.onJoin = () =>
          settings.settings = AppSettings.defaults.withSync(enabled);
      await toJoin(tester);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();

      await submit(tester, 'O-Kasanin-Parolasi-1');

      expect(sync.events.first, 'clearNotes');
      expect(marks.enabledAt, DateTime.utc(2026, 11, 20, 12, 2));
    });

    testWidgets('Argon2id hata verirse anlaşılır mesaj gösteriliyor', (
      tester,
    ) async {
      join.error = const KeyDerivationFailedException();
      await toJoin(tester);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();

      await submit(tester, 'O-Kasanin-Parolasi-1');

      expect(join.joins, 0);
      expect(
        find.text(
          'Cihazın belleği yetmediği için parola denenemedi. '
          'Başka uygulamaları kapatıp yeniden dene.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('eski notlar silinemezse katılınmıyor', (tester) async {
      sync.clearError = const SyncTransportException(SyncFailureKind.offline);
      await toJoin(tester);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();

      await submit(tester, 'O-Kasanin-Parolasi-1');

      expect(join.joins, 0);
      expect(marks.enabledAt, isNull);
      expect(
        find.text('Sunucuya ulaşılamadı. Bağlantını denetle.'),
        findsOneWidget,
      );
    });

    testWidgets('yanlış parola söyleniyor, bir şey değişmiyor', (tester) async {
      join.error = const WrongSecretException();
      await toJoin(tester);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();
      await submit(tester, 'yanlis-Parola-99');

      expect(find.text('Bu parola o kasayı açmadı.'), findsOneWidget);
      expect(join.joins, 0);
      expect(settings.settings.sync, isNull);
    });

    testWidgets('uyarıda vazgeçilince katılmıyor', (tester) async {
      await toJoin(tester);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(find.text('Kasaya katıl'), findsNothing);
      expect(find.text('Bağlan'), findsOneWidget);
      expect(join.joins, 0);
    });

    testWidgets(
      'katılma sürerken ekran ağaçtan kalkınca oturum yine sahipleniliyor',
      (tester) async {
        final otherHeader = sampleHeader(fill: 2);
        VaultSession? joinedSession;
        await toJoin(tester);
        final service = FakeVaultService(sodium);
        join
          ..next = () {
            final session = service.openRestoredSession(
              otherHeader,
              sodium.secureRandom(32),
            );
            joinedSession = session;
            return session;
          }
          ..onJoin = () =>
              settings.settings = AppSettings.defaults.withSync(enabled);
        await tester.tap(find.text('Kat'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SyncJoinScreen)),
        );
        final oldSession =
            (container.read(vaultControllerProvider) as VaultOpen).session;

        final gate = join.gate = Completer<void>();
        await tester.enterText(find.byType(TextField), 'O-Kasanin-Parolasi-1');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Kasaya katıl'));
        await tester.pump();

        GoRouter.of(tester.element(find.byType(SyncJoinScreen)))
            .go(AppRoutes.settings);
        await tester.pumpAndSettle();
        expect(find.byType(SyncJoinScreen), findsNothing);

        gate.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final status = container.read(vaultControllerProvider);
        expect(status, isA<VaultOpen>());
        expect(identical((status as VaultOpen).session, joinedSession), isTrue);
        expect(status.session.header.vaultId, otherHeader.vaultId);
        expect(status.session.isDisposed, isFalse);
        expect(oldSession.isDisposed, isTrue);
        expect(marks.enabledAt, DateTime.utc(2026, 11, 20, 12, 2));
      },
    );

    testWidgets(
      'katılma sürerken kilitlenince kilit ekranı yeni üst bilgiyi alıyor',
      (tester) async {
        final otherHeader = sampleHeader(fill: 2);
        VaultSession? joinedSession;
        await toJoin(tester);
        final service = FakeVaultService(sodium);
        join.next = () {
          final session = service.openRestoredSession(
            otherHeader,
            sodium.secureRandom(32),
          );
          joinedSession = session;
          return session;
        };
        await tester.tap(find.text('Kat'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SyncJoinScreen)),
        );
        final gate = join.gate = Completer<void>();
        await tester.enterText(find.byType(TextField), 'O-Kasanin-Parolasi-1');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Kasaya katıl'));
        await tester.pump();

        container.read(vaultControllerProvider.notifier).lock();
        await tester.pumpAndSettle();
        expect(find.byType(SyncJoinScreen), findsNothing);

        gate.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final status = container.read(vaultControllerProvider);
        expect(status, isA<VaultLocked>());
        expect((status as VaultLocked).header.vaultId, otherHeader.vaultId);
        expect(joinedSession, isNotNull);
        expect(joinedSession!.isDisposed, isTrue);
      },
    );

    testWidgets(
      'açılış işareti yazılırken kilitlenince kilit ekranı yeni üst bilgiyi '
      'alıyor',
      (tester) async {
        final otherHeader = sampleHeader(fill: 2);
        VaultSession? joinedSession;
        await toJoin(tester);
        final service = FakeVaultService(sodium);
        join.next = () {
          final session = service.openRestoredSession(
            otherHeader,
            sodium.secureRandom(32),
          );
          joinedSession = session;
          return session;
        };
        await tester.tap(find.text('Kat'));
        await tester.pumpAndSettle();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(SyncJoinScreen)),
        );
        final writeGate = marks.writeGate = Completer<void>();
        await tester.enterText(find.byType(TextField), 'O-Kasanin-Parolasi-1');
        await tester.pump();
        await tester.tap(find.widgetWithText(FilledButton, 'Kasaya katıl'));
        await tester.pump();

        container.read(vaultControllerProvider.notifier).lock();
        await tester.pumpAndSettle();
        expect(find.byType(SyncJoinScreen), findsNothing);

        writeGate.complete();
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final status = container.read(vaultControllerProvider);
        expect(status, isA<VaultLocked>());
        expect((status as VaultLocked).header.vaultId, otherHeader.vaultId);
        expect(joinedSession, isNotNull);
        expect(joinedSession!.isDisposed, isTrue);
      },
    );

    testWidgets('katılma sürerken geri tuşu ekranı kapatmıyor', (tester) async {
      join.onJoin = () =>
          settings.settings = AppSettings.defaults.withSync(enabled);
      await toJoin(tester);
      await tester.tap(find.text('Kat'));
      await tester.pumpAndSettle();

      final gate = join.gate = Completer<void>();
      await tester.enterText(find.byType(TextField), 'O-Kasanin-Parolasi-1');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Kasaya katıl'));
      await tester.pump();

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SyncJoinScreen), findsOneWidget);

      await tester.tap(find.byIcon(Icons.arrow_back_rounded));
      await tester.pumpAndSettle();
      expect(find.byType(SyncJoinScreen), findsOneWidget);

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.text('Şimdi eşitle'), findsOneWidget);
    });
  });

  group('açıkken', () {
    setUp(() {
      settings = FakeSettingsRepository(AppSettings.defaults.withSync(enabled));
      sync.devices = [
        const SyncDevice(device: 'a1b2c3', name: 'SM-G780G', self: true),
        SyncDevice(
          device: 'd4e5f6',
          name: 'Pixel 8',
          modified: DateTime.utc(2026, 11, 17, 12),
        ),
      ];
    });

    testWidgets('durum ve cihazlar görünüyor', (tester) async {
      await openSync(tester);
      expect(sync.calls, 1);
      expect(find.text('Şimdi eşitle'), findsOneWidget);
      expect(find.text('Bu cihaz · SM-G780G'), findsOneWidget);
      expect(find.text('Pixel 8 · d4e5f6'), findsOneWidget);
      expect(find.text('3 gün önce'), findsOneWidget);
      // Kendi satırında kaldırma yok.
      expect(find.text('Kaldır'), findsOneWidget);

      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pumpAndSettle();
      expect(sync.calls, 2);
      expect(find.text('Eşitlendi'), findsOneWidget);
    });

    testWidgets('hata satırda yazıyor', (tester) async {
      sync.error = const SyncTransportException(SyncFailureKind.notFound);
      await openSync(tester);
      expect(find.text('Klasör bulunamadı; adresi denetle.'), findsOneWidget);
    });

    testWidgets('sorunlar telefon adıyla yazıyor', (tester) async {
      sync.issues = const [ClockAhead('d4e5f6'), UnreadableDevice('0f0f0f')];
      await openSync(tester);
      expect(
        find.text('Pixel 8 cihazının saati ileride; dosyası alınmadı.'),
        findsOneWidget,
      );
      expect(find.text('0f0f0f cihazının dosyası okunamadı.'), findsOneWidget);
    });

    testWidgets('Kaldır o telefonun dosyasını siliyor, veriler korunuyor', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await openSync(tester);
      await tester.tap(find.text('Kaldır'));
      await tester.pumpAndSettle();
      expect(find.text('Pixel 8 kaldırılsın mı?'), findsOneWidget);
      expect(
        find.textContaining('bir sonraki eşitlemesinde senkronu kapatır'),
        findsOneWidget,
      );
      // Sunucunun geçmişi ve çöp kutusu KeyKey'in elinde değil.
      expect(
        find.textContaining('dosya geçmişindeki ve çöp kutusundaki'),
        findsOneWidget,
      );
      // Varsayılan: koru. Seçenekler ekran okuyucuda seçili/seçili değil.
      expect(
        tester.getSemantics(find.text('Cihazdaki verileri koru')),
        isSemantics(isChecked: true, isInMutuallyExclusiveGroup: true),
      );
      expect(
        tester.getSemantics(find.text('Cihazdaki verileri sil')),
        isSemantics(isChecked: false, isInMutuallyExclusiveGroup: true),
      );
      expect(find.text('Kaldır ve verileri sil'), findsNothing);
      await tester.tap(find.text('Kaldır').last);
      await tester.pumpAndSettle();
      expect(sync.removed, ['d4e5f6']);
      expect(sync.removeWipes, [false]);
      expect(find.text('Cihaz kaldırıldı'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets(
      'Kaldır: sil seçilince düğme değişiyor, kasa silinsin deniyor',
      (tester) async {
        await openSync(tester);
        await tester.tap(find.text('Kaldır'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Cihazdaki verileri sil'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('ilk kurulum ekranına döner'),
          findsOneWidget,
        );
        final confirm = find.widgetWithText(
          FilledButton,
          'Kaldır ve verileri sil',
        );
        expect(confirm, findsOneWidget);
        // Yıkıcı renk: hata rengi.
        final context = tester.element(confirm);
        expect(
          tester
              .widget<FilledButton>(confirm)
              .style
              ?.backgroundColor
              ?.resolve({}),
          Theme.of(context).colorScheme.error,
        );
        await tester.tap(confirm);
        await tester.pumpAndSettle();
        expect(sync.removed, ['d4e5f6']);
        expect(sync.removeWipes, [true]);
      },
    );

    testWidgets('Kaldır: cihaz okunamazsa yalnızca dosya silindi deniyor', (
      tester,
    ) async {
      sync.removeOutcome = RemoveOutcome.fileOnly;
      await openSync(tester);
      await tester.tap(find.text('Kaldır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaldır').last);
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Cihazın dosyası silindi, ama cihaz okunamadığı için durdurulamadı.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Bütün cihazlarda kapat: dosya kutusu kilitli, sil seçiliyor', (
      tester,
    ) async {
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      expect(find.text('Öteki cihazlardaki verileri sil'), findsNothing);
      await tester.tap(find.text('Bütün cihazlarda kapat'));
      await tester.pumpAndSettle();
      final box = tester.widget<CheckboxListTile>(
        find.widgetWithText(
          CheckboxListTile,
          'Bu cihazın sunucudaki dosyasını da sil',
        ),
      );
      expect(box.value, isTrue);
      expect(box.onChanged, isNull);
      expect(find.text('Öteki cihazlardaki verileri koru'), findsOneWidget);
      await tester.tap(find.text('Öteki cihazlardaki verileri sil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat ve verileri sil'));
      await tester.pumpAndSettle();
      expect(sync.closedEverywhere, [true]);
      // Kendi dosyası da hepsiyle birlikte silinir; ayrıca silinmez.
      expect(sync.removed, isEmpty);
      expect(settings.settings.sync, isNull);
      expect(find.text('Senkron kapatıldı'), findsOneWidget);
    });

    testWidgets('Kaldır: kasa kilitlenirse sessizce bırakıyor', (tester) async {
      sync.removeError = const VaultLockedException();
      await openSync(tester);
      await tester.tap(find.text('Kaldır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaldır').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Cihaz kaldırıldı'), findsNothing);
    });

    testWidgets('Kaldır: beklenmeyen hata söyleniyor', (tester) async {
      sync.removeError = const FormatException('bozuk');
      await openSync(tester);
      await tester.tap(find.text('Kaldır'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kaldır').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Cihaz kaldırılamadı.'), findsOneWidget);
    });

    testWidgets(
      'Bütün cihazlarda kapat + sil: düğme ve metin silmeyi söylüyor',
      (tester) async {
        await openSync(tester);
        await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
        await tester.tap(find.text('Senkronu kapat'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bütün cihazlarda kapat'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Her cihazdaki kayıtlar o cihazda kalır'),
          findsOneWidget,
        );
        await tester.tap(find.text('Öteki cihazlardaki verileri sil'));
        await tester.pumpAndSettle();
        // "Kayıtlar kalır" sözü silme seçiliyken söylenmez.
        expect(
          find.textContaining('Her cihazdaki kayıtlar o cihazda kalır'),
          findsNothing,
        );
        expect(find.text('Kapat'), findsNothing);
        await tester.tap(find.text('Kapat ve verileri sil'));
        await tester.pumpAndSettle();
        expect(sync.closedEverywhere, [true]);
      },
    );

    testWidgets('Bütün cihazlarda kapat: varsayılan koru', (tester) async {
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bütün cihazlarda kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(sync.closedEverywhere, [false]);
    });

    testWidgets('Bütün cihazlarda kapat: haber verilemezse söyleniyor', (
      tester,
    ) async {
      sync.closeOutcome = const CloseEverywhereOutcome(
        notified: false,
        allDeleted: false,
      );
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bütün cihazlarda kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(settings.settings.sync, isNull);
      expect(
        find.text('Senkron kapatıldı; öteki cihazlara haber verilemedi.'),
        findsOneWidget,
      );
    });

    testWidgets('Bütün cihazlarda kapat: kalan dosya söyleniyor', (
      tester,
    ) async {
      sync.closeOutcome = const CloseEverywhereOutcome(
        notified: true,
        allDeleted: false,
      );
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bütün cihazlarda kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(
        find.text('Senkron kapatıldı; sunucudaki bazı dosyalar silinemedi.'),
        findsOneWidget,
      );
    });

    testWidgets('Bütün cihazlarda kapat süren eşitlemeyi bekliyor', (
      tester,
    ) async {
      await openSync(tester);
      final gate = sync.gate = Completer<void>();
      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bütün cihazlarda kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pump();

      gate.complete();
      await tester.pumpAndSettle();

      expect(sync.events, ['sync', 'sync', 'closeEverywhere']);
    });

    testWidgets('kapatınca kendi dosyası da siliniyor', (tester) async {
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      final box = tester.widget<CheckboxListTile>(
        find.widgetWithText(
          CheckboxListTile,
          'Bu cihazın sunucudaki dosyasını da sil',
        ),
      );
      expect(box.value, isTrue);
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(sync.removed, ['a1b2c3']);
      expect(settings.settings.sync, isNull);
      expect(find.text('Nereyle eşitlensin?'), findsOneWidget);
    });

    // Süren eşitleme kendi dosyasını yükler; silme ondan önce olursa dosya
    // sunucuya geri gelir.
    testWidgets('kapatma süren eşitlemeyi bekleyip sonra siliyor', (
      tester,
    ) async {
      await openSync(tester);
      final gate = sync.gate = Completer<void>();
      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pump();
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pump();

      gate.complete();
      await tester.pumpAndSettle();

      expect(sync.events, ['sync', 'sync', 'remove']);
      expect(settings.settings.sync, isNull);
    });

    testWidgets('kutu kaldırılınca dosya kalıyor', (tester) async {
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bu cihazın sunucudaki dosyasını da sil'));
      await tester.pump();
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(sync.removed, isEmpty);
      expect(settings.settings.sync, isNull);
    });

    testWidgets('parola değişikliği bir kez bildiriliyor', (tester) async {
      sync.issues = const [PasswordAdopted()];
      await openSync(tester, route: AppRoutes.vault);
      const notice =
          'Ana parola başka bir cihazda değiştirildi. Kasayı bir sonraki '
          'açışında yeni parolayı kullan.';
      expect(find.text(notice), findsOneWidget);
      hideKkSnack();
      await tester.pumpAndSettle();

      sync.issues = const [];
      GoRouter.of(tester.element(find.byType(Scaffold).first))
          .go(AppRoutes.sync);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Şimdi eşitle'));
      await tester.pumpAndSettle();
      expect(find.text(notice), findsNothing);
    });
  });

  for (final on in [false, true]) {
    testWidgets(
      'dar ekranda ve büyük yazıda taşma yok (${on ? 'açık' : 'kapalı'})',
      (tester) async {
        if (on) {
          settings = FakeSettingsRepository(
            AppSettings.defaults.withSync(enabled),
          );
          sync
            ..devices = const [
              SyncDevice(device: 'a1b2c3', name: 'SM-G780G', self: true),
              SyncDevice(device: 'd4e5f6', name: 'Galaxy Tab S9 FE Plus 5G'),
            ]
            ..issues = const [SlotsDiffer('d4e5f6')];
        }
        await openSync(tester);
        // Yalnızca bu ekran ölçülür: alttaki sekmeler sahne dışında kalır.
        tester.view
          ..physicalSize = const Size(320, 640)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        if (!on) {
          // Büyük yazıda açıklama uzun; seçenekler kaydırınca görünür.
          await tester.scrollUntilVisible(
            find.text('Kendi sunucum (WebDAV)'),
            200,
          );
          await tester.ensureVisible(find.text('Kendi sunucum (WebDAV)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          // WebDAV formu da sığıyor.
          await tester.tap(find.text('Kendi sunucum (WebDAV)'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(find.text(on ? 'Şimdi eşitle' : 'Bağlan'), findsOneWidget);
      },
    );
  }

  group('Google Drive', () {
    final driveSync = DriveSyncSettings(account: 'furkan@gmail.com');

    Future<void> chooseDrive(WidgetTester tester) async {
      await tester.tap(find.text('Google Drive'));
      await tester.pumpAndSettle();
    }

    Future<void> chooseAccount(WidgetTester tester) async {
      await tester.tap(find.text('Google hesabını seç'));
      await tester.pumpAndSettle();
    }

    testWidgets('iki yer var, Drive üstte', (tester) async {
      await openSync(tester);
      final driveTop = tester.getTopLeft(find.text('Google Drive')).dy;
      final webDavTop = tester
          .getTopLeft(find.text('Kendi sunucum (WebDAV)'))
          .dy;
      expect(driveTop, lessThan(webDavTop));
      expect(find.text('Google hesabını seçmen yeter.'), findsOneWidget);
    });

    testWidgets('Windows: tarayıcıda giriş söyleniyor', (tester) async {
      await openSync(tester, capabilities: PlatformCapabilities.windows);
      expect(
        find.text(
          'Tarayıcıda Google hesabına bir kez giriş yaparsın; '
          'sonra kendiliğinden eşitlenir.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('Windows: istemci kimliği olmayan derlemede Drive kapalı', (
      tester,
    ) async {
      drive.available = false;
      await openSync(tester, capabilities: PlatformCapabilities.windows);
      expect(
        find.text(
          'Bu derlemede Google Drive yok. Kendi sunucunla (WebDAV) '
          'eşitleyebilirsin.',
        ),
        findsOneWidget,
      );
      expect(find.textContaining('Google Play'), findsNothing);
    });

    testWidgets('Play hizmetleri yoksa Drive kapalı, WebDAV açık', (
      tester,
    ) async {
      drive.available = false;
      await openSync(tester);
      expect(
        find.text(
          'Bu telefonda Google Play hizmetleri yok. Kendi sunucunla (WebDAV) '
          'eşitleyebilirsin.',
        ),
        findsOneWidget,
      );
      await chooseDrive(tester);
      expect(find.text('Google hesabını seç'), findsNothing);
      expect(drive.choices, 0);
      await tester.tap(find.text('Kendi sunucum (WebDAV)'));
      await tester.pumpAndSettle();
      expect(find.text('Bağlan'), findsOneWidget);
    });

    testWidgets('boş klasör: açıklama, hesap, izin, açılır ve eşitlenir', (
      tester,
    ) async {
      await openSync(tester);
      await chooseDrive(tester);
      expect(find.text('Google Drive ile senkron'), findsOneWidget);
      await chooseAccount(tester);

      expect(drive.interactive, [true]);
      final inspected = sync.inspected.single as DriveSyncSettings;
      expect(inspected.account, 'furkan@gmail.com');
      // Açıklama zaten gösterildi; ikinci pencere yok.
      expect(find.text('Senkron açılsın mı?'), findsNothing);
      final saved = settings.settings.sync! as DriveSyncSettings;
      expect(saved.account, 'furkan@gmail.com');
      expect(sync.calls, 1);
      expect(find.text('Google Drive · furkan@gmail.com'), findsOneWidget);
      expect(drive.forgotten, isEmpty);
    });

    testWidgets('hesap ilk izinde de sonraki eşitlemelerdeki gibi küçük harf', (
      tester,
    ) async {
      // Android'de hesap eşitliği harf duyarlı; ilk izin ile sonraki
      // eşitlemeler aynı hesabı istemeli.
      drive.account = 'Furkan@Gmail.com';
      await openSync(tester);
      await chooseDrive(tester);
      await chooseAccount(tester);
      expect(drive.authorized, ['furkan@gmail.com']);
      final saved = settings.settings.sync! as DriveSyncSettings;
      expect(saved.account, 'furkan@gmail.com');
    });

    testWidgets('açıklamada vazgeçilince hesap sorulmuyor', (tester) async {
      await openSync(tester);
      await chooseDrive(tester);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(drive.choices, 0);
      expect(settings.settings.sync, isNull);
    });

    testWidgets(
      'hesap seçiminde ya da izinde vazgeçilince bir şey yazılmıyor',
      (tester) async {
        await openSync(tester);
        drive.account = null;
        await chooseDrive(tester);
        await chooseAccount(tester);
        expect(drive.interactive, isEmpty);

        drive
          ..account = 'furkan@gmail.com'
          ..results.add(const DriveAuthCancelled());
        await chooseDrive(tester);
        await chooseAccount(tester);
        expect(drive.interactive, [true]);
        expect(sync.inspected, isEmpty);
        expect(settings.settings.sync, isNull);
        expect(find.text('Nereyle eşitlensin?'), findsOneWidget);
      },
    );

    testWidgets('Play hizmetleri izinde yoksa söyleniyor', (tester) async {
      drive.results.add(const DriveAuthUnavailable());
      await openSync(tester);
      await chooseDrive(tester);
      await chooseAccount(tester);
      expect(
        find.text(
          'Bu telefonda Google Play hizmetleri yok ya da kullanılamıyor.',
        ),
        findsOneWidget,
      );
      expect(settings.settings.sync, isNull);
    });

    testWidgets('başka kasa: katılma önerisi; karışık: açılmıyor', (
      tester,
    ) async {
      sync.folder = const FolderMixedVaults();
      await openSync(tester);
      await chooseDrive(tester);
      await chooseAccount(tester);
      expect(
        find.text('Bu Google hesabında birden çok KeyKey kasası var.'),
        findsOneWidget,
      );
      expect(settings.settings.sync, isNull);
      // Senkron açılmadı: masaüstünde saklanan izin bu cihazda kalmaz.
      await tester.tap(find.text('Tamam'));
      await tester.pumpAndSettle();
      expect(drive.forgotten, ['furkan@gmail.com']);
    });

    testWidgets(
      'Google ekranı açıkken kilit erteleniyor, 3 dakikada kilitleniyor',
      (tester) async {
        final choice = Completer<String?>();
        drive.pendingChoice = choice;
        await openSync(tester);
        await chooseDrive(tester);
        await tester.tap(find.text('Google hesabını seç'));
        await tester.pump();
        final container = ProviderScope.containerOf(
          tester.element(find.byType(Scaffold).first),
        );
        expect(container.read(externalActivityGateProvider), isTrue);

        await tester.pump(const Duration(minutes: 3));
        await tester.pump();
        expect(container.read(vaultControllerProvider), isA<VaultLocked>());

        choice.complete('furkan@gmail.com');
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(sync.inspected, isEmpty);
        expect(settings.settings.sync, isNull);
      },
    );

    testWidgets('açıkken yer satırı, kapatma penceresinde Google notu', (
      tester,
    ) async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      await openSync(tester);
      expect(find.text('Yer'), findsOneWidget);
      expect(find.text('Google Drive · furkan@gmail.com'), findsOneWidget);
      expect(find.text('Yeniden bağlan'), findsNothing);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Üçüncü taraf bağlantıları'), findsOneWidget);
    });

    testWidgets('kapatınca bu cihazdaki Google izni unutuluyor', (
      tester,
    ) async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      await openSync(tester);
      await tester.scrollUntilVisible(find.text('Senkronu kapat'), 200);
      await tester.tap(find.text('Senkronu kapat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Kapat'));
      await tester.pumpAndSettle();
      expect(settings.settings.sync, isNull);
      expect(drive.forgotten, ['furkan@gmail.com']);
    });

    testWidgets('izin gerekince Yeniden bağlan: ekranlı izin, sonra eşitleme', (
      tester,
    ) async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      sync.error = const SyncTransportException(
        SyncFailureKind.consentRequired,
      );
      await openSync(tester);
      expect(
        find.text('Google Drive izni yenilenmeli. Yeniden bağlan.'),
        findsOneWidget,
      );
      // Otomatik eşitleme ekran açmadı.
      expect(drive.interactive, isEmpty);
      final before = sync.calls;

      sync.error = null;
      await tester.tap(find.text('Yeniden bağlan'));
      await tester.pumpAndSettle();
      expect(drive.interactive, [true]);
      expect(sync.calls, before + 1);
      expect(find.text('Yeniden bağlan'), findsNothing);
    });

    testWidgets('Yeniden bağlan başarısızsa söylüyor, vazgeçince susuyor', (
      tester,
    ) async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      sync.error = const SyncTransportException(
        SyncFailureKind.consentRequired,
      );
      await openSync(tester);
      final before = sync.calls;

      drive.results.add(const DriveAuthCancelled());
      await tester.tap(find.text('Yeniden bağlan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Google Drive erişimi reddedildi. Yeniden bağlan.'),
        findsNothing,
      );

      drive.results.add(const DriveAuthFailed());
      await tester.tap(find.text('Yeniden bağlan'));
      await tester.pumpAndSettle();
      expect(
        find.text('Google Drive erişimi reddedildi. Yeniden bağlan.'),
        findsOneWidget,
      );
      expect(sync.calls, before);
    });

    testWidgets('hesap uyuşmazlığında Yeniden bağlan yok', (tester) async {
      // Aynı hesabı yeniden istemek bunu düzeltmez; senkron kapatılıp
      // yeniden bağlanılır.
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      sync.error = const SyncTransportException(
        SyncFailureKind.accountMismatch,
      );
      await openSync(tester);
      expect(find.textContaining('Senkronu kapatıp'), findsOneWidget);
      expect(find.text('Yeniden bağlan'), findsNothing);
    });

    testWidgets('Drive hataları Google Drive diye yazıyor', (tester) async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(driveSync),
      );
      sync.error = const SyncTransportException(SyncFailureKind.offline);
      await openSync(tester);
      expect(
        find.text("Google Drive'a ulaşılamadı. Bağlantını denetle."),
        findsOneWidget,
      );
    });
  });
}
