import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/vault_crypto.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/application/backup_service.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/data/recent_records_store.dart';
import 'package:sodium/sodium_sumo.dart';

void main() {
  const password = 'ilk-Ana-Parola-47';

  late SodiumSumo sodium;
  late VaultDatabase database;
  late VaultStore store;
  late VaultSession session;
  late String recoveryKey;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() async {
    database = VaultDatabase(NativeDatabase.memory());
    store = VaultStore(database);
    final service = VaultService(sodium: sodium, store: store);
    final pending = await service.prepareVault(password);
    recoveryKey = pending.recoveryKeyText;
    session = await service.confirmRecoveryKey(pending, recoveryKey);
  });

  tearDown(() async {
    session.dispose();
    await database.close();
  });

  Future<void> putLogin(int seed, {String type = 'login'}) {
    final id = Uint8List(16)..[0] = seed;
    return store.putRecord(
      StoredRecord(
        id: id,
        type: type,
        blob: session.records.encrypt(
          recordId: id,
          type: type,
          plainText: Uint8List.fromList(utf8.encode('{"deneme":$seed}')),
        ),
        createdAt: DateTime.utc(2026, 1, seed),
        updatedAt: DateTime.utc(2026, 2, seed),
      ),
    );
  }

  test(
    'yedek kasanın bütün kayıtlarını taşıyor ve parolayla açılıyor',
    () async {
      await putLogin(1);
      await putLogin(2);
      await SettingsRepository(
        store: store,
        session: session,
      ).save(AppSettings.requireAuth);

      final backups = BackupService(sodium: sodium, store: store);
      final bytes = await backups.create(session, DateTime.utc(2026, 11, 7));

      final codec = BackupCodec(sodium);
      final file = codec.parse(bytes);
      final key = await VaultCrypto(sodium)
          .unlockWithPassword(file.header, password);
      final contents = await codec.open(file, key);
      key.dispose();

      final stored = await store.allRecords();
      expect(contents.records, hasLength(stored.length));
      expect(
        contents.records.map((r) => r.type),
        containsAll(['login', 'settings']),
      );
      for (final record in stored) {
        final copy = contents.records.singleWhere(
          (r) => base64.encode(r.id) == base64.encode(record.id),
        );
        expect(copy.blob, record.blob);
        expect(copy.updatedAt, record.updatedAt);
      }
      expect(contents.createdAt, DateTime.utc(2026, 11, 7));
    },
  );

  test('cihaza özel sırlar yedeğe girmiyor', () async {
    await putLogin(1);
    final secret = Uint8List.fromList(List.filled(40, 0x5A));
    await store.writeDeviceSecret(VaultStore.driveRefreshToken, secret);

    final bytes = await BackupService(
      sodium: sodium,
      store: store,
    ).create(session, DateTime.utc(2026, 11, 7));
    final codec = BackupCodec(sodium);
    final file = codec.parse(bytes);
    final key = await VaultCrypto(sodium)
        .unlockWithPassword(file.header, password);
    final contents = await codec.open(file, key);
    key.dispose();

    expect(contents.records, hasLength((await store.allRecords()).length));
    for (final record in contents.records) {
      expect(record.blob, isNot(secret));
    }
  });

  test('son kullanılanlar yedeğe girmiyor', () async {
    await putLogin(1);
    await RecentRecordsStore(
      store: store,
      session: session,
      sodium: sodium,
    ).save(
      RecentRecords.empty.touch(
        (await store.allRecords()).single.id,
        otp: false,
        at: DateTime.utc(2026, 12, 5),
      ),
    );
    final blob = await store.readDeviceSecret(RecentRecordsStore.secretName);

    final bytes = await BackupService(
      sodium: sodium,
      store: store,
    ).create(session, DateTime.utc(2026, 12, 5));
    final codec = BackupCodec(sodium);
    final file = codec.parse(bytes);
    final key = await VaultCrypto(sodium)
        .unlockWithPassword(file.header, password);
    final contents = await codec.open(file, key);
    key.dispose();

    expect(contents.records, hasLength(1));
    expect(contents.records.single.blob, isNot(blob));
  });

  test('kurtarma anahtarıyla da açılıyor', () async {
    await putLogin(1);
    final bytes = await BackupService(
      sodium: sodium,
      store: store,
    ).create(session, DateTime.utc(2026, 11, 7));
    final codec = BackupCodec(sodium);
    final file = codec.parse(bytes);
    final key = VaultCrypto(sodium)
        .unlockWithRecoveryKey(file.header, recoveryKey);
    expect((await codec.open(file, key)).records, hasLength(1));
    key.dispose();
  });

  test('kalabalık kasanın yedeği isolate ile üretilip açılıyor', () async {
    final records = <StoredRecord>[];
    for (var i = 0; i < 250; i++) {
      final id = Uint8List(16);
      id.buffer.asByteData().setUint32(0, i);
      records.add(
        StoredRecord(
          id: id,
          type: 'login',
          blob: Uint8List.fromList(List.filled(300, i)),
          createdAt: DateTime.utc(2026, 1, 1, i % 60),
          updatedAt: DateTime.utc(2026, 2, 1, i % 60),
        ),
      );
    }
    await store.transaction(() async {
      for (final record in records) {
        await store.putRecord(record);
      }
    });

    final bytes = await BackupService(
      sodium: sodium,
      store: store,
    ).create(session, DateTime.utc(2026, 11, 7));
    final codec = BackupCodec(sodium);
    final file = codec.parse(bytes);
    final key = await VaultCrypto(sodium)
        .unlockWithPassword(file.header, password);
    final contents = await codec.open(file, key);
    key.dispose();

    expect(contents.records, hasLength(records.length));
    for (final (i, record) in contents.records.indexed) {
      expect(record.blob, records[i].blob);
    }
  });

  test('son değişiklik ayar kaydını saymıyor', () async {
    final backups = BackupService(sodium: sodium, store: store);
    expect(await backups.latestChange(), isNull);

    await SettingsRepository(
      store: store,
      session: session,
      clock: () => DateTime.utc(2026, 12),
    ).save(AppSettings.defaults);
    expect(await backups.latestChange(), isNull);

    await putLogin(3);
    await putLogin(5);
    expect(await backups.latestChange(), DateTime.utc(2026, 2, 5));
  });

  test('son değişiklik kart ve notları da sayıyor', () async {
    final backups = BackupService(sodium: sodium, store: store);
    await putLogin(3);
    await putLogin(7, type: 'card');
    expect(await backups.latestChange(), DateTime.utc(2026, 2, 7));

    await putLogin(9, type: 'note');
    expect(await backups.latestChange(), DateTime.utc(2026, 2, 9));
  });

  test('son değişiklik silmeleri de sayıyor', () async {
    // N2: silme en büyük updatedAt'i artırmıyordu; silmeden sonra otomatik
    // yedek "değişiklik yok" deyip yazmıyordu.
    final backups = BackupService(sodium: sodium, store: store);
    await putLogin(3);
    await putLogin(5);
    await store.deleteRecord(
      Uint8List(16)..[0] = 5,
      deletedAt: DateTime.utc(2026, 3),
    );
    expect(await backups.latestChange(), DateTime.utc(2026, 3));
  });

  test('önerilen dosya adı yerel tarihi taşıyor', () {
    expect(
      BackupService.fileNameFor(DateTime(2026, 3, 9, 23, 59)),
      'keykey-yedek-2026-03-09.keykey',
    );
    expect(
      BackupService.fileNameFor(
        DateTime(2026, 3, 9, 23, 59),
        prefix: 'keykey-backup',
      ),
      'keykey-backup-2026-03-09.keykey',
    );
  });

  test(
    'bekleyen yedek işareti kalıcı, kasa değiştirilince siliniyor',
    () async {
      BackupService service() => BackupService(sodium: sodium, store: store);
      expect(await service().isPending(), isFalse);

      await service().setPending(pending: true);
      expect(await service().isPending(), isTrue);

      await service().setPending(pending: false);
      expect(await service().isPending(), isFalse);

      await service().setPending(pending: true);
      await store.replaceVault(session.header, const []);
      expect(await service().isPending(), isFalse);
    },
  );
}
