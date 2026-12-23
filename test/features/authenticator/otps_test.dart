import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otp_generator.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/data/base32.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/vault_transaction.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// Yazmayı testin istediği ana kadar bekletir.
class _GatedOtpRepository extends OtpRepository {
  new({
    required super.store,
    required super.session,
    required super.sodium,
    super.clock,
  });

  Completer<void>? changeGate;
  Completer<void>? changeStarted;

  @override
  Future<OtpItem> changeLatest(
    OtpItem item,
    OtpContent Function(OtpContent) change,
  ) async {
    final started = changeStarted;
    if (started != null && !started.isCompleted) started.complete();
    await changeGate?.future;
    return await super.changeLatest(item, change);
  }
}

Uint8List _otpRecordId(int value) {
  final id = Uint8List(16);
  id.buffer.asByteData().setUint32(0, value);
  return id;
}

Future<void> _seedOtps(
  VaultStore store,
  VaultSession session,
  int count,
) async {
  final now = DateTime.utc(2026);
  final records = <StoredRecord>[];
  final secret = ascii.encode('12345678901234567890');
  for (var i = 0; i < count; i++) {
    final id = _otpRecordId(i);
    final Uint8List plain;
    const type = OtpRepository.recordType;
    if (i == 3) {
      plain = Uint8List.fromList(utf8.encode('{"version":99}'));
    } else {
      plain = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'servis-$i',
      ).toJsonBytes();
    }
    Uint8List blob;
    try {
      if (i == 1) {
        blob = session.records.encrypt(
          recordId: id,
          type: LoginRepository.recordType,
          plainText: plain,
        );
      } else if (i == 2) {
        blob = session.records.encrypt(
          recordId: _otpRecordId(100000 + i),
          type: type,
          plainText: plain,
        );
      } else {
        blob = session.records.encrypt(
          recordId: id,
          type: type,
          plainText: plain,
        );
      }
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
    if (i == 0) {
      blob = Uint8List.fromList(blob);
      blob[blob.length - 1] ^= 1;
    }
    records.add(
      StoredRecord(
        id: id,
        type: type,
        blob: blob,
        createdAt: now,
        updatedAt: now,
      ),
    );
  }
  await store.transaction(() async {
    for (final record in records) {
      await store.putRecord(record);
    }
  });
}

void main() {
  const password = 'ilk-Ana-Parola-47';
  const secretIssuer = 'gizli-servis-adi';
  const secretAccount = 'gizli-hesap-adi';
  // RFC 4226 Ek D anahtarı, HOTP kodları bilinsin diye.
  final rfcSecret = ascii.encode('12345678901234567890');

  late SodiumSumo sodium;
  late VaultDatabase database;
  late VaultStore store;
  late VaultService service;
  late DateTime now;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    database = VaultDatabase(NativeDatabase.memory());
    store = VaultStore(database);
    service = VaultService(sodium: sodium, store: store);
    now = DateTime.utc(2026, 11, 6, 12);
  });

  tearDown(() => database.close());

  Future<VaultSession> createSession() async {
    final pending = await service.prepareVault(password);
    final session = await service.confirmRecoveryKey(
      pending,
      pending.recoveryKeyText,
    );
    addTearDown(session.dispose);
    return session;
  }

  OtpRepository repositoryFor(VaultSession session) => OtpRepository(
    store: store,
    session: session,
    sodium: sodium,
    clock: () => now,
  );

  OtpContent totp(String issuer) => OtpContent(
    parameters: OtpParameters.totp(secret: rfcSecret),
    issuer: issuer,
  );

  OtpContent hotp({int counter = 0}) => OtpContent(
    parameters: OtpParameters.hotp(secret: rfcSecret, counter: counter),
    issuer: 'HOTP',
  );

  group('depo', () {
    late VaultSession session;
    late OtpRepository repository;

    setUp(() async {
      session = await createSession();
      repository = repositoryFor(session);
    });

    test('eklenen kayıt yeniden okunuyor', () async {
      final item = await repository.add(totp('A'));

      final loaded = await repository.loadAll();

      expect(loaded.unreadableCount, 0);
      expect(loaded.items.single.id, item.id);
      expect(loaded.items.single.content.issuer, 'A');
      expect(loaded.items.single.content.parameters, item.content.parameters);
      expect(loaded.items.single.createdAt, now);
    });

    test('2FA alt anahtarıyla şifreleniyor', () async {
      final item = await repository.add(totp('A'));
      final stored = (await store.getRecord(item.id))!;

      expect(stored.type, RecordCipher.otpType);
      // Aynı veri parola türüyle, yani kayıt anahtarıyla açılamaz.
      expect(
        () => session.records.decrypt(
          recordId: item.id,
          type: LoginRepository.recordType,
          blob: stored.blob,
        ),
        throwsA(isA<CorruptedDataException>()),
      );
      expect(
        session.records.decrypt(
          recordId: item.id,
          type: RecordCipher.otpType,
          blob: stored.blob,
        ),
        isNotEmpty,
      );
    });

    test('bozuk kayıt listeyi düşürmüyor, dokunulmuyor', () async {
      await repository.add(totp('Sağlam'));
      final broken = await repository.add(totp('Bozuk'));
      final stored = (await store.getRecord(broken.id))!;
      final tampered = Uint8List.fromList(stored.blob);
      tampered[tampered.length - 1] ^= 1;
      await store.putRecord(
        StoredRecord(
          id: stored.id,
          type: stored.type,
          blob: tampered,
          createdAt: stored.createdAt,
          updatedAt: stored.updatedAt,
        ),
      );

      final loaded = await repository.loadAll();

      expect(loaded.items.single.content.issuer, 'Sağlam');
      expect(loaded.unreadableCount, 1);
      expect((await store.getRecord(broken.id))!.blob, tampered);
    });

    test('bu sürümün okuyamadığı içerik listeyi düşürmüyor', () async {
      final id = sodium.randombytes.buf(16);
      await store.putRecord(
        StoredRecord(
          id: id,
          type: OtpRepository.recordType,
          blob: session.records.encrypt(
            recordId: id,
            type: OtpRepository.recordType,
            plainText: Uint8List.fromList(utf8.encode('{"version":99}')),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final loaded = await repository.loadAll();

      expect(loaded.items, isEmpty);
      expect(loaded.unreadableCount, 1);
    });

    test('parola kayıtları karışmıyor', () async {
      final logins = LoginRepository(
        store: store,
        session: session,
        sodium: sodium,
      );
      await logins.add(const LoginContent(name: 'Parola'));

      final loaded = await repository.loadAll();

      expect(loaded.items, isEmpty);
      expect(loaded.unreadableCount, 0);
    });

    test('veritabanı bellekten yeniyken update yeni gizli anahtarı, eşleşmeyi, '
        'favoriyi, çöpü ve notu korur', () async {
      final loginId = Uint8List.fromList(List.generate(16, (i) => i + 1));
      final newSecret = ascii.encode('yeni-senkron-anahtari-2026');
      final stale = await repository.add(totp('GitHub'));

      // Senkron veritabanını doğrudan günceller; bellek eski kalır.
      now = now.add(const Duration(minutes: 1));
      final syncedAt = now;
      await repository.update(
        stale,
        stale.content.copyWith(
          parameters: OtpParameters.totp(
            secret: newSecret,
            algorithm: OtpAlgorithm.sha256,
            digits: 8,
            period: 60,
          ),
          account: 'senkron@example.com',
          notes: 'senkron-notu',
          loginId: loginId,
          favorite: true,
          trashedAt: syncedAt,
        ),
      );

      // Kullanıcı eski kopyadan yalnızca servis adını değiştirir.
      now = now.add(const Duration(minutes: 1));
      await repository.update(
        stale,
        stale.content.copyWith(issuer: 'GitHub İş'),
      );

      final read = (await repository.loadAll()).items.single.content;
      expect(read.issuer, 'GitHub İş');
      expect(read.account, 'senkron@example.com');
      expect(read.notes, 'senkron-notu');
      expect(read.loginId, loginId);
      expect(read.favorite, isTrue);
      expect(read.trashedAt, syncedAt);
      expect(read.parameters.secret, newSecret);
      expect(read.parameters.algorithm, OtpAlgorithm.sha256);
      expect(read.parameters.digits, 8);
      expect(read.parameters.period, 60);
    });

    test(
      'satır yoksa ya da açılamıyorsa update eski davranışını korur',
      () async {
        final item = await repository.add(totp('A'));
        await repository.deletePermanently(item);

        final restored = await repository.update(
          item,
          item.content.copyWith(issuer: 'B'),
        );
        expect(restored.content.issuer, 'B');

        final stored = (await store.getRecord(item.id))!;
        final tampered = Uint8List.fromList(stored.blob);
        tampered[tampered.length - 1] ^= 1;
        await store.putRecord(
          StoredRecord(
            id: stored.id,
            type: stored.type,
            blob: tampered,
            createdAt: stored.createdAt,
            updatedAt: stored.updatedAt,
          ),
        );

        final recovered = await repository.update(
          restored,
          restored.content.copyWith(notes: 'kurtarıldı'),
        );
        expect(recovered.content.issuer, 'B');
        expect(recovered.content.notes, 'kurtarıldı');
      },
    );

    test('süresi dolan çöp kutusu siliniyor, dolmayan kalıyor', () async {
      final old = await repository.add(
        totp('Eski')
            .copyWith(trashedAt: now.subtract(const Duration(days: 30))),
      );
      final recent = await repository.add(
        totp('Yeni')
            .copyWith(trashedAt: now.subtract(const Duration(days: 29))),
      );

      now = now.add(const Duration(hours: 1));

      final kept = await repository.purgeExpiredTrash(
        (await repository.loadAll()).items,
      );

      expect(kept.single.id, recent.id);
      expect(await store.getRecord(old.id), isNull);
      // Silme kaydı çöpe atılan sürümün zamanını taşıyor.
      expect((await store.allTombstones()).single.deletedAt, old.updatedAt);
    });

    test('kilitlenince depo anahtara dokunamıyor, çökmüyor', () async {
      session.dispose();

      await expectLater(
        repository.add(totp('A')),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('toplu yükleme başlarken kilitlenince VaultLockedException, çökme '
        'yok', () async {
      await _seedOtps(store, session, 200);

      final future = repository.loadAll();
      session.dispose();

      await expectLater(future, throwsA(isA<VaultLockedException>()));
    });

    test(
      'toplu yüklemeden sonra oturumun anahtarı çalışmaya devam ediyor',
      () async {
        await _seedOtps(store, session, 200);

        final loaded = await repository.loadAll();
        expect(loaded.unreadableCount, 4);
        expect(loaded.items, hasLength(196));
        expect(loaded.items.map((item) => item.content.issuer).toSet(), {
          for (var i = 4; i < 200; i++) 'servis-$i',
        });

        final added = await repository.add(totp('yeni'));
        expect(added.content.issuer, 'yeni');
        final again = await repository.loadAll();
        expect(again.items, hasLength(197));
        expect(again.unreadableCount, 4);
      },
    );
  });

  test('içerik dosyada düz metin olarak durmuyor', () async {
    final directory = Directory.systemTemp.createTempSync('keykey_otp_');
    addTearDown(() => directory.deleteSync(recursive: true));
    final file = File('${directory.path}/keykey.db');
    final fileDatabase = VaultDatabase.openFile(file);
    final fileStore = VaultStore(fileDatabase);
    final fileService = VaultService(sodium: sodium, store: fileStore);
    final pending = await fileService.prepareVault(password);
    final session = await fileService.confirmRecoveryKey(
      pending,
      pending.recoveryKeyText,
    );
    addTearDown(session.dispose);
    final repository = OtpRepository(
      store: fileStore,
      session: session,
      sodium: sodium,
    );
    final secret = ascii.encode('gizli-anahtar-baytlari');

    await repository.add(
      OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: secretIssuer,
        account: secretAccount,
        notes: 'gizli-not-metni',
      ),
    );
    await fileDatabase.close();

    final raw = file.readAsBytesSync();
    bool contains(List<int> needle) {
      for (var i = 0; i <= raw.length - needle.length; i++) {
        var matched = true;
        for (var j = 0; j < needle.length; j++) {
          if (raw[i + j] != needle[j]) {
            matched = false;
            break;
          }
        }
        if (matched) return true;
      }
      return false;
    }

    for (final text in [
      secretIssuer,
      secretAccount,
      'gizli-not-metni',
      Base32.encode(secret),
    ]) {
      expect(contains(utf8.encode(text)), isFalse, reason: text);
    }
    expect(contains(secret), isFalse, reason: 'ham anahtar');
  });

  group('denetleyici', () {
    late ProviderContainer container;
    late VaultSession session;

    Future<OtpsLoaded> loaded() async {
      for (var i = 0; i < 200; i++) {
        final state = container.read(otpsControllerProvider);
        if (state is OtpsLoaded) return state;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('Kayıtlar yüklenmedi');
    }

    setUp(() async {
      session = await createSession();
      container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          otpRepositoryFactoryProvider.overrideWithValue(repositoryFor),
        ],
      );
      addTearDown(container.dispose);
    });

    OtpsController controller() =>
        container.read(otpsControllerProvider.notifier);

    test('kasa açılınca kayıtlar yükleniyor', () async {
      await repositoryFor(session).add(totp('A'));

      final state = await loaded();

      expect(state.items.single.content.issuer, 'A');
    });

    test('depo Error fırlatınca hata durumuna geçiyor, yeniden deneyince '
        'yükleniyor', () async {
      final repository = FakeOtpRepository(
        items: [FakeOtpRepository.item(totp('A'))],
      )..loadErrors.add(StateError('isolate öldü'));
      final failing = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          otpRepositoryFactoryProvider.overrideWithValue((_) => repository),
        ],
      );
      addTearDown(failing.dispose);

      expect(failing.read(otpsControllerProvider), isA<OtpsLoading>());
      for (
        var i = 0;
        i < 200 && failing.read(otpsControllerProvider) is! OtpsFailed;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(failing.read(otpsControllerProvider), isA<OtpsFailed>());

      await failing.read(otpsControllerProvider.notifier).retry();

      final state = failing.read(otpsControllerProvider);
      expect(state, isA<OtpsLoaded>());
      expect((state as OtpsLoaded).items.single.content.issuer, 'A');
    });

    // Son inceleme: senkron başka cihazın düzenlemesini yazdı, liste henüz
    // yenilenmedi; favori eski kopyayı yazıp onu ezmesin.
    test('favori, satırın bellekte olmayan en son haline uygulanır', () async {
      await loaded();
      final item = await controller().add(totp('A'));
      await repositoryFor(session)
          .update(item, item.content.copyWith(issuer: 'B'));

      await controller().setFavorite(item, favorite: true);

      final read = (await repositoryFor(session).loadAll()).items.single;
      expect(read.content.issuer, 'B');
      expect(read.content.favorite, isTrue);
      expect((await loaded()).items.single.content.issuer, 'B');
    });

    test('ekleme, düzenleme, favori ve silme durumu güncelliyor', () async {
      await loaded();

      final item = await controller().add(totp('A'));
      expect((await loaded()).items.single.content.issuer, 'A');

      final updated = await controller().update(
        item,
        item.content.copyWith(issuer: 'B'),
      );
      expect((await loaded()).items.single.content.issuer, 'B');

      await controller().setFavorite(updated, favorite: true);
      expect((await loaded()).items.single.content.favorite, isTrue);

      await controller().moveToTrash(updated, now);
      expect((await loaded()).trashed, hasLength(1));
      expect((await loaded()).active, isEmpty);
      // Eski kopyayla yapılan çöp kutusu işlemi favoriyi geri almadı.
      expect((await loaded()).trashed.single.content.favorite, isTrue);

      await controller().restoreById(updated.id);
      expect((await loaded()).trashed, isEmpty);

      await controller().deletePermanently((await loaded()).items.single);
      expect((await loaded()).items, isEmpty);
      expect(await store.allRecords(), isEmpty);
    });

    group('HOTP', () {
      test(
        'kod eski sayaçla hesaplanıyor, sayaç önce diske yazılıyor',
        () async {
          final item = await repositoryFor(session).add(hotp());
          await loaded();

          final first = await controller().nextHotpCode(item);
          final second = await controller().nextHotpCode(item);

          // RFC 4226 Ek D, sayaç 0 ve 1.
          expect(first, '755224');
          expect(second, '287082');
          final stored = (await repositoryFor(session).loadAll()).items.single;
          expect(stored.content.parameters.counter, 2);
          expect((await loaded()).items.single.content.parameters.counter, 2);
        },
      );

      test('aynı anda iki istek aynı kodu üretmiyor', () async {
        final item = await repositoryFor(session).add(hotp(counter: 5));
        await loaded();

        final codes = await Future.wait([
          controller().nextHotpCode(item),
          controller().nextHotpCode(item),
          controller().nextHotpCode(item),
        ]);

        expect(codes, ['254676', '287922', '162583']);
        expect((await loaded()).items.single.content.parameters.counter, 8);
      });

      test('eski kopyayla yapılan düzenleme sayacı geri almıyor', () async {
        final stale = await repositoryFor(session).add(hotp());
        await loaded();
        await controller().nextHotpCode(stale);
        await controller().nextHotpCode(stale);

        await controller().update(
          stale,
          stale.content.copyWith(issuer: 'Yeni ad'),
        );
        await controller().setFavorite(stale, favorite: true);

        final current = (await loaded()).items.single.content;
        expect(current.issuer, 'Yeni ad');
        expect(current.favorite, isTrue);
        expect(current.parameters.counter, 2);
        expect(
          (await repositoryFor(
            session,
          ).loadAll()).items.single.content.parameters.counter,
          2,
        );
      });

      // Son inceleme: senkron başka cihazın ilerlettiği sayacı veritabanına
      // yazdı, liste henüz yenilenmedi. Yeni kod eski sayaçla üretilip
      // sayaç geri yazılmasın.
      test('sayaç veritabanındaki en son değerden ilerliyor', () async {
        await loaded();
        final item = await controller().add(hotp(counter: 5));
        await repositoryFor(session).update(
          item,
          item.content.copyWith(
            parameters: item.content.parameters.withCounter(9),
          ),
        );

        final code = await controller().nextHotpCode(item);

        expect(
          code,
          OtpGenerator.hotp(
            secret: item.content.parameters.secret,
            counter: 9,
            algorithm: item.content.parameters.algorithm,
          ),
        );
        expect(
          (await repositoryFor(
            session,
          ).loadAll()).items.single.content.parameters.counter,
          10,
        );
      });

      test('kullanıcının bilerek değiştirdiği sayaç korunuyor', () async {
        final item = await repositoryFor(session).add(hotp(counter: 10));
        await loaded();

        await controller().update(
          item,
          item.content.copyWith(
            parameters: item.content.parameters.withCounter(3),
          ),
        );

        expect((await loaded()).items.single.content.parameters.counter, 3);
        expect(
          OtpGenerator.codeFor(
            (await loaded()).items.single.content.parameters,
            now,
          ),
          '969429',
        );
      });

      test('senkron sayacı ilerletti + liste eski: kullanıcı başka alanı ya da '
          'daha küçük sayacı kaydedince sayaç geri gitmez', () async {
        await loaded();
        final stale = await controller().add(hotp(counter: 5));
        // Senkron veritabanında sayacı 9'a ilerletti, liste yenilenmedi.
        await repositoryFor(session).update(
          stale,
          stale.content.copyWith(
            parameters: stale.content.parameters.withCounter(9),
          ),
        );

        // Kullanıcı eski kopyadan yalnızca adı kaydeder.
        await controller().update(
          stale,
          stale.content.copyWith(issuer: 'Yeni ad'),
        );
        var stored = (await repositoryFor(session).loadAll()).items.single;
        expect(stored.content.issuer, 'Yeni ad');
        expect(stored.content.parameters.counter, 9);

        // Kullanıcı eski kopyadan 9'dan küçük bir sayaç (7) yazar.
        await controller().update(
          stale,
          stale.content.copyWith(
            parameters: stale.content.parameters.withCounter(7),
          ),
        );
        stored = (await repositoryFor(session).loadAll()).items.single;
        expect(stored.content.parameters.counter, 9);
      });
    });

    test('form açıkken senkron veritabanını değiştirip bellek yenilense de '
        'kayıt ikisini de korur', () async {
      await loaded();
      final loginId = Uint8List.fromList(List.generate(16, (i) => 20 + i));
      final newSecret = ascii.encode('bellek-yenilendi-gizli');
      final original = await controller().add(totp('GitHub'));

      // Senkron veritabanına yeni gizli anahtar, favori ve eşleşme yazar.
      await repositoryFor(session).update(
        original,
        original.content.copyWith(
          parameters: OtpParameters.totp(secret: newSecret),
          favorite: true,
          loginId: loginId,
          notes: 'senkron-notu',
        ),
      );
      // Bellek yenilenir, form hâlâ `original` ile açıktır.
      container.invalidate(otpsControllerProvider);
      await loaded();

      await controller().update(
        original,
        original.content.copyWith(issuer: 'GitHub Kişisel'),
      );

      var saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.issuer, 'GitHub Kişisel');
      expect(saved.content.parameters.secret, newSecret);
      expect(saved.content.favorite, isTrue);
      expect(saved.content.loginId, loginId);
      expect(saved.content.notes, 'senkron-notu');

      // Form kaydı (saveEdit) da liste yenilendikten sonra gelen alanı korur.
      await controller().saveEdit(
        original,
        original.content.copyWith(account: 'yeni@example.com'),
      );
      saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.account, 'yeni@example.com');
      expect(saved.content.issuer, 'GitHub Kişisel');
      expect(saved.content.parameters.secret, newSecret);
      expect(saved.content.favorite, isTrue);
      expect(saved.content.loginId, loginId);
    });

    test('senkron yeniden kurarken yapılan değişiklik kaybolmuyor', () async {
      await loaded();
      final item = await controller().add(totp('A'));
      // Süresi dolan çöp, okumanın içinde bir yazma daha yapar; kullanıcının
      // yazması o sırada biter.
      final old = await controller().add(totp('Eski'));
      await controller().moveToTrash(old, now);
      now = now.add(const Duration(days: 31));

      container.invalidate(otpsControllerProvider);
      await controller().update(item, item.content.copyWith(issuer: 'B'));

      final shown = (await loaded()).items.single;
      expect(shown.content.issuer, 'B');
    });

    test('form açıkken senkron yeni gizli anahtar getirdiyse kayıt onu ve '
        'sayacını korur', () async {
      await loaded();
      final newSecret = ascii.encode('yeni-senkron-anahtari-2026');
      final original = await controller().add(hotp(counter: 50));
      final synced = OtpParameters.hotp(secret: newSecret);
      await repositoryFor(session)
          .update(original, original.content.copyWith(parameters: synced));

      // Yalnızca ad.
      await controller().saveEdit(
        original,
        original.content.copyWith(issuer: 'Yeni ad'),
      );
      var stored = (await repositoryFor(session).loadAll()).items.single;
      expect(stored.content.issuer, 'Yeni ad');
      expect(stored.content.parameters, synced);

      // Yalnızca basamak sayısı.
      await controller().saveEdit(
        original,
        original.content.copyWith(
          parameters: OtpParameters.hotp(
            secret: rfcSecret,
            digits: 8,
            counter: 50,
          ),
        ),
      );
      stored = (await repositoryFor(session).loadAll()).items.single;
      expect(stored.content.parameters, synced);
    });

    test('silinen kayıt liste yenilenirken kaydedilirse listede de '
        'görünür', () async {
      final repository = _GatedOtpRepository(
        store: store,
        session: session,
        sodium: sodium,
        clock: () => now,
      );
      final gated = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          otpRepositoryFactoryProvider.overrideWithValue((_) => repository),
        ],
      );
      addTearDown(gated.dispose);
      Future<OtpsLoaded> gatedLoaded() async {
        for (var i = 0; i < 200; i++) {
          final state = gated.read(otpsControllerProvider);
          if (state is OtpsLoaded) return state;
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        fail('Kayıtlar yüklenmedi');
      }

      final item = await repository.add(totp('A'));
      expect((await gatedLoaded()).items, hasLength(1));

      // Senkron kaydı sildi; liste yenilenirken form kaydediliyor ve yazma
      // liste yüklendikten sonra bitiyor.
      await repository.deletePermanently(item);
      gated.invalidate(otpsControllerProvider);
      expect(gated.read(otpsControllerProvider), isA<OtpsLoading>());
      final gate = repository.changeGate = Completer<void>();
      final saving = gated
          .read(otpsControllerProvider.notifier)
          .saveEdit(item, item.content.copyWith(issuer: 'B'));
      expect((await gatedLoaded()).items, isEmpty);
      gate.complete();
      await saving;

      expect((await repository.loadAll()).items.single.content.issuer, 'B');
      expect((await gatedLoaded()).items.single.content.issuer, 'B');
    });

    test('içe aktarma işlemi bekleyen 2FA yazmasıyla kilitlenmiyor', () async {
      final gate = Completer<void>();
      final started = Completer<void>();
      final repository =
          _GatedOtpRepository(
              store: store,
              session: session,
              sodium: sodium,
              clock: () => now,
            )
            ..changeGate = gate
            ..changeStarted = started;
      final item = await repositoryFor(session).add(totp('A'));
      final gated = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          otpRepositoryFactoryProvider.overrideWithValue((_) => repository),
          vaultTransactionProvider.overrideWithValue(store.transaction),
        ],
      );
      addTearDown(gated.dispose);
      Future<OtpsLoaded> gatedLoaded() async {
        for (var i = 0; i < 200; i++) {
          final state = gated.read(otpsControllerProvider);
          if (state is OtpsLoaded) return state;
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        fail('Kayıtlar yüklenmedi');
      }

      await gatedLoaded();
      final controller = gated.read(otpsControllerProvider.notifier);
      final transaction = gated.read(vaultTransactionProvider);
      // Sıraya girmiş yazma kuyruğu tutarken bekliyor.
      final pendingUpdate = controller.update(
        item,
        item.content.copyWith(issuer: 'B'),
      );
      await started.future;
      // İçe aktarma ekranlarının sırası: önce kuyruk, sonra işlem.
      final imported = controller.runExclusive(
        (addAll) => transaction(() => addAll([totp('C')])),
      );
      gate.complete();
      await Future.wait<Object>([pendingUpdate, imported])
          .timeout(const Duration(seconds: 5));

      expect(await imported, 1);
      final stored = (await repositoryFor(session).loadAll()).items;
      expect(
        stored.map((item) => item.content.issuer),
        containsAll(['B', 'C']),
      );
      expect(
        (await gatedLoaded()).items.map((item) => item.content.issuer),
        containsAll(['B', 'C']),
      );
    });

    test('kilit çözülmüş kayıtları o anda siliyor', () async {
      await controller().add(totp(secretIssuer));
      await loaded();

      OtpsState? last;
      container.listen(
        otpsControllerProvider,
        (_, next) => last = next,
        fireImmediately: true,
      );
      expect(last, isA<OtpsLoaded>());

      container.read(vaultControllerProvider.notifier).lock();

      // Araya await girmeden: arka planda kare çizilmediği için beklenemez.
      expect(last, isA<OtpsLoading>());
    });

    test('dinleyen olmasa da kilit kayıtları siliyor', () async {
      final item = await repositoryFor(session).add(hotp());
      await loaded();
      final notifier = controller();

      container.read(vaultControllerProvider.notifier).lock();

      expect(container.read(otpsControllerProvider), isA<OtpsLoading>());
      await expectLater(
        notifier.add(totp('A')),
        throwsA(isA<VaultLockedException>()),
      );
      await expectLater(
        notifier.nextHotpCode(item),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('yükleme sürerken kilitlenince kayıtlar geri gelmiyor', () async {
      await repositoryFor(session).add(totp(secretIssuer));
      container.read(otpsControllerProvider);

      container.read(vaultControllerProvider.notifier).lock();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(container.read(otpsControllerProvider), isA<OtpsLoading>());
    });

    test('kilitten sonra yeniden açınca kayıtlar geliyor', () async {
      await repositoryFor(session).add(totp('A'));
      await loaded();

      final vault = container.read(vaultControllerProvider.notifier)..lock();
      await vault.unlockWithPassword(password);

      expect((await loaded()).items.single.content.issuer, 'A');
    });
  });
}
