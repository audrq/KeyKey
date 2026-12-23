import 'dart:async';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// İlk kaydı testin istediği an bitiren depo.
class _GatedSaveRepository extends FakeSettingsRepository {
  new(super.settings);

  Completer<void>? gate;

  @override
  Future<AppSettings> save(
    AppSettings settings, {
    AppSettings Function(AppSettings)? change,
  }) async {
    final wait = gate;
    gate = null;
    await wait?.future;
    return await super.save(settings, change: change);
  }
}

void main() {
  late SodiumSumo sodium;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  test('otomatik yedek klasörü yazılıyor ve siliniyor', () async {
    final service = FakeVaultService(sodium);
    final repository = FakeSettingsRepository();
    final container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        settingsRepositoryFactoryProvider.overrideWithValue((_) => repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(settingsControllerProvider, (_, _) {});
    await pumpEventQueue();
    const folder = AutoBackupFolder(uri: 'content://x/tree/1', name: 'KeyKey');

    final controller = container.read(settingsControllerProvider.notifier);
    await controller.setAutoBackupFolder(folder);
    expect(
      container.read(settingsControllerProvider)?.autoBackupFolder?.uri,
      folder.uri,
    );
    expect(repository.settings.autoBackupFolder?.name, 'KeyKey');

    await controller.setAutoBackupFolder(null);
    expect(
      container.read(settingsControllerProvider)?.autoBackupFolder,
      isNull,
    );

    // Okunamayacak bir adres kayda yazılmaz: kaydın tamamı okunamaz olurdu.
    await expectLater(
      controller.setAutoBackupFolder(
        const AutoBackupFolder(uri: 'file://nas/yedek/', name: 'yedek'),
      ),
      throwsFormatException,
    );
    expect(repository.settings.autoBackupFolder, isNull);
    expect(
      container.read(settingsControllerProvider)?.autoBackupFolder,
      isNull,
    );
    expect(repository.settings.autoBackupFolder, isNull);
  });

  // Geçici bir okuma hatası (meşgul veritabanı) ayarları kilit açıkken
  // hiç yüklenmemiş bırakmamalı: senkron kapalı görünür, ayar yazılamazdı.
  test('okuma geçici olarak başarısızsa yeniden deneniyor', () async {
    final service = FakeVaultService(sodium);
    final repository = FakeSettingsRepository()
      ..loadErrors.add(const FileSystemException('meşgul'));
    final container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        settingsRepositoryFactoryProvider.overrideWithValue((_) => repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(settingsControllerProvider, (_, _) {});

    await Future<void>.delayed(const Duration(seconds: 1));

    expect(container.read(settingsControllerProvider), isNotNull);
  });

  test('diskteki ayarlara uygulanan değişiklik yayımlanıyor', () async {
    final service = FakeVaultService(sodium);
    final repository = FakeSettingsRepository(
      AppSettings.defaults.copyWith(autofillCopyOtp: false),
    );
    final container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        settingsRepositoryFactoryProvider.overrideWithValue((_) => repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(settingsControllerProvider, (_, _) {});
    await pumpEventQueue();
    // Otomatik doldurma motoru diskteki ayarı değiştirdi; bellekteki kopya
    // hâlâ eski.
    repository.settings = AppSettings.defaults.copyWith(
      autofillCopyOtp: false,
      plainKeyboard: true,
    );

    await container
        .read(settingsControllerProvider.notifier)
        .setOtpRequireAuth(value: true);

    final published = container.read(settingsControllerProvider)!;
    expect(published.otpRequireAuth, isTrue);
    expect(published.plainKeyboard, isTrue);
    expect(repository.settings.otpRequireAuth, isTrue);
    expect(repository.settings.plainKeyboard, isTrue);
  });

  group('okuma hatası', () {
    FakeSettingsRepository failingRepository() {
      final repository = FakeSettingsRepository(
        const AppSettings(otpRequireAuth: false, autofillCopyOtp: false),
      );
      for (var i = 0; i < 4; i++) {
        repository.loadErrors.add(const FileSystemException('meşgul'));
      }
      return repository;
    }

    ProviderContainer containerFor(FakeSettingsRepository repository) {
      final service = FakeVaultService(sodium);
      return ProviderContainer(
          overrides: [
            vaultServiceProvider.overrideWithValue(service),
            initialVaultStatusProvider.overrideWithValue(
              VaultOpen(service.newSession()),
            ),
            settingsRepositoryFactoryProvider.overrideWithValue(
              (_) => repository,
            ),
          ],
        )
        ..listen(settingsControllerProvider, (_, _) {})
        ..listen(settingsLoadFailedProvider, (_, _) {});
    }

    test('denemeler bitince bayrak yanıyor, yeniden deneme okuyor', () {
      fakeAsync((async) {
        final repository = failingRepository();
        final container = containerFor(repository);
        addTearDown(container.dispose);
        async.flushMicrotasks();
        expect(container.read(settingsControllerProvider), isNull);
        expect(container.read(settingsLoadFailedProvider), isFalse);

        async.elapse(const Duration(seconds: 5));
        expect(container.read(settingsControllerProvider), isNull);
        expect(container.read(settingsLoadFailedProvider), isTrue);

        unawaited(container.read(settingsControllerProvider.notifier).retry());
        async.flushMicrotasks();
        expect(container.read(settingsLoadFailedProvider), isFalse);
        expect(
          container.read(settingsControllerProvider)?.autofillCopyOtp,
          isFalse,
        );
      });
    });

    test('kilit bayrağı sıfırlıyor', () {
      fakeAsync((async) {
        final container = containerFor(failingRepository());
        addTearDown(container.dispose);
        async
          ..flushMicrotasks()
          ..elapse(const Duration(seconds: 5));
        expect(container.read(settingsLoadFailedProvider), isTrue);

        container.read(vaultControllerProvider.notifier).lock();

        expect(container.read(settingsControllerProvider), isNull);
        expect(container.read(settingsLoadFailedProvider), isFalse);
      });
    });

    test('Exception dışı hata ve başarısız yeniden deneme bayrağı geri '
        'getiriyor', () {
      fakeAsync((async) {
        final repository = FakeSettingsRepository(
          const AppSettings(otpRequireAuth: false, autofillCopyOtp: false),
        )..loadErrors.addAll(List.filled(4, StateError('isolate öldü')));
        final container = containerFor(repository);
        addTearDown(container.dispose);
        async.flushMicrotasks();
        expect(container.read(settingsLoadFailedProvider), isFalse);

        async.elapse(const Duration(seconds: 5));
        expect(container.read(settingsControllerProvider), isNull);
        expect(container.read(settingsLoadFailedProvider), isTrue);

        repository.loadErrors.addAll(
          List.filled(4, StateError('isolate öldü')),
        );
        unawaited(container.read(settingsControllerProvider.notifier).retry());
        async.flushMicrotasks();
        expect(container.read(settingsLoadFailedProvider), isFalse);
        async.elapse(const Duration(seconds: 5));
        expect(container.read(settingsLoadFailedProvider), isTrue);
      });
    });
  });

  test('peş peşe iki değişiklik birbirini ezmiyor', () async {
    const folder = AutoBackupFolder(uri: 'content://x/tree/1', name: 'KeyKey');
    final service = FakeVaultService(sodium);
    final repository = _GatedSaveRepository(
      AppSettings.defaults.withAutoBackupFolder(folder),
    );
    final container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        settingsRepositoryFactoryProvider.overrideWithValue((_) => repository),
      ],
    );
    addTearDown(container.dispose);
    container.listen(settingsControllerProvider, (_, _) {});
    await pumpEventQueue();
    final controller = container.read(settingsControllerProvider.notifier);
    final gate = repository.gate = Completer<void>();
    final at = DateTime.utc(2026, 11, 18, 22);

    final off = controller.setAutoBackupFolder(null);
    final recorded = controller.recordBackup(at);
    gate.complete();
    await Future.wait([off, recorded]);

    final settings = container.read(settingsControllerProvider);
    expect(settings?.autoBackupFolder, isNull);
    expect(settings?.lastBackupAt, at);
    expect(repository.settings.autoBackupFolder, isNull);
    expect(repository.settings.lastBackupAt, at);
  });
}
