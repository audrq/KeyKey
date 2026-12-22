import 'dart:async';

import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/drive_auth.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/backup/application/auto_backup_controller.dart';
import 'package:keykey/features/lock/application/lock_notice.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/remote_wipe_notice_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/data/sync_stop_note.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/data/record_content.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../core/storage/test_data.dart';
import '../../support/fake_sync_service.dart';
import '../../support/fake_vault_service.dart';

void main() {
  late SodiumSumo sodium;
  late FakeSyncService sync;
  late FakeSettingsRepository settings;
  late DateTime clock;

  final syncSettings = WebDavSyncSettings(
    folder: Uri.parse('https://bulut.example.com/dav/KeyKey/'),
    username: 'ayse',
    appPassword: 'uygulama-parolasi',
  );

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    sync = FakeSyncService();
    settings = FakeSettingsRepository(
      AppSettings.defaults.withSync(syncSettings),
    );
    clock = DateTime.utc(2026, 11, 20, 12);
  });

  late int forcedBackups;
  late int loginLoads;
  late int otpLoads;
  late int cardLoads;
  late int noteLoads;
  late VaultStore marksStore;
  late FakeDriveAuth driveAuth;

  ProviderContainer open() {
    forcedBackups = 0;
    loginLoads = 0;
    otpLoads = 0;
    cardLoads = 0;
    noteLoads = 0;
    final database = VaultDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    marksStore = VaultStore(database);
    driveAuth = FakeDriveAuth();
    final service = FakeVaultService(sodium);
    final container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        settingsRepositoryFactoryProvider.overrideWithValue((_) => settings),
        loginRepositoryFactoryProvider.overrideWithValue(
          (_) => _CountingLoginRepository(() => loginLoads++),
        ),
        otpRepositoryFactoryProvider.overrideWithValue(
          (_) => _CountingOtpRepository(() => otpLoads++),
        ),
        cardRepositoryFactoryProvider.overrideWithValue(
          (_) => _CountingRecordRepository<CardContent>(() => cardLoads++),
        ),
        noteRepositoryFactoryProvider.overrideWithValue(
          (_) => _CountingRecordRepository<NoteContent>(() => noteLoads++),
        ),
        syncServiceProvider.overrideWithValue(sync),
        syncClockProvider.overrideWithValue(() => clock),
        syncMarksProvider.overrideWithValue(
          (session) =>
              SyncMarks(store: marksStore, session: session, sodium: sodium),
        ),
        driveAuthProvider.overrideWithValue(driveAuth),
        autoBackupControllerProvider.overrideWith(
          () => _RecordingAutoBackup(() => forcedBackups++),
        ),
      ],
    );
    addTearDown(container.dispose);
    container.listen(syncControllerProvider, (_, _) {});
    return container;
  }

  SyncController controller(ProviderContainer c) =>
      c.read(syncControllerProvider.notifier);

  group('dur notu', () {
    // Tasarım: resources/docs/senkron-durdurma.md, "Eşitlemede not denetimi".
    final at = DateTime.utc(2026, 12, 5, 9);

    SyncStoppedException stop({String? byName = 'Telefon'}) =>
        SyncStoppedException(
          note: SyncStopNote(
            by: 'b2c3d4',
            byName: byName,
            at: at,
            wipe: false,
            targets: const {},
          ),
          wipe: false,
        );

    /// Kasa açılınca kendiliğinden başlayan ilk eşitlemenin bitmesi.
    Future<void> firstSync(ProviderContainer c) async {
      for (var i = 0; i < 200; i++) {
        if (sync.calls > 0 && !c.read(syncControllerProvider).running) return;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('ilk eşitleme bitmedi');
    }

    SyncMarks marks(ProviderContainer c) => SyncMarks(
      store: marksStore,
      session: (c.read(vaultControllerProvider) as VaultOpen).session,
      sodium: sodium,
    );

    test('duran cihaz senkronu kapatıyor ve nedenini söylüyor', () async {
      sync.error = stop();
      final container = open();
      await firstSync(container);

      expect(settings.settings.sync, isNull);
      expect(sync.left, 1);
      expect(container.read(syncControllerProvider).enabled, isFalse);
      final notice = controller(container).consumeNotice();
      expect(notice, isA<StoppedByDevice>());
      expect((notice! as StoppedByDevice).name, 'Telefon');
      final stopped = (await marks(container).readStopped())!;
      expect(stopped.by, 'b2c3d4');
      expect(stopped.byName, 'Telefon');
      expect(stopped.at.isAtSameMomentAs(at), isTrue);
      expect(driveAuth.forgotten, isEmpty);

      await controller(container).syncNow();
      expect(sync.calls, 1);
    });

    test('adı olmayan cihaz kimliğiyle söyleniyor', () async {
      sync.error = stop(byName: null);
      final container = open();
      await firstSync(container);
      final notice = controller(container).consumeNotice()! as StoppedByDevice;
      expect(notice.name, 'b2c3d4');
    });

    test('Drive izni bu cihazda unutuluyor', () async {
      settings = FakeSettingsRepository(
        AppSettings.defaults.withSync(
          DriveSyncSettings(account: 'furkan@example.com'),
        ),
      );
      sync.error = stop();
      final container = open();
      await firstSync(container);
      expect(settings.settings.sync, isNull);
      expect(driveAuth.forgotten, ['furkan@example.com']);
    });

    test('silme isteyen not kasayı siliyor', () async {
      sync.error = SyncStoppedException(
        note: SyncStopNote(
          by: 'b2c3d4',
          byName: 'Telefon',
          at: at,
          wipe: true,
          targets: {'a1b2c3': at},
        ),
        wipe: true,
      );
      final container = open();
      final service = container.read(vaultServiceProvider) as FakeVaultService;
      container.listen(remoteWipeNoticeProvider, (_, _) {});
      await firstSync(container);
      for (var i = 0; i < 100 && service.erased == 0; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      expect(service.erased, 1);
      expect(container.read(vaultControllerProvider), isA<VaultNotSetUp>());
      expect(container.read(remoteWipeNoticeProvider), isTrue);
      // Önce kendi dosyası, kasa silindikten sonra kendi notu.
      expect(sync.events, ['sync', 'remove', 'leave']);
      expect(controller(container).consumeNotice(), isNull);
    });

    test('kasa silinemezse ayar ve not yerinde kalıyor', () async {
      sync.error = SyncStoppedException(
        note: SyncStopNote(
          by: 'b2c3d4',
          at: at,
          wipe: true,
          targets: {'a1b2c3': at},
        ),
        wipe: true,
      );
      final container = open();
      (container.read(vaultServiceProvider) as FakeVaultService).eraseError =
          Exception('meşgul');
      await firstSync(container);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      // Sonraki eşitleme notu yeniden görür ve yeniden dener.
      expect(settings.settings.sync, isNotNull);
      expect(sync.left, 0);
      // Kilit ekranı neden kilitlendiğini söyler.
      expect(container.read(lockNoticeProvider), isTrue);
    });

    test('kilitlenince durma uygulanmıyor, not klasörde kalıyor', () {
      fakeAsync((async) {
        sync
          ..gate = Completer()
          ..error = stop();
        final container = open();
        async.elapse(const Duration(seconds: 1));
        expect(sync.calls, 1);

        container.read(vaultControllerProvider.notifier).lock();
        sync.gate!.complete();
        async.elapse(const Duration(seconds: 1));

        // Ayar yerinde, klasöre dokunulmadı: bir sonraki açılışta eşitleme
        // notu yeniden görür ve durur.
        expect(settings.settings.sync, isNotNull);
        expect(sync.left, 0);
      });
    });
  });

  test('kasa açılınca bir eşitleme, sonuç ayarlara yazılıyor', () {
    fakeAsync((async) {
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      expect(settings.settings.sync!.lastDigest, FakeSyncService.digest);
      expect(settings.settings.sync!.lastSyncAt, sync.at);
      final status = container.read(syncControllerProvider);
      expect(status.enabled, isTrue);
      expect(status.running, isFalse);
      expect(status.lastSyncAt, sync.at);
      expect(status.devices.single.self, isTrue);

      async.elapse(const Duration(seconds: 30));
      expect(sync.calls, 1);
    });
  });

  test('peş peşe üç değişiklik 5 sn sonra tek eşitleme', () {
    fakeAsync((async) {
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);

      final logins = container.read(loginsControllerProvider.notifier);
      unawaited(logins.add(const LoginContent(name: 'A')));
      async.elapse(const Duration(seconds: 2));
      controller(container).onRecordsChanged();
      async.elapse(const Duration(seconds: 2));
      controller(container).onRecordsChanged();
      async.elapse(const Duration(seconds: 4));
      expect(sync.calls, 1);
      async.elapse(const Duration(seconds: 2));
      expect(sync.calls, 2);
    });
  });

  test('öne gelince son eşitlemeden 60 sn geçtiyse eşitleniyor', () {
    fakeAsync((async) {
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);

      clock = clock.add(const Duration(seconds: 59));
      controller(container).onResumed();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);

      clock = clock.add(const Duration(seconds: 1));
      controller(container).onResumed();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);
    });
  });

  test('sürerken gelen istekler bittikten sonra tek eşitleme', () {
    fakeAsync((async) {
      sync.gate = Completer();
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      expect(container.read(syncControllerProvider).running, isTrue);

      SyncStatus? first;
      unawaited(controller(container).syncNow().then((s) => first = s));
      unawaited(controller(container).syncNow());
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);

      sync.gate!.complete();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);
      expect(first?.lastSyncAt, sync.at);
      expect(container.read(syncControllerProvider).running, isFalse);
      async.elapse(const Duration(seconds: 30));
      expect(sync.calls, 2);
    });
  });

  test('sürerken kilitlenirse sonuç atılıyor', () {
    fakeAsync((async) {
      sync.gate = Completer();
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);

      container.read(vaultControllerProvider.notifier).lock();
      sync.gate!.complete();
      async.elapse(const Duration(seconds: 1));

      expect(settings.settings.sync!.lastDigest, isNull);
      final status = container.read(syncControllerProvider);
      expect(status.lastSyncAt, isNull);
      expect(status.enabled, isFalse);
    });
  });

  test('sürerken kilitlenirse kilit ekranı diskteki üst bilgiyi alıyor', () {
    fakeAsync((async) {
      sync.gate = Completer();
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      final service = container.read(vaultServiceProvider) as FakeVaultService;

      container.read(vaultControllerProvider.notifier).lock();
      // Kilitten hemen önce başlamış eşitleme yuvaları değiştirip yazdı.
      final written = service.header.withRecoverySlot(
        sampleHeader(fill: 2).recoverySlot,
      );
      service.storedHeader = written;
      sync.gate!.complete();
      async.elapse(const Duration(seconds: 1));

      final status = container.read(vaultControllerProvider);
      expect(status, isA<VaultLocked>());
      expect((status as VaultLocked).header, same(written));
    });
  });

  test('kilitten sonra bellek yenileniyor', () {
    fakeAsync((async) {
      final container = open();
      async.elapse(const Duration(seconds: 1));
      final vault = container.read(vaultControllerProvider.notifier)..lock();
      async.elapse(const Duration(seconds: 1));
      unawaited(vault.unlockWithPassword(FakeVaultService.correctPassword));
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);
      expect(sync.caches[0], isNot(same(sync.caches[1])));
    });
  });

  test('ana parola ya da kurtarma anahtarı değişince hemen eşitleniyor', () {
    fakeAsync((async) {
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      final vault = container.read(vaultControllerProvider.notifier);

      // Eski parolayla açılan dosya sunucuda beklemesin.
      unawaited(
        vault.changePassword(
          currentPassword: FakeVaultService.correctPassword,
          newPassword: 'yepyeni-Ana-Parola-58',
        ),
      );
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);

      // Yanlış parolada üst bilgi değişmez.
      unawaited(
        vault.changePassword(
          currentPassword: 'yanlis-Ana-Parola-1',
          newPassword: 'yepyeni-Ana-Parola-58',
        ),
      );
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);

      PendingRecoveryKey? pending;
      unawaited(
        vault
            .prepareNewRecoveryKey(FakeVaultService.correctPassword)
            .then((result) => pending = result.$2),
      );
      async.elapse(const Duration(seconds: 1));
      // Hazırlamak diske yazmaz.
      expect(sync.calls, 2);
      unawaited(
        vault.confirmNewRecoveryKey(pending!, FakeVaultService.newRecoveryKey),
      );
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 3);
    });
  });

  test('senkron kapalıyken hiçbir tetik eşitlemiyor', () {
    fakeAsync((async) {
      settings.settings = AppSettings.defaults;
      final container = open();
      async.elapse(const Duration(seconds: 1));
      unawaited(
        container
            .read(vaultControllerProvider.notifier)
            .changePassword(
              currentPassword: FakeVaultService.correctPassword,
              newPassword: 'yepyeni-Ana-Parola-58',
            ),
      );
      controller(container)
        ..onRecordsChanged()
        ..onResumed();
      SyncStatus? status;
      unawaited(controller(container).syncNow().then((s) => status = s));
      async.elapse(const Duration(seconds: 10));
      expect(sync.calls, 0);
      expect(status?.enabled, isFalse);
    });
  });

  test('hata türü durumda, başarı onu temizliyor', () {
    fakeAsync((async) {
      sync.error = const SyncTransportException(SyncFailureKind.unauthorized);
      final container = open();
      async.elapse(const Duration(seconds: 1));
      expect(
        container.read(syncControllerProvider).failure,
        SyncFailureKind.unauthorized,
      );
      expect(settings.settings.sync!.lastDigest, isNull);

      sync.error = const OtherVaultException();
      unawaited(controller(container).syncNow());
      async.elapse(const Duration(seconds: 1));
      expect(container.read(syncControllerProvider).otherVault, isTrue);

      sync.error = null;
      unawaited(controller(container).syncNow());
      async.elapse(const Duration(seconds: 1));
      final status = container.read(syncControllerProvider);
      expect(status.failure, isNull);
      expect(status.otherVault, isFalse);
    });
  });

  test('parola ya da kurtarma değişikliği bir kez bildiriliyor', () {
    fakeAsync((async) {
      sync.issues = const [PasswordAdopted(), ClockAhead('b2c3d4')];
      final container = open();
      async.elapse(const Duration(seconds: 1));
      final status = container.read(syncControllerProvider);
      expect(status.issues, hasLength(2));
      expect(controller(container).consumeNotice(), isA<PasswordAdopted>());
      expect(controller(container).consumeNotice(), isNull);
    });
  });

  test('kasa değişince listeler yeniden okunuyor', () {
    fakeAsync((async) {
      sync
        ..changedLocal = true
        ..gate = Completer();
      final container = open();
      final states = <OtpsState>[];
      container.listen(otpsControllerProvider, (_, next) => states.add(next));
      async.elapse(const Duration(seconds: 1));
      expect(container.read(otpsControllerProvider), isA<OtpsLoaded>());
      states.clear();
      // Ekranların elindeki denetleyiciler (geri al, HOTP) yeniden okumadan
      // sonra da çalışmalı. Riverpod 3.5 yeniden kurarken aynı nesneyi
      // kullanıyor; bu değişirse burası söyler.
      final otps = container.read(otpsControllerProvider.notifier);
      final cards = container.read(cardsControllerProvider.notifier);
      final notes = container.read(notesControllerProvider.notifier);

      sync.gate!.complete();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      expect(states.first, isA<OtpsLoading>());
      expect(states.last, isA<OtpsLoaded>());
      expect(container.read(otpsControllerProvider.notifier), same(otps));
      expect(container.read(cardsControllerProvider.notifier), same(cards));
      expect(container.read(notesControllerProvider.notifier), same(notes));
    });
  });

  test('ayar yazılamasa da senkron oturum boyunca ölmüyor', () {
    // N4: recordSync başka bir hatayla düşünce _run fırlatıyor, kuyruktaki
    // istek hiç temizlenmiyordu; sonraki her istek aynı hatayı alıyordu.
    fakeAsync((async) {
      sync.gate = Completer();
      final container = open();
      async.elapse(const Duration(seconds: 1));
      settings.saveError = Exception('disk dolu');
      // İlk eşitleme sürerken ikinci istek kuyruğa girer.
      unawaited(controller(container).syncNow());
      sync.gate!.complete();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 2);
      expect(container.read(syncControllerProvider).running, isFalse);

      settings.saveError = null;
      unawaited(controller(container).syncNow());
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 3);
      expect(settings.settings.sync!.lastSyncAt, sync.at);
      expect(container.read(syncControllerProvider).running, isFalse);
    });
  });

  test(
    'yerel veriyi değiştiren eşitlemeden sonra otomatik yedek yazılıyor',
    () {
      // N2: gelen kayıt öteki telefonun eski updatedAt'ini taşır; değişiklik
      // ölçütü onu görmez. Eşitleme yerel veriyi değiştirdiyse yedek zorlanır.
      fakeAsync((async) {
        sync.changedLocal = true;
        open();
        async.elapse(const Duration(seconds: 1));
        expect(sync.calls, 1);
        expect(forcedBackups, 1);
      });
    },
  );

  test('yerel veriyi değiştirmeyen eşitleme yedek zorlamıyor', () {
    fakeAsync((async) {
      open();
      async.elapse(const Duration(seconds: 1));
      expect(sync.calls, 1);
      expect(forcedBackups, 0);
    });
  });

  group('yerel birleşmeden sonra hata', () {
    /// Açılışta dört listeyi yükler, ardından sayaçları sıfırlar.
    void loadAllLists(ProviderContainer container, FakeAsync async) {
      container
        ..listen(loginsControllerProvider, (_, _) {})
        ..listen(otpsControllerProvider, (_, _) {})
        ..listen(cardsControllerProvider, (_, _) {})
        ..listen(notesControllerProvider, (_, _) {});
      async.elapse(const Duration(seconds: 1));
      expect(container.read(loginsControllerProvider), isA<LoginsLoaded>());
      expect(container.read(otpsControllerProvider), isA<OtpsLoaded>());
      expect(
        container.read(cardsControllerProvider),
        isA<RecordsLoaded<CardContent>>(),
      );
      expect(
        container.read(notesControllerProvider),
        isA<RecordsLoaded<NoteContent>>(),
      );
    }

    test('birleştirme yazıldıktan sonra yükleme düşerse listeler yenilenir, '
        'hata görünür, son eşitleme zamanı ilerlemez', () {
      fakeAsync((async) {
        final previousAt = DateTime.utc(2026, 11, 19, 10);
        sync
          ..at = previousAt
          ..changedLocal = false;
        final container = open();
        loadAllLists(container, async);
        expect(container.read(syncControllerProvider).lastSyncAt, previousAt);

        final loginsBefore = loginLoads;
        final otpsBefore = otpLoads;
        final cardsBefore = cardLoads;
        final notesBefore = noteLoads;

        sync
          ..at = DateTime.utc(2026, 11, 20, 15)
          ..changedLocal = true
          ..issues = const [PasswordAdopted(), RecoveryAdopted()]
          ..error = const SyncTransportException(SyncFailureKind.unauthorized);
        unawaited(controller(container).syncNow());
        async.elapse(const Duration(seconds: 1));

        expect(loginLoads - loginsBefore, 1);
        expect(otpLoads - otpsBefore, 1);
        expect(cardLoads - cardsBefore, 1);
        expect(noteLoads - notesBefore, 1);
        expect(forcedBackups, 1);
        expect(controller(container).consumeNotice(), isA<PasswordAdopted>());
        expect(controller(container).consumeNotice(), isA<RecoveryAdopted>());
        expect(controller(container).consumeNotice(), isNull);

        final status = container.read(syncControllerProvider);
        expect(status.failure, SyncFailureKind.unauthorized);
        expect(status.lastSyncAt, previousAt);
        expect(settings.settings.sync!.lastSyncAt, previousAt);
      });
    });

    test(
      'birleştirme yazıldıktan sonra taşıyıcı dışı hata da listeleri yeniler',
      () {
        fakeAsync((async) {
          final container = open();
          loadAllLists(container, async);
          final loginsBefore = loginLoads;
          final otpsBefore = otpLoads;

          sync
            ..changedLocal = true
            ..issues = const [PasswordAdopted()]
            ..error = Exception('cihaz adı okunamadı');
          unawaited(controller(container).syncNow());
          async.elapse(const Duration(seconds: 1));

          expect(loginLoads - loginsBefore, 1);
          expect(otpLoads - otpsBefore, 1);
          expect(forcedBackups, 1);
          expect(controller(container).consumeNotice(), isA<PasswordAdopted>());
          expect(
            container.read(syncControllerProvider).failure,
            SyncFailureKind.badResponse,
          );
          expect(
            settings.settings.sync!.lastSyncAt,
            DateTime.utc(2026, 11, 20, 12),
          );
        });
      },
    );

    test('hiçbir şey birleşmeden düşen eşitleme listeleri yenilemez', () {
      fakeAsync((async) {
        final container = open();
        loadAllLists(container, async);
        final loginsBefore = loginLoads;
        final otpsBefore = otpLoads;
        final cardsBefore = cardLoads;
        final notesBefore = noteLoads;

        sync
          ..changedLocal = false
          ..issues = const [PasswordAdopted()]
          ..error = const SyncTransportException(SyncFailureKind.offline);
        unawaited(controller(container).syncNow());
        async.elapse(const Duration(seconds: 1));

        expect(loginLoads, loginsBefore);
        expect(otpLoads, otpsBefore);
        expect(cardLoads, cardsBefore);
        expect(noteLoads, notesBefore);
        expect(forcedBackups, 0);
        expect(controller(container).consumeNotice(), isNull);
        expect(
          container.read(syncControllerProvider).failure,
          SyncFailureKind.offline,
        );
      });
    });

    test('başarılı eşitlemede yenileme ve bildirim bir kez yapılır', () {
      fakeAsync((async) {
        final container = open();
        loadAllLists(container, async);
        final loginsBefore = loginLoads;
        final otpsBefore = otpLoads;
        final cardsBefore = cardLoads;
        final notesBefore = noteLoads;

        sync
          ..changedLocal = true
          ..issues = const [PasswordAdopted()]
          ..error = null;
        unawaited(controller(container).syncNow());
        async.elapse(const Duration(seconds: 1));

        expect(loginLoads - loginsBefore, 1);
        expect(otpLoads - otpsBefore, 1);
        expect(cardLoads - cardsBefore, 1);
        expect(noteLoads - notesBefore, 1);
        expect(forcedBackups, 1);
        expect(controller(container).consumeNotice(), isA<PasswordAdopted>());
        expect(controller(container).consumeNotice(), isNull);
      });
    });

    test(
      'birleştirmeden sonra hata çıkmadan kasa kilitlenirse yenileme yapılmaz, '
      'kilit üst bilgisi güncellenir',
      () {
        fakeAsync((async) {
          sync
            ..gate = Completer()
            ..changedLocal = true
            ..issues = const [PasswordAdopted()]
            ..error = const SyncTransportException(SyncFailureKind.offline);
          final container = open();
          async.elapse(const Duration(seconds: 1));
          final service =
              container.read(vaultServiceProvider) as FakeVaultService;

          container.read(vaultControllerProvider.notifier).lock();
          final written = service.header.withRecoverySlot(
            sampleHeader(fill: 3).recoverySlot,
          );
          service.storedHeader = written;
          sync.gate!.complete();
          async.elapse(const Duration(seconds: 1));

          expect(forcedBackups, 0);
          expect(controller(container).consumeNotice(), isNull);
          final status = container.read(vaultControllerProvider);
          expect(status, isA<VaultLocked>());
          expect((status as VaultLocked).header, same(written));
        });
      },
    );
  });
}

class _CountingLoginRepository extends FakeLoginRepository {
  new(this._onLoad);

  final void Function() _onLoad;

  @override
  Future<LoadedLogins> loadAll() {
    _onLoad();
    return super.loadAll();
  }
}

class _CountingOtpRepository extends FakeOtpRepository {
  new(this._onLoad);

  final void Function() _onLoad;

  @override
  Future<LoadedOtps> loadAll() {
    _onLoad();
    return super.loadAll();
  }
}

class _CountingRecordRepository<C extends VaultItemContent<C>>
    extends FakeRecordRepository<C> {
  new(this._onLoad);

  final void Function() _onLoad;

  @override
  Future<LoadedRecords<C>> loadAll() {
    _onLoad();
    return super.loadAll();
  }
}

/// Zorla yedek isteklerini sayar, dosya yazmaz.
class _RecordingAutoBackup extends AutoBackupController {
  new(this._onForced);

  final void Function() _onForced;

  @override
  AutoBackupStatus build() => const AutoBackupStatus();

  @override
  Future<bool> backUpNow() async {
    _onForced();
    return true;
  }
}
