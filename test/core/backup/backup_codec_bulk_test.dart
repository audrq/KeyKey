import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/vault_header.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:sodium/sodium_sumo.dart';

final class _TrackingKey implements SecureKey {
  new(this._inner);

  final SecureKey _inner;
  bool disposed = false;

  @override
  int get length => _inner.length;

  @override
  T runUnlockedSync<T>(SecureCallbackFn<T> callback, {bool writable = false}) =>
      _inner.runUnlockedSync(callback, writable: writable);

  @override
  FutureOr<T> runUnlockedAsync<T>(
    SecureCallbackFn<FutureOr<T>> callback, {
    bool writable = false,
  }) => _inner.runUnlockedAsync(callback, writable: writable);

  @override
  Uint8List extractBytes() => _inner.extractBytes();

  @override
  SecureKey copy() => _TrackingKey(_inner.copy());

  @override
  void dispose() {
    disposed = true;
    _inner.dispose();
  }
}

final class _DisposedKey implements SecureKey {
  @override
  int get length => 32;

  @override
  T runUnlockedSync<T>(SecureCallbackFn<T> callback, {bool writable = false}) =>
      throw StateError('anahtar bırakıldı');

  @override
  FutureOr<T> runUnlockedAsync<T>(
    SecureCallbackFn<FutureOr<T>> callback, {
    bool writable = false,
  }) async => throw StateError('anahtar bırakıldı');

  @override
  Uint8List extractBytes() => throw StateError('anahtar bırakıldı');

  @override
  SecureKey copy() => throw StateError('anahtar bırakıldı');

  @override
  void dispose() {}
}

final class _TrackingKdf implements KdfHkdf {
  new(this._inner, this._created);

  final KdfHkdf _inner;
  final List<_TrackingKey> _created;

  @override
  SecureKey expand({
    required SecureKey masterKey,
    required String context,
    required int outLen,
  }) {
    final key = _TrackingKey(
      _inner.expand(masterKey: masterKey, context: context, outLen: outLen),
    );
    _created.add(key);
    return key;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _SpyCrypto implements CryptoSumo {
  new(this._inner);

  final CryptoSumo _inner;
  final created = <_TrackingKey>[];
  late final KdfHkdf _kdf = _TrackingKdf(_inner.kdfHkdfSha256, created);

  @override
  KdfHkdf get kdfHkdfSha256 => _kdf;

  @override
  SecretStream get secretStream => _inner.secretStream;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _SpySodium implements SodiumSumo {
  new(this._inner);

  final SodiumSumo _inner;
  @override
  late final _SpyCrypto crypto = _SpyCrypto(_inner.crypto);
  final passedKeys = <List<Uint8List>>[];
  int isolations = 0;

  @override
  Future<T> runIsolated<T>(
    SodiumIsolateCallback<T> callback, {
    List<SecureKey> secureKeys = const [],
    List<KeyPair> keyPairs = const [],
  }) async {
    isolations++;
    passedKeys.add([for (final key in secureKeys) key.extractBytes()]);
    return await callback(secureKeys, keyPairs);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late SodiumSumo sodium;
  late VaultHeader header;
  late SecureKey vaultKey;

  final createdAt = DateTime.utc(2026, 11, 7, 12);

  StoredRecord record(int seed, {String type = 'login', int blobSize = 600}) {
    final random = Random(seed);
    return StoredRecord(
      id: Uint8List.fromList(List.generate(16, (_) => random.nextInt(256))),
      type: type,
      blob: Uint8List.fromList(
        List.generate(blobSize, (_) => random.nextInt(256)),
      ),
      createdAt: DateTime.utc(2026, 1, 1 + seed % 28),
      updatedAt: DateTime.utc(2026, 2, 1 + seed % 28),
    );
  }

  List<StoredRecord> sampleRecords() => [
    record(1),
    record(2, type: 'otp'),
    record(3, type: 'settings'),
    record(4, type: 'card'),
    record(5, type: 'note'),
  ];

  void expectSame(List<StoredRecord> actual, List<StoredRecord> expected) {
    expect(actual, hasLength(expected.length));
    for (final (i, e) in expected.indexed) {
      expect(actual[i].id, e.id, reason: 'id $i');
      expect(actual[i].type, e.type, reason: 'type $i');
      expect(actual[i].blob, e.blob, reason: 'blob $i');
      expect(actual[i].createdAt, e.createdAt, reason: 'createdAt $i');
      expect(actual[i].updatedAt, e.updatedAt, reason: 'updatedAt $i');
    }
  }

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
    final fixture = jsonDecode(
      File('test/fixtures/crypto/vault-v1.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    header = VaultHeader.fromJsonString(jsonEncode(fixture['header']));
    vaultKey = sodium.secureCopy(base64.decode(fixture['vaultKey'] as String));
  });

  tearDownAll(() => vaultKey.dispose());

  test('500 kayıtlık yedek varsayılan yolla gidip geliyor', () async {
    final codec = BackupCodec(sodium);
    final records = [
      for (var i = 0; i < 500; i++)
        record(i, type: i % 5 == 0 ? 'note' : 'login'),
    ];
    final bytes = await codec.encode(
      header: header,
      vaultKey: vaultKey,
      records: records,
      createdAt: createdAt,
    );
    final file = codec.parse(bytes);
    expect(file.header.toJsonString(), header.toJsonString());
    final contents = await codec.open(file, vaultKey);
    expect(contents.createdAt, createdAt);
    expect(contents.version, BackupCodec.backupPayloadVersion);
    expectSame(contents.records, records);
  });

  test('yeni yol ile yazılan yedek eski okuyucuda, eskisi yeni okuyucuda '
      'açılıyor', () async {
    final inlined = BackupCodec(
      sodium,
      isolateRecordThreshold: 1 << 30,
      isolateChunkThreshold: 1 << 30,
    );
    final isolated = BackupCodec(
      sodium,
      isolateRecordThreshold: 0,
      isolateChunkThreshold: 0,
    );
    final records = sampleRecords();

    final fromIsolate = await isolated.encode(
      header: header,
      vaultKey: vaultKey,
      records: records,
      createdAt: createdAt,
    );
    expectSame(
      (await inlined.open(inlined.parse(fromIsolate), vaultKey)).records,
      records,
    );

    final fromInline = await inlined.encode(
      header: header,
      vaultKey: vaultKey,
      records: records,
      createdAt: createdAt,
    );
    final isolatedContents = await isolated.open(
      isolated.parse(fromInline),
      vaultKey,
    );
    expect(isolatedContents.createdAt, createdAt);
    expectSame(isolatedContents.records, records);
  });

  test('eski sabit yedek isolate okuyucusuyla açılıyor', () async {
    final isolated = BackupCodec(
      sodium,
      isolateRecordThreshold: 0,
      isolateChunkThreshold: 0,
    );
    final bytes = File('test/fixtures/backup/backup-v1.keykey')
        .readAsBytesSync();
    final meta = jsonDecode(
      File('test/fixtures/backup/backup-v1.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final contents = await isolated.open(isolated.parse(bytes), vaultKey);
    expect(contents.version, 1);
    expect(contents.createdAt.millisecondsSinceEpoch, meta['createdAt']);
    final expected = (meta['records'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(contents.records, hasLength(expected.length));
    for (final (i, entry) in expected.indexed) {
      final record = contents.records[i];
      expect(
        record.id.map((b) => b.toRadixString(16).padLeft(2, '0')).join(),
        entry['id'],
      );
      expect(record.type, entry['type']);
      expect(record.createdAt.millisecondsSinceEpoch, entry['createdAt']);
      expect(record.updatedAt.millisecondsSinceEpoch, entry['updatedAt']);
    }
  });

  test("yanlış anahtar isolate'te de CorruptedDataException veriyor", () async {
    final isolated = BackupCodec(
      sodium,
      isolateRecordThreshold: 0,
      isolateChunkThreshold: 0,
    );
    final bytes = File('test/fixtures/backup/backup-v1.keykey')
        .readAsBytesSync();
    final other = sodium.secureRandom(32);
    addTearDown(other.dispose);
    await expectLater(
      isolated.open(isolated.parse(bytes), other),
      throwsA(isA<CorruptedDataException>()),
    );
  });

  test(
    'isolate ve satır içi yola yalnızca yedek alt anahtarı gidiyor',
    () async {
      final spy = _SpySodium(sodium);
      final isolated = BackupCodec(
        spy,
        isolateRecordThreshold: 0,
        isolateChunkThreshold: 0,
      );
      final records = sampleRecords();
      final expected = sodium.crypto.kdfHkdfSha256.expand(
        masterKey: vaultKey,
        context: BackupCodec.backupContext,
        outLen: 32,
      );
      final expectedBytes = expected.extractBytes();
      expected.dispose();
      final vaultBytes = vaultKey.extractBytes();

      final bytes = await isolated.encode(
        header: header,
        vaultKey: vaultKey,
        records: records,
        createdAt: createdAt,
      );
      expect(spy.isolations, 1);
      expect(spy.passedKeys.single.single, expectedBytes);
      expect(spy.passedKeys.single.single, isNot(vaultBytes));
      expect(spy.crypto.created.single.disposed, isTrue);

      spy.passedKeys.clear();
      spy.crypto.created.clear();
      final contents = await isolated.open(isolated.parse(bytes), vaultKey);
      expect(spy.isolations, 2);
      expect(spy.passedKeys.single.single, expectedBytes);
      expect(spy.crypto.created.single.disposed, isTrue);
      expectSame(contents.records, records);

      final inlineSpy = _SpySodium(sodium);
      final inline = BackupCodec(
        inlineSpy,
        isolateRecordThreshold: 1 << 30,
        isolateChunkThreshold: 1 << 30,
      );
      final inlineBytes = await inline.encode(
        header: header,
        vaultKey: vaultKey,
        records: records,
        createdAt: createdAt,
      );
      expect(inlineSpy.isolations, 0);
      expect(inlineSpy.crypto.created.single.disposed, isTrue);
      final inlineContents = await inline.open(
        inline.parse(inlineBytes),
        vaultKey,
      );
      expect(inlineSpy.isolations, 0);
      expect(inlineSpy.crypto.created, hasLength(2));
      expect(inlineSpy.crypto.created.every((key) => key.disposed), isTrue);
      expectSame(inlineContents.records, records);
    },
  );

  test(
    'bırakılmış kasa anahtarı encode ve open Future hatası veriyor',
    () async {
      final isolated = BackupCodec(
        sodium,
        isolateRecordThreshold: 0,
        isolateChunkThreshold: 0,
      );
      final disposed = _DisposedKey();
      final encodeCall = isolated.encode(
        header: header,
        vaultKey: disposed,
        records: const [],
        createdAt: createdAt,
      );
      await expectLater(encodeCall, throwsA(isA<StateError>()));

      final bytes = await BackupCodec(sodium, isolateRecordThreshold: 1 << 30)
          .encode(
            header: header,
            vaultKey: vaultKey,
            records: const [],
            createdAt: createdAt,
          );
      final openCall = isolated.open(isolated.parse(bytes), disposed);
      await expectLater(openCall, throwsA(isA<StateError>()));
    },
  );
}
