import 'dart:async';
import 'dart:typed_data';

import 'package:drift/drift.dart'
    show ApplyInterceptor, QueryExecutor, QueryInterceptor, TransactionExecutor;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/application/backup_service.dart';
import 'package:keykey/features/backup/application/restore_service.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/data/sync_stop_note.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/recent_records_store.dart';
import 'package:sodium/sodium_sumo.dart';

/// Bellekte bir senkron klasörü. Her yazma yeni bir ETag verir.
final class FakeSyncTransport implements SyncTransport {
  final files = <String, ({Uint8List bytes, String etag, DateTime at})>{};
  int reads = 0;
  int writes = 0;
  bool failReads = false;
  bool failWrites = false;
  bool failDeletes = false;

  /// Listelendikten sonra, okunmadan silinecek dosya (başka telefon o an
  /// senkronu kapattı).
  String? vanishOnRead;

  /// Okununca sunucu hatası veren dosya.
  String? failReadOf;
  var _counter = 0;
  DateTime clock = DateTime.utc(2026, 11, 20, 12);

  void put(String name, Uint8List bytes) {
    files[name] = (bytes: bytes, etag: '"${++_counter}"', at: clock);
  }

  @override
  Future<void> ensureFolder() async {}

  @override
  Future<List<RemoteFile>> list() async => [
    for (final e in files.entries)
      RemoteFile(
        name: e.key,
        etag: e.value.etag,
        size: e.value.bytes.length,
        modified: e.value.at,
      ),
  ];

  @override
  Future<Uint8List> read(String name) async {
    if (failReads) {
      throw const SyncTransportException(SyncFailureKind.offline);
    }
    if (name == failReadOf) {
      throw const SyncTransportException(SyncFailureKind.server);
    }
    if (name == vanishOnRead) {
      files.remove(name);
      throw const SyncTransportException(SyncFailureKind.notFound);
    }
    reads++;
    return files[name]!.bytes;
  }

  @override
  Future<void> write(String name, Uint8List bytes) async {
    if (failWrites) {
      throw const SyncTransportException(SyncFailureKind.server);
    }
    writes++;
    put(name, bytes);
  }

  @override
  Future<void> delete(String name) async {
    if (failDeletes) {
      throw const SyncTransportException(SyncFailureKind.server);
    }
    files.remove(name);
  }
}

final class _LockOnDeriveSodium implements SodiumSumo {
  new(this._inner, this._session);

  final SodiumSumo _inner;
  final VaultSession _session;
  late final CryptoSumo _crypto = _LockOnDeriveCrypto(_inner.crypto, _session);

  @override
  CryptoSumo get crypto => _crypto;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _LockOnDeriveCrypto implements CryptoSumo {
  new(this._inner, this._session);

  final CryptoSumo _inner;
  final VaultSession _session;
  late final KdfHkdf _kdf = _LockOnDeriveHkdf(_inner.kdfHkdfSha256, _session);

  @override
  KdfHkdf get kdfHkdfSha256 => _kdf;

  @override
  SecretStream get secretStream => _inner.secretStream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _LockOnDeriveHkdf implements KdfHkdf {
  new(this._inner, this._session);

  final KdfHkdf _inner;
  final VaultSession _session;

  @override
  SecureKey expand({
    required SecureKey masterKey,
    required String context,
    required int outLen,
  }) {
    final key = _inner.expand(
      masterKey: masterKey,
      context: context,
      outLen: outLen,
    );
    _session.dispose();
    return key;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// İşlem dışında üst bilgi tablosunu okuyan sorguları sayar.
final class _MetaReads extends QueryInterceptor {
  bool recording = false;
  int outside = 0;

  @override
  Future<List<Map<String, Object?>>> runSelect(
    QueryExecutor executor,
    String statement,
    List<Object?> args,
  ) {
    if (recording &&
        statement.contains('vault_meta') &&
        executor is! TransactionExecutor) {
      outside++;
    }
    return super.runSelect(executor, statement, args);
  }
}

/// Aynı kasayı taşıyan bir telefon: kendi SQLite'ı ve oturumu.
final class _Phone {
  new(this.device, this.database, this.store, this.session, this.service);

  final String device;
  final VaultDatabase database;
  final VaultStore store;
  final VaultSession session;
  final SyncService service;
  final cache = SyncCache();
  late SyncSettings settings = WebDavSyncSettings(
    folder: Uri.parse('https://bulut.example.com/dav/KeyKey/'),
    username: 'ayse',
    appPassword: 'uygulama-parolasi',
  );

  Future<SyncResult> sync() async {
    final result = await service.sync(session, settings, cache: cache);
    settings = settings.withLastSync(result.at, result.digest);
    return result;
  }

  Future<void> close() async {
    session.dispose();
    await database.close();
  }
}

void main() {
  late SodiumSumo sodium;
  late FakeSyncTransport folder;
  final phones = <_Phone>[];
  var now = DateTime.utc(2026, 11, 20, 12);

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    folder = FakeSyncTransport();
    now = DateTime.utc(2026, 11, 20, 12);
  });

  tearDown(() async {
    for (final phone in phones) {
      await phone.close();
    }
    phones.clear();
  });

  SyncService service(VaultStore store, String device) => SyncService(
    store: store,
    codec: BackupCodec(sodium),
    sodium: sodium,
    transport: (_) => folder,
    device: device,
    deviceName: () async => 'Telefon $device',
    now: () => now,
  );

  /// Yeni bir kasa kurar.
  Future<_Phone> first(String device, {QueryInterceptor? interceptor}) async {
    final executor = NativeDatabase.memory();
    final database = VaultDatabase(
      interceptor == null ? executor : executor.interceptWith(interceptor),
    );
    final store = VaultStore(database);
    final vaults = VaultService(sodium: sodium, store: store);
    final pending = await vaults.prepareVault('Ana-Parola-2026');
    final session = await vaults.confirmRecoveryKey(
      pending,
      pending.recoveryKeyText,
    );
    final phone = _Phone(
      device,
      database,
      store,
      session,
      service(store, device),
    );
    phones.add(phone);
    return phone;
  }

  /// [other] ile aynı kasayı taşıyan ikinci telefon.
  Future<_Phone> second(_Phone other, String device) async {
    final database = VaultDatabase(NativeDatabase.memory());
    final store = VaultStore(database);
    await store.createVault(other.session.header);
    final key = sodium.secureCopy(other.session.vaultKey.extractBytes());
    final session = VaultService(
      sodium: sodium,
      store: store,
    ).openRestoredSession(other.session.header, key);
    final phone = _Phone(
      device,
      database,
      store,
      session,
      service(store, device),
    );
    phones.add(phone);
    return phone;
  }

  Uint8List id(int n) => Uint8List(16)..[15] = n;

  Future<void> addLogin(_Phone phone, int n, {String name = 'Site'}) =>
      phone.store.putRecord(
        StoredRecord(
          id: id(n),
          type: 'login',
          blob: phone.session.records.encrypt(
            recordId: id(n),
            type: 'login',
            plainText: LoginContent(name: name).toJsonBytes(),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      );

  Future<void> addSettings(_Phone phone) => phone.store.putRecord(
    StoredRecord(
      id: Uint8List(16),
      type: 'settings',
      blob: phone.session.records.encrypt(
        recordId: Uint8List(16),
        type: 'settings',
        plainText: AppSettings.defaults.toJsonBytes(),
      ),
      createdAt: now,
      updatedAt: now,
    ),
  );

  Future<String> loginName(_Phone phone, int n) async {
    final stored = (await phone.store.getRecord(id(n)))!;
    return LoginContent.fromJsonBytes(
      phone.session.records.decrypt(
        recordId: stored.id,
        type: stored.type,
        blob: stored.blob,
      ),
    ).name;
  }

  Future<List<int>> loginIds(_Phone phone) async => [
    for (final r in await phone.store.allRecords())
      if (r.type == 'login') r.id[15],
  ]..sort();

  group('aynı anda yazma', () {
    test('eşitleme sırasında kaydedilen değişiklik ezilmiyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1, name: 'Eski');
      await a.sync();
      final b = await second(a, 'b2c3d4');
      await b.sync();
      now = now.add(const Duration(minutes: 1));
      await addLogin(b, 1, name: 'B');
      await b.sync();
      now = now.add(const Duration(minutes: 1));

      // A'da kullanıcı, eşitleme yerel durumu okuduktan hemen sonra kaydı
      // değiştiriyor (otomatik doldurma ya da düzenleme ekranı).
      Future<void>? edit;
      var armed = true;
      final service = SyncService(
        store: a.store,
        codec: BackupCodec(sodium),
        sodium: sodium,
        transport: (_) => folder,
        device: 'a1b2c3',
        deviceName: () async => 'Telefon a1b2c3',
        now: () {
          if (armed) {
            armed = false;
            edit = Zone.root.run(() => addLogin(a, 1, name: 'A yeni'));
          }
          return now;
        },
      );
      await service.sync(a.session, a.settings);
      await edit;

      expect(await loginName(a, 1), 'A yeni');
    });

    // Üst bilgi ve yuva zamanları ayrı ayrı okunursa araya giren bir parola
    // değişikliği eski yuvayı yeni zamanla yükletir; öteki telefonlar
    // parolayı geri alabilir. Birleşmiş durum da aynı işlemde okunmalı.
    test('birleşmiş durum işlem içinde okunuyor', () async {
      final recorder = _MetaReads();
      final a = await first('a1b2c3', interceptor: recorder);
      await addLogin(a, 1);
      await a.sync();
      final b = await second(a, 'b2c3d4');
      await addLogin(b, 2);
      await b.sync();

      recorder
        ..outside = 0
        ..recording = true;
      final result = await a.sync();
      recorder.recording = false;

      expect(result.changedLocal, isTrue);
      expect(recorder.outside, 0);
    });

    test('kasa bu arada başka bir kasayla değiştirildiyse hiçbir şey '
        'yazmıyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      await a.sync();
      final b = await second(a, 'b2c3d4');
      final c = await first('c3d4e5');
      // Geri yükleme B'nin kasasını başka bir kasayla değiştirdi; eski
      // oturumla süren eşitleme yazmamalı.
      await b.store.replaceVault(c.session.header, const []);

      await expectLater(b.sync(), throwsA(isA<VaultLockedException>()));

      expect(await loginIds(b), isEmpty);
      expect(folder.files.keys, isNot(contains('keykey-sync-b2c3d4.keykey')));
    });
  });

  group('çöp kutusunun süresi', () {
    test('eşitlenmemiş telefonun süresi dolan çöpü, ötekinde çöpten '
        'çıkarılan kaydı silmiyor', () async {
      LoginRepository logins(_Phone phone) => LoginRepository(
        store: phone.store,
        session: phone.session,
        sodium: sodium,
        clock: () => now,
      );
      final a = await first('a1b2c3');
      final added = await logins(a).add(const LoginContent(name: 'Site'));
      await logins(a)
          .updateMetadata(added, added.content.copyWith(trashedAt: now));
      await a.sync();
      final b = await second(a, 'b2c3d4');
      await b.sync();

      // 29. gün: B kaydı çöpten çıkarıyor; A o arada eşitlenmiyor.
      now = now.add(const Duration(days: 29));
      final onB = (await logins(b).loadAll()).items.single;
      await logins(b)
          .updateMetadata(onB, onB.content.copyWith(trashedAt: null));
      await b.sync();

      // 31. gün: A açılıyor; liste yüklenince süresi dolan çöp siliniyor.
      now = now.add(const Duration(days: 2));
      await logins(a).purgeExpiredTrash((await logins(a).loadAll()).items);
      expect(await a.store.getRecord(added.id), isNull);
      await a.sync();
      await b.sync();
      await a.sync();

      for (final phone in [a, b]) {
        final items = (await logins(phone).loadAll()).items;
        expect(items.single.content.isTrashed, isFalse);
      }
    });
  });

  test(
    'son kullanılanlar senkron dosyasına ve öteki cihaza geçmiyor',
    () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      final recents = RecentRecordsStore(
        store: a.store,
        session: a.session,
        sodium: sodium,
      );
      await recents.save(
        RecentRecords.empty.touch(
          (await a.store.allRecords()).single.id,
          otp: false,
          at: now,
        ),
      );
      await a.sync();
      final b = await second(a, 'b2c3d4');
      await b.sync();

      final file = BackupCodec(sodium)
          .parse(folder.files['keykey-sync-a1b2c3.keykey']!.bytes);
      final contents = await BackupCodec(sodium)
          .open(file, a.session.vaultKey.copy());
      expect(contents.records, hasLength(1));
      expect(
        await b.store.readDeviceSecret(RecentRecordsStore.secretName),
        isNull,
      );
      // A'da yerinde duruyor.
      expect((await recents.load()).vault, hasLength(1));
    },
  );

  group('ana parola değişince', () {
    Future<String> uploadedHeader(String device) async =>
        BackupCodec(sodium)
            .parse(folder.files['keykey-sync-$device.keykey']!.bytes)
            .header
            .toJsonString();

    for (final fresh in [false, true]) {
      test('yüklenen dosya yeni yuvayı taşıyor'
          '${fresh ? ' (önbelleksiz)' : ''}', () async {
        final a = await first('a1b2c3');
        await addLogin(a, 1);
        await a.sync();
        final b = await second(a, 'b2c3d4');
        await b.sync();
        await a.sync();
        await b.sync();
        final before = await uploadedHeader('b2c3d4');

        now = now.add(const Duration(minutes: 5));
        final attempt =
            await VaultService(
              sodium: sodium,
              store: b.store,
              clock: () => now,
            ).changePassword(
              b.session,
              currentPassword: 'Ana-Parola-2026',
              newPassword: 'Yeni-Ana-Parola-2027',
            );
        expect(attempt, isA<PasswordAccepted>());
        expect(b.session.header.toJsonString(), isNot(before));

        if (fresh) {
          await b.service.sync(b.session, b.settings, cache: SyncCache());
        } else {
          await b.sync();
        }
        expect(await uploadedHeader('b2c3d4'), b.session.header.toJsonString());
      });
    }
  });

  group('senkron açıkken geri yükleme', () {
    const password = 'Ana-Parola-2026';

    Future<BackupFile> backupOf(_Phone phone) async {
      final bytes = await BackupService(
        sodium: sodium,
        store: phone.store,
      ).create(phone.session, now);
      return RestoreService(sodium: sodium, store: phone.store).parse(bytes);
    }

    Future<OpenedBackup> open(_Phone phone, BackupFile file) => RestoreService(
      sodium: sodium,
      store: phone.store,
    ).openWithPassword(file, password);

    Future<StoredRecord> record(_Phone phone, int n) async =>
        (await phone.store.getRecord(id(n)))!;

    Future<String> nameOf(_Phone phone, int n) async {
      final stored = await record(phone, n);
      return LoginContent.fromJsonBytes(
        phone.session.records.decrypt(
          recordId: stored.id,
          type: stored.type,
          blob: stored.blob,
        ),
      ).name;
    }

    Future<AppSettings> settingsOf(_Phone phone, {_Phone? keyOf}) async {
      final stored = (await phone.store.allRecords()).singleWhere(
        (r) => r.type == 'settings',
      );
      return AppSettings.tryParse(
        (keyOf ?? phone).session.records.decrypt(
          recordId: stored.id,
          type: stored.type,
          blob: stored.blob,
        ),
      )!;
    }

    test('kalıcı silinen kayıt birleştirerek geri gelir, öteki telefonun '
        'silmesi onu yeniden silmez', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      final backup = await backupOf(a);
      final b = await second(a, 'b2c3d4');
      await a.sync();
      await b.sync();
      expect(await loginIds(b), [1]);

      now = now.add(const Duration(hours: 1));
      await b.store.deleteRecord(id(1), deletedAt: now);
      await b.sync();
      await a.sync();
      expect(await loginIds(a), isEmpty);

      now = now.add(const Duration(hours: 1));
      final opened = await open(a, backup);
      final counts = await RestoreService(
        sodium: sodium,
        store: a.store,
      ).merge(opened, a.session, stampAt: now);
      opened.dispose();
      expect(counts.added, 1);
      expect((await record(a, 1)).updatedAt, now);
      expect(await a.store.allTombstones(), isEmpty);

      await a.sync();
      await b.sync();
      await a.sync();
      expect(await loginIds(a), [1]);
      expect(await loginIds(b), [1]);
    });

    test('senkron kapalıyken birleştirme zamanları değiştirmiyor ama silme '
        'kaydını kaldırıyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      final createdAt = now;
      final backup = await backupOf(a);
      await a.store.deleteRecord(id(1), deletedAt: now);

      final opened = await open(a, backup);
      await RestoreService(
        sodium: sodium,
        store: a.store,
      ).merge(opened, a.session);
      opened.dispose();
      expect((await record(a, 1)).updatedAt, createdAt);
      expect(await a.store.allTombstones(), isEmpty);
    });

    test('aynı kasada değiştirme senkronu açık tutuyor, yedekte olmayanlar '
        'geri geliyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1, name: 'Eski');
      final backup = await backupOf(a);

      now = now.add(const Duration(hours: 1));
      await addLogin(a, 1, name: 'Yeni');
      await addLogin(a, 2);
      await a.sync();
      final b = await second(a, 'b2c3d4');
      await addLogin(b, 3);
      await b.sync();
      expect(await nameOf(b, 1), 'Yeni');

      now = now.add(const Duration(hours: 1));
      final opened = await open(a, backup);
      await RestoreService(
        sodium: sodium,
        store: a.store,
      ).replace(opened, sync: a.settings, stampAt: now);
      opened.dispose();
      expect(await loginIds(a), [1]);
      expect((await record(a, 1)).updatedAt, now);
      final settings = await settingsOf(a);
      expect(
        (settings.sync! as WebDavSyncSettings).folder,
        (a.settings as WebDavSyncSettings).folder,
      );

      // Kasa kilitlenip açılınca önbellek boş başlar.
      await a.service.sync(a.session, settings.sync!, cache: SyncCache());
      expect(await loginIds(a), [1, 2, 3]);
      expect(await nameOf(a, 1), 'Eski');
      await b.sync();
      expect(await loginIds(b), [1, 2, 3]);
      expect(await nameOf(b, 1), 'Eski');
    });

    test('başka kasada değiştirme senkronu kapatıyor, zamanlar '
        'değişmiyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      final c = await first('c0c0c0');
      await addLogin(c, 5);
      final createdAt = now;
      final backup = await backupOf(c);

      now = now.add(const Duration(hours: 1));
      final opened = await RestoreService(
        sodium: sodium,
        store: a.store,
      ).openWithPassword(backup, password);
      await RestoreService(
        sodium: sodium,
        store: a.store,
      ).replace(opened, sync: a.settings, stampAt: now);
      opened.dispose();

      expect(await loginIds(a), [5]);
      expect((await record(a, 5)).updatedAt, createdAt);
      expect((await settingsOf(a, keyOf: c)).sync, isNull);
    });
  });

  test('listeyle okuma arasında silinen dosya turu düşürmüyor', () async {
    final a = await first('a1b2c3');
    await addLogin(a, 1);
    await a.sync();
    final b = await second(a, 'b2c3d4');
    await addLogin(b, 2);
    await b.sync();
    final c = await second(a, 'c3d4e5');
    await c.sync();

    folder.vanishOnRead = SyncService.fileName('b2c3d4');
    final result = await a.sync();

    // B'nin dosyası atlandı; C'nin dosyası yine birleşti.
    expect(result.uploaded, isTrue);
    expect(await loginIds(a), [1, 2]);
  });

  test('dur notları senkron dosyası sayılmıyor', () async {
    // Taşıyıcılar keykey- önekli her dosyayı listeler; notlar birleştirilmez,
    // cihaz listesine girmez.
    final a = await first('a1b2c3');
    await addLogin(a, 1);
    folder
      ..put('keykey-dur-hepsi.keykey', Uint8List.fromList([1, 2, 3]))
      ..put('keykey-dur-0f0f0f.keykey', Uint8List.fromList([4, 5, 6]));

    expect(
      await a.service.inspect(a.settings, a.session.header.vaultId),
      isA<FolderEmpty>(),
    );
    final result = await a.sync();

    expect(result.issues, isEmpty);
    expect(result.devices.single.self, isTrue);
    // Yalnızca hepsi notu okunur (açılamadığı için yok sayılır); başka
    // cihazın notu okunmaz.
    expect(folder.reads, 1);
  });

  test('boş klasöre bu telefonun dosyası yükleniyor', () async {
    final a = await first('a1b2c3');
    await addLogin(a, 1);
    await addSettings(a);

    final result = await a.sync();

    expect(result.uploaded, isTrue);
    expect(result.changedLocal, isFalse);
    expect(folder.files.keys, ['keykey-sync-a1b2c3.keykey']);
    final codec = BackupCodec(sodium);
    final file = codec.parse(folder.files.values.single.bytes);
    final contents = await codec.open(file, a.session.vaultKey);
    expect(contents.version, 7);
    expect(contents.sync!.device, 'a1b2c3');
    expect(contents.sync!.deviceName, 'Telefon a1b2c3');
    expect([for (final r in contents.records) r.type], ['login']);
    expect(result.devices.single.device, 'a1b2c3');
    expect(result.devices.single.self, isTrue);
    expect(result.digest, matches(RegExp(r'^[0-9a-f]{64}$')));
  });

  test('iki telefon eklemeyi ve silmeyi birbirine taşıyor', () async {
    final a = await first('a1b2c3');
    final b = await second(a, 'b2c3d4');
    await addLogin(a, 1);
    await a.sync();

    final onB = await b.sync();
    expect(onB.changedLocal, isTrue);
    expect(await loginIds(b), [1]);

    now = now.add(const Duration(minutes: 1));
    await b.store.deleteRecord(id(1), deletedAt: now);
    await b.sync();
    final onA = await a.sync();
    expect(onA.changedLocal, isTrue);
    expect(await loginIds(a), isEmpty);
    expect((await a.store.allTombstones()).single.deletedAt, now);

    // Değişiklik yoksa yeniden yüklenmez.
    final again = await a.sync();
    expect(again.uploaded, isFalse);
    expect(again.changedLocal, isFalse);
    expect([for (final d in again.devices) d.device]..sort(), [
      'a1b2c3',
      'b2c3d4',
    ]);
  });

  test('değişmeyen dosya yeniden indirilmiyor', () async {
    final a = await first('a1b2c3');
    final b = await second(a, 'b2c3d4');
    await addLogin(a, 1);
    await a.sync();
    await b.sync();

    var before = folder.reads;
    await a.sync();
    // Yalnızca B'nin dosyası; A kendi yüklediğini indirmez.
    expect(folder.reads - before, 1);

    before = folder.reads;
    await a.sync();
    expect(folder.reads - before, 0);
  });

  test('kendi dosyası yerelde olmayan kaydı geri getiriyor', () async {
    final a = await first('a1b2c3');
    await addLogin(a, 1);
    await a.sync();

    await a.store.replaceVault(a.session.header, const []);
    final fresh = _Phone(a.device, a.database, a.store, a.session, a.service)
      ..settings = a.settings;

    final result = await fresh.sync();
    expect(result.changedLocal, isTrue);
    expect(await loginIds(a), [1]);
  });

  group('başka kasa', () {
    test('eşitleme hiçbir şey yazmadan duruyor', () async {
      final a = await first('a1b2c3');
      final c = await first('c0c0c0');
      await addLogin(c, 5);
      await c.sync();
      await addLogin(a, 1);

      await expectLater(a.sync(), throwsA(isA<OtherVaultException>()));

      expect(await loginIds(a), [1]);
      expect(folder.files.keys, ['keykey-sync-c0c0c0.keykey']);
    });

    test('klasörün durumu dört türe ayrılıyor', () async {
      final a = await first('a1b2c3');
      final c = await first('c0c0c0');
      final vaultId = a.session.header.vaultId;
      Future<FolderState> inspect() => a.service.inspect(a.settings, vaultId);

      expect(await inspect(), isA<FolderEmpty>());

      await a.sync();
      expect(await inspect(), isA<FolderSameVault>());

      final mine = folder.files.remove('keykey-sync-a1b2c3.keykey')!;
      await c.sync();
      folder.clock = folder.clock.add(const Duration(hours: 1));
      final d = await second(c, 'd0d0d0');
      await addLogin(d, 9);
      await d.sync();
      final other = await inspect();
      expect(other, isA<FolderOtherVault>());
      // En yeni dosya d0d0d0'nınki.
      final newest = (other as FolderOtherVault).newest;
      final contents = await BackupCodec(sodium)
          .open(newest, c.session.vaultKey);
      expect(contents.sync!.device, 'd0d0d0');

      folder.files['keykey-sync-a1b2c3.keykey'] = mine;
      expect(await inspect(), isA<FolderMixedVaults>());
    });

    test('kasa yokken tek kasanın en yeni dosyası dönüyor', () async {
      final a = await first('a1b2c3');
      final c = await first('c0c0c0');
      Future<FolderState> inspect() => c.service.inspect(c.settings, null);

      expect(await inspect(), isA<FolderEmpty>());
      await a.sync();
      final others = folder.files.remove('keykey-sync-a1b2c3.keykey')!;
      await c.sync();
      folder.clock = folder.clock.add(const Duration(hours: 1));
      final d = await second(c, 'd0d0d0');
      await d.sync();

      final state = await inspect();
      final newest = (state as FolderOtherVault).newest;
      final contents = await BackupCodec(sodium)
          .open(newest, c.session.vaultKey);
      expect(contents.sync!.device, 'd0d0d0');

      folder.files['keykey-sync-a1b2c3.keykey'] = others;
      expect(await inspect(), isA<FolderMixedVaults>());
    });
  });

  test('bozuk ve daha yeni dosyalar düşüyor, ötekiler birleşiyor', () async {
    final a = await first('a1b2c3');
    final b = await second(a, 'b2c3d4');
    await addLogin(b, 2);
    await b.sync();
    final good = folder.files['keykey-sync-b2c3d4.keykey']!.bytes;
    final newer = Uint8List.fromList(good)..[8] = 2;
    folder
      ..put('keykey-sync-e5e5e5.keykey', newer)
      ..put('keykey-sync-f6f6f6.keykey', Uint8List.fromList([1, 2, 3]));

    final result = await a.sync();

    expect(await loginIds(a), [2]);
    expect(
      result.issues,
      containsAll([
        isA<NewerApp>().having((i) => i.device, 'device', 'e5e5e5'),
        isA<UnreadableDevice>().having((i) => i.device, 'device', 'f6f6f6'),
      ]),
    );
  });

  group('hata', () {
    test('indirme yarıda kalınca kasa değişmiyor', () async {
      final a = await first('a1b2c3');
      final b = await second(a, 'b2c3d4');
      await addLogin(b, 2);
      await b.sync();
      folder.failReads = true;

      await expectLater(a.sync(), throwsA(isA<SyncTransportException>()));
      expect(await loginIds(a), isEmpty);
    });

    test('kodlama sürerken kasa kilitlenirse dosya yüklenmiyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      final writesBefore = folder.writes;
      final locking = SyncService(
        store: a.store,
        codec: BackupCodec(_LockOnDeriveSodium(sodium, a.session)),
        sodium: sodium,
        transport: (_) => folder,
        device: 'a1b2c3',
        deviceName: () async => 'Telefon a1b2c3',
        now: () => now,
      );

      await expectLater(
        locking.sync(a.session, a.settings),
        throwsA(isA<VaultLockedException>()),
      );

      expect(folder.writes, writesBefore);
      expect(folder.files.keys, isNot(contains('keykey-sync-a1b2c3.keykey')));
    });

    test('yükleme yarıda kalınca birleşme kalıyor, sonra yükleniyor', () async {
      final a = await first('a1b2c3');
      final b = await second(a, 'b2c3d4');
      await addLogin(b, 2);
      await b.sync();
      folder.failWrites = true;
      final digestBefore = a.settings.lastDigest;

      await expectLater(a.sync(), throwsA(isA<SyncTransportException>()));
      expect(await loginIds(a), [2]);
      expect(a.settings.lastDigest, digestBefore);

      folder.failWrites = false;
      final retry = await a.sync();
      expect(retry.uploaded, isTrue);
      expect(folder.files.keys, contains('keykey-sync-a1b2c3.keykey'));
    });

    test('yükleme yarıda kalınca onLocalChanged birleştirilen sorunlarla '
        'çağrılıyor', () async {
      final a = await first('a1b2c3');
      final b = await second(a, 'b2c3d4');
      await addLogin(b, 2);
      now = now.add(const Duration(minutes: 1));
      await VaultService(
        sodium: sodium,
        store: b.store,
        clock: () => now,
      ).changePassword(
        b.session,
        currentPassword: 'Ana-Parola-2026',
        newPassword: 'Yeni-Ana-Parola-2027',
      );
      await b.sync();
      folder.failWrites = true;

      final noticed = <List<SyncIssue>>[];
      await expectLater(
        a.service.sync(
          a.session,
          a.settings,
          cache: a.cache,
          onLocalChanged: noticed.add,
        ),
        throwsA(isA<SyncTransportException>()),
      );

      expect(noticed, hasLength(1));
      expect(noticed.single, contains(isA<PasswordAdopted>()));
      expect(await loginIds(a), [2]);
    });

    test(
      'birleştirmeden sonra cihaz adı okunamazsa da onLocalChanged çağrılıyor',
      () async {
        final a = await first('a1b2c3');
        final b = await second(a, 'b2c3d4');
        await addLogin(b, 2);
        await b.sync();

        final failing = SyncService(
          store: a.store,
          codec: BackupCodec(sodium),
          sodium: sodium,
          transport: (_) => folder,
          device: 'a1b2c3',
          deviceName: () async => throw StateError('cihaz adı yok'),
          now: () => now,
        );
        var callbacks = 0;
        await expectLater(
          failing.sync(
            a.session,
            a.settings,
            onLocalChanged: (_) => callbacks++,
          ),
          throwsStateError,
        );

        expect(callbacks, 1);
        expect(await loginIds(a), [2]);
      },
    );

    test('hiçbir şey birleşmeden yükleme ya da indirme düşerse onLocalChanged '
        'çağrılmıyor', () async {
      final a = await first('a1b2c3');
      await addLogin(a, 1);
      folder.failWrites = true;
      var callbacks = 0;

      await expectLater(
        a.service.sync(
          a.session,
          a.settings,
          onLocalChanged: (_) => callbacks++,
        ),
        throwsA(isA<SyncTransportException>()),
      );
      expect(callbacks, 0);

      folder
        ..failWrites = false
        ..failReads = true;
      final b = await second(a, 'b2c3d4');
      folder.put('keykey-sync-a1b2c3.keykey', Uint8List.fromList([1, 2, 3]));
      await expectLater(
        b.service.sync(
          b.session,
          b.settings,
          onLocalChanged: (_) => callbacks++,
        ),
        throwsA(isA<SyncTransportException>()),
      );
      expect(callbacks, 0);
    });
  });

  group('Kaldır ve kapatma', () {
    // Tasarım: resources/docs/senkron-durdurma.md, "Kaldır" ve "Bütün
    // cihazlarda kapat".
    late _Phone a;
    late _Phone b;
    const aName = 'keykey-sync-a1b2c3.keykey';
    const bName = 'keykey-sync-b2c3d4.keykey';
    const bNote = 'keykey-dur-b2c3d4.keykey';
    final t1 = DateTime.utc(2026, 11, 20, 12, 5);
    final t2 = DateTime.utc(2026, 11, 20, 13);

    setUp(() async {
      a = await first('a1b2c3');
      await addLogin(a, 1);
      b = await second(a, 'b2c3d4');
      await a.sync();
      now = t1;
      await b.sync();
      now = t2;
    });

    SyncMarks marks(_Phone phone) =>
        SyncMarks(store: phone.store, session: phone.session, sodium: sodium);

    SyncStopNote? openNote(String name) {
      final cipher = SyncStopNoteCipher(
        sodium,
        a.session.vaultKey,
        a.session.header.vaultId,
      );
      try {
        return cipher.open(name, folder.files[name]!.bytes);
      } finally {
        cipher.dispose();
      }
    }

    test('Kaldır not yazıyor ve dosyayı siliyor', () async {
      final outcome = await a.service.removeDevice(
        a.session,
        a.settings,
        'b2c3d4',
        wipe: true,
      );

      expect(outcome, RemoveOutcome.stopped);
      expect(folder.files.keys, unorderedEquals([aName, bNote]));
      final note = openNote(bNote)!;
      expect(note.by, 'a1b2c3');
      expect(note.byName, 'Telefon a1b2c3');
      expect(note.at.isAtSameMomentAs(t2), isTrue);
      expect(note.wipe, isTrue);
      expect(note.targets.keys, ['b2c3d4']);
      expect(note.targets['b2c3d4']!.isAtSameMomentAs(t1), isTrue);
    });

    test('geçersiz cihaz kimliği', () async {
      await expectLater(
        a.service.removeDevice(a.session, a.settings, '../x', wipe: false),
        throwsArgumentError,
      );
    });

    test('açılamayan hedefte yalnızca dosya siliniyor', () async {
      folder.put(bName, Uint8List.fromList([1, 2, 3]));

      final outcome = await a.service.removeDevice(
        a.session,
        a.settings,
        'b2c3d4',
        wipe: true,
      );

      expect(outcome, RemoveOutcome.fileOnly);
      expect(folder.files.keys, [aName]);
    });

    test('not yazılamazsa dosya silinmiyor', () async {
      folder.failWrites = true;
      await expectLater(
        a.service.removeDevice(a.session, a.settings, 'b2c3d4', wipe: false),
        throwsA(isA<SyncTransportException>()),
      );
      expect(folder.files.keys, unorderedEquals([aName, bName]));
    });

    test('kendi dosyasını silmek not yazmıyor', () async {
      await b.service.deleteOwnFile(b.settings);
      expect(folder.files.keys, [aName]);
    });

    group('bütün cihazlarda', () {
      late _Phone c;

      setUp(() async {
        c = await second(a, '0f0f0f');
        await c.sync();
        folder.put('keykey-dur-0f0f0f.keykey', Uint8List.fromList([9]));
      });

      test(
        'bütün dosyalar ve cihaz notları siliniyor, hepsi notu kalıyor',
        () async {
          final outcome = await a.service.closeEverywhere(
            a.session,
            a.settings,
            wipe: true,
          );

          expect(outcome.notified, isTrue);
          expect(outcome.allDeleted, isTrue);
          expect(folder.files.keys, [SyncStopNote.allFileName]);
          final note = openNote(SyncStopNote.allFileName)!;
          expect(note.wipe, isTrue);
          expect(note.at.isAtSameMomentAs(t2), isTrue);
          expect(note.targets['b2c3d4']!.isAtSameMomentAs(t1), isTrue);
          expect(note.targets['0f0f0f']!.isAtSameMomentAs(t2), isTrue);
        },
      );

      // Hepsi notunun karşılamadığı bekleyen bir silme isteği kaybolmasın:
      // "koru" ile kapatılırken Kaldır+sil notu klasörde kalır.
      test('koru ile kapatırken bekleyen sil notu kalıyor', () async {
        await a.service.removeDevice(
          a.session,
          a.settings,
          'b2c3d4',
          wipe: true,
        );

        await a.service.closeEverywhere(a.session, a.settings, wipe: false);

        expect(
          folder.files.keys,
          unorderedEquals([SyncStopNote.allFileName, bNote]),
        );
        expect(openNote(bNote)!.wipe, isTrue);
      });

      test('sil ile kapatırken bekleyen notlar siliniyor', () async {
        await a.service.removeDevice(
          a.session,
          a.settings,
          'b2c3d4',
          wipe: true,
        );

        await a.service.closeEverywhere(a.session, a.settings, wipe: true);

        expect(folder.files.keys, [SyncStopNote.allFileName]);
      });

      test('kapatan cihaz hedeflerde yok', () async {
        await a.service.closeEverywhere(a.session, a.settings, wipe: true);
        expect(
          openNote(SyncStopNote.allFileName)!.targets.keys,
          unorderedEquals(['b2c3d4', '0f0f0f']),
        );
      });

      test('açılamayan dosya hedeflere girmiyor ama siliniyor', () async {
        folder.put(bName, Uint8List.fromList([1, 2, 3]));
        await a.service.closeEverywhere(a.session, a.settings, wipe: false);
        expect(openNote(SyncStopNote.allFileName)!.targets.keys, ['0f0f0f']);
        expect(folder.files.keys, [SyncStopNote.allFileName]);
      });

      test('hepsi notu yazılamazsa hiçbir dosya silinmiyor', () async {
        final before = folder.files.keys.toSet();
        folder.failWrites = true;

        final outcome = await a.service.closeEverywhere(
          a.session,
          a.settings,
          wipe: true,
        );

        expect(outcome.notified, isFalse);
        expect(outcome.allDeleted, isFalse);
        expect(folder.files.keys.toSet(), before);
      });

      // Tek bir dosyanın okunamaması bütün kapatmayı yarıda bırakmasın:
      // o cihaz hedeflere girmez (yalnızca durur), notu yine yazılır.
      test(
        'okunurken hata veren dosya hedeflere girmiyor, not yazılıyor',
        () async {
          folder.failReadOf = bName;
          final outcome = await a.service.closeEverywhere(
            a.session,
            a.settings,
            wipe: true,
          );
          folder.failReadOf = null;
          expect(outcome.notified, isTrue);
          expect(openNote(SyncStopNote.allFileName)!.targets.keys, ['0f0f0f']);
          expect(folder.files.keys, [SyncStopNote.allFileName]);
        },
      );

      test('silinemeyen dosya bildiriliyor', () async {
        folder.failDeletes = true;
        final outcome = await a.service.closeEverywhere(
          a.session,
          a.settings,
          wipe: false,
        );
        expect(outcome.notified, isTrue);
        expect(outcome.allDeleted, isFalse);
      });
    });

    test(
      'clearStopNotes iki notu siliyor, başkasınınkine dokunmuyor',
      () async {
        for (final name in [
          bNote,
          SyncStopNote.allFileName,
          'keykey-dur-0f0f0f.keykey',
        ]) {
          folder.put(name, Uint8List.fromList([1]));
        }

        await b.service.clearStopNotes(b.settings);

        expect(
          folder.files.keys,
          unorderedEquals([aName, bName, 'keykey-dur-0f0f0f.keykey']),
        );
      },
    );

    test('clearStopNotes silemezse hata veriyor', () async {
      folder
        ..put(bNote, Uint8List.fromList([1]))
        ..failDeletes = true;
      await expectLater(
        b.service.clearStopNotes(b.settings),
        throwsA(isA<SyncTransportException>()),
      );
    });

    test('uçtan uca: kaldırılan cihaz duruyor, yeniden açınca eski not '
        'durdurmuyor', () async {
      await marks(b).writeEnabledAt(DateTime.utc(2026, 11, 20, 12));
      await a.service.removeDevice(a.session, a.settings, 'b2c3d4', wipe: true);
      final oldNote = folder.files[bNote]!.bytes;

      await expectLater(
        b.sync(),
        throwsA(
          isA<SyncStoppedException>().having((e) => e.wipe, 'wipe', true),
        ),
      );

      // B senkronu yeniden açar.
      now = DateTime.utc(2026, 11, 21);
      await b.service.clearStopNotes(b.settings);
      await marks(b).writeEnabledAt(now);
      await b.sync();
      expect(folder.files.keys, contains(bName));

      // Sunucu eski notu geri koyar.
      folder.put(bNote, oldNote);
      await addLogin(a, 2);
      await a.sync();
      await b.sync();
      expect(await loginIds(b), [1, 2]);
    });
  });

  group('dur notu', () {
    // Tasarım: resources/docs/senkron-durdurma.md, "Eşitlemede not denetimi".
    late _Phone a;
    late _Phone b;
    const bName = 'keykey-sync-b2c3d4.keykey';
    const bNote = 'keykey-dur-b2c3d4.keykey';

    setUp(() async {
      a = await first('a1b2c3');
      await addLogin(a, 1);
      b = await second(a, 'b2c3d4');
      await a.sync();
      await b.sync();
      expect(await loginIds(b), [1]);
      await addLogin(a, 2);
      await a.sync();
    });

    SyncMarks marks(_Phone phone) =>
        SyncMarks(store: phone.store, session: phone.session, sodium: sodium);

    void putNote(
      String name, {
      Map<String, DateTime>? targets,
      bool wipe = false,
      _Phone? by,
    }) {
      final writer = by ?? a;
      final cipher = SyncStopNoteCipher(
        sodium,
        writer.session.vaultKey,
        writer.session.header.vaultId,
      );
      try {
        folder.put(
          name,
          cipher.seal(
            name,
            SyncStopNote(
              by: 'a1b2c3',
              byName: 'Telefon a1b2c3',
              at: now,
              wipe: wipe,
              targets: targets ?? {'b2c3d4': now},
            ),
          ),
        );
      } finally {
        cipher.dispose();
      }
    }

    Matcher stops({required bool wipe}) => throwsA(
      isA<SyncStoppedException>()
          .having((e) => e.wipe, 'wipe', wipe)
          .having((e) => e.note.by, 'by', 'a1b2c3')
          .having((e) => e.note.byName, 'byName', 'Telefon a1b2c3'),
    );

    test('kendi notu olan cihaz duruyor, hiçbir şey indirmiyor', () async {
      await marks(b).writeEnabledAt(now.subtract(const Duration(hours: 1)));
      putNote(bNote, wipe: true);

      await expectLater(b.sync(), stops(wipe: true));

      // Klasöre dokunulmaz; kontrolcü durmayı uygulayınca çıkar.
      expect(await loginIds(b), [1]);
      expect(folder.files.keys, containsAll([bName, bNote]));

      await b.service.leaveFolder(b.settings);
      expect(folder.files.keys, isNot(contains(bName)));
      expect(folder.files.keys, isNot(contains(bNote)));
      expect(folder.files.keys, contains('keykey-sync-a1b2c3.keykey'));
    });

    test('hepsi notu duruyor, notu silinmiyor', () async {
      putNote(SyncStopNote.allFileName);

      await expectLater(b.sync(), stops(wipe: false));
      await b.service.leaveFolder(b.settings);

      expect(folder.files.keys, contains(SyncStopNote.allFileName));
      expect(folder.files.keys, isNot(contains(bName)));
    });

    test('eski not geri konunca durmuyor', () async {
      // Sunucu, senkron yeniden açılmadan önceki bir notu geri koydu.
      await marks(b).writeEnabledAt(now);
      putNote(
        bNote,
        wipe: true,
        targets: {'b2c3d4': now.subtract(const Duration(seconds: 1))},
      );
      putNote(
        SyncStopNote.allFileName,
        wipe: true,
        targets: {'b2c3d4': now.subtract(const Duration(seconds: 1))},
      );

      await b.sync();

      expect(await loginIds(b), [1, 2]);
    });

    test('açılış anıyla aynı andaki not geçerli', () async {
      await marks(b).writeEnabledAt(now);
      putNote(bNote);
      await expectLater(b.sync(), stops(wipe: false));
    });

    test('açılış anı yoksa not geçerli', () async {
      await b.store.deleteDeviceSecret(SyncMarks.enabledName);
      putNote(bNote, wipe: true);
      await expectLater(b.sync(), stops(wipe: true));
    });

    // İki not da geçerliyse silme isteyen uygulanır; koru diyen eski bir
    // Kaldır notu sonraki "hepsini sil"i gölgelemez.
    test(
      'koru diyen kendi notu, sil diyen hepsi notunu gölgelemiyor',
      () async {
        putNote(bNote);
        putNote(SyncStopNote.allFileName, wipe: true);
        await expectLater(b.sync(), stops(wipe: true));
      },
    );

    test(
      'sil diyen kendi notu, koru diyen hepsi notunda da uygulanıyor',
      () async {
        putNote(bNote, wipe: true);
        putNote(SyncStopNote.allFileName);
        await expectLater(b.sync(), stops(wipe: true));
      },
    );

    test('hedeflerde olmayan cihaz hepsi notunda yalnızca duruyor', () async {
      putNote(SyncStopNote.allFileName, wipe: true, targets: {});
      await expectLater(b.sync(), stops(wipe: false));
    });

    test(
      'hedeflerde olmayan cihazı açılışından eski hepsi notu durdurmuyor',
      () async {
        await marks(b).writeEnabledAt(now.add(const Duration(minutes: 1)));
        putNote(SyncStopNote.allFileName, wipe: true, targets: {});
        await b.sync();
        expect(await loginIds(b), [1, 2]);
      },
    );

    test('hedefi olmayan cihaz notu yok sayılıyor', () async {
      putNote(bNote, wipe: true, targets: {'0f0f0f': now});
      await b.sync();
      expect(await loginIds(b), [1, 2]);
    });

    test('başka cihazın, başka kasanın ve bozuk not durdurmuyor', () async {
      putNote('keykey-dur-0f0f0f.keykey', targets: {'0f0f0f': now});
      final stranger = await first('0f0f0f');
      putNote(SyncStopNote.allFileName, by: stranger);
      folder.put(bNote, Uint8List.fromList([1, 2, 3]));

      await b.sync();

      expect(await loginIds(b), [1, 2]);
      expect(folder.files.keys, contains(bNote));
    });

    // 1.16'dan güncellenen ya da kasası aynı yedekten geri yüklenen cihazda
    // açılış anı yok; ilk eşitleme dosyasını yükleyip anı o dosyanın
    // zamanıyla yazar. Sonra eski not geri konsa da durmaz.
    test('açılış anı yoksa eşitleme yükleyip yazıyor', () async {
      await b.store.deleteDeviceSecret(SyncMarks.enabledName);
      final writesBefore = folder.writes;
      final uploadAt = now;

      final result = await b.sync();

      expect(result.uploaded, isTrue);
      expect(folder.writes, writesBefore + 1);
      final enabledAt = await marks(b).readEnabledAt();
      expect(enabledAt!.isAtSameMomentAs(uploadAt), isTrue);

      // Bu yüklemeden önceki dosyayı hedefleyen eski not artık durdurmaz.
      putNote(
        bNote,
        wipe: true,
        targets: {'b2c3d4': uploadAt.subtract(const Duration(seconds: 1))},
      );
      await b.sync();
      expect(await loginIds(b), [1, 2]);

      // Bu yüklemeyi görmüş biri yazdıysa durdurur.
      putNote(bNote, wipe: true, targets: {'b2c3d4': uploadAt});
      await expectLater(b.sync(), stops(wipe: true));
    });

    test('açılış anı varken değişmeyen dosya yeniden yüklenmiyor', () async {
      await b.sync();
      final writesBefore = folder.writes;
      final result = await b.sync();
      expect(result.uploaded, isFalse);
      expect(folder.writes, writesBefore);
    });

    test('klasörden çıkarken silme hatası yutuluyor', () async {
      putNote(bNote);
      folder.failDeletes = true;
      await expectLater(b.sync(), stops(wipe: false));
      await b.service.leaveFolder(b.settings);
      expect(folder.files.keys, containsAll([bName, bNote]));
    });
  });
}
