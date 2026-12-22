import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/kdf_failing_sodium.dart';

void main() {
  const password = 'ilk-Ana-Parola-47';
  const newPassword = 'ikinci-Ana-Parola-58';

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
    now = DateTime.utc(2026, 11, 5, 12);
    service = VaultService(sodium: sodium, store: store, clock: () => now);
  });

  tearDown(() => database.close());

  /// Kasayı kurar. Sonuç oturumu ve kurtarma anahtarı metni.
  Future<(VaultSession, String)> createVault() async {
    final pending = await service.prepareVault(password);
    final text = pending.recoveryKeyText;
    final session = await service.confirmRecoveryKey(pending, text);
    addTearDown(session.dispose);
    return (session, text);
  }

  group('kasa oluşturma', () {
    test('doğrulama olmadan diske bir şey yazılmıyor', () async {
      final pending = await service.prepareVault(password);
      addTearDown(pending.dispose);

      expect(await service.readHeader(), isNull);
    });

    test('kurtarma anahtarı yazılınca kasa kuruluyor ve açılıyor', () async {
      final (session, _) = await createVault();

      final stored = await service.readHeader();
      expect(stored?.toJsonString(), session.header.toJsonString());
    });

    test('yanlış biçimli anahtar diske yazdırmıyor', () async {
      final pending = await service.prepareVault(password);
      addTearDown(pending.dispose);

      await expectLater(
        service.confirmRecoveryKey(pending, 'bu-bir-anahtar-degil'),
        throwsA(isA<InvalidRecoveryKeyException>()),
      );
      expect(await service.readHeader(), isNull);
    });

    test('başka kasanın anahtarı diske yazdırmıyor', () async {
      final other = await service.prepareVault(password);
      addTearDown(other.dispose);
      final pending = await service.prepareVault(password);
      addTearDown(pending.dispose);

      await expectLater(
        service.confirmRecoveryKey(pending, other.recoveryKeyText),
        throwsA(isA<WrongSecretException>()),
      );
      expect(await service.readHeader(), isNull);
    });

    test('kısa parola reddediliyor', () {
      expect(service.prepareVault('kisa'), throwsArgumentError);
    });
  });

  group('parolayla açma', () {
    test('doğru parola kasayı açıyor ve kayıtlar okunuyor', () async {
      final (session, _) = await createVault();
      final recordId = sodium.randombytes.buf(16);
      final plain = Uint8List.fromList(utf8.encode('gizli içerik'));
      final blob = session.records.encrypt(
        recordId: recordId,
        type: 'login',
        plainText: plain,
      );

      final outcome = await service.unlockWithPassword(
        session.header,
        password,
      );
      addTearDown(outcome.session!.dispose);

      expect(outcome.attempt, isA<PasswordAccepted>());
      expect(
        outcome.session!.records.decrypt(
          recordId: recordId,
          type: 'login',
          blob: blob,
        ),
        plain,
      );
    });

    test('yanlış parola açmıyor ve sayacı artırıyor', () async {
      final (session, _) = await createVault();

      final outcome = await service.unlockWithPassword(
        session.header,
        'yanlis-parola-99',
      );

      expect(outcome.attempt, isA<PasswordRejected>());
      expect(outcome.session, isNull);
      final attempts = await store.readUnlockAttempts();
      expect(attempts.failedAttempts, 1);
    });

    test('doğru parola sayacı sıfırlıyor', () async {
      final (session, _) = await createVault();
      await service.unlockWithPassword(session.header, 'yanlis-parola-99');

      final outcome = await service.unlockWithPassword(
        session.header,
        password,
      );
      addTearDown(outcome.session!.dispose);

      final attempts = await store.readUnlockAttempts();
      expect(attempts.failedAttempts, 0);
    });

    test('bekleme sürerken parola hiç denenmiyor', () async {
      final (session, _) = await createVault();
      for (var i = 0; i < 4; i++) {
        await store.registerFailedAttempt(now);
      }

      final outcome = await service.unlockWithPassword(
        session.header,
        password,
      );

      expect(outcome.session, isNull);
      expect(
        outcome.attempt,
        isA<PasswordMustWait>().having(
          (attempt) => attempt.wait,
          'wait',
          const Duration(seconds: 5),
        ),
      );
      // Denenmeyen parola sayacı artırmaz.
      final attempts = await store.readUnlockAttempts();
      expect(attempts.failedAttempts, 4);
    });

    test('bekleme bitince doğru parola açıyor', () async {
      final (session, _) = await createVault();
      for (var i = 0; i < 4; i++) {
        await store.registerFailedAttempt(now);
      }
      now = now.add(const Duration(seconds: 6));

      final outcome = await service.unlockWithPassword(
        session.header,
        password,
      );
      addTearDown(outcome.session!.dispose);

      expect(outcome.attempt, isA<PasswordAccepted>());
    });

    test('yanlış parola sonrası kalan bekleme bildiriliyor', () async {
      final (session, _) = await createVault();
      for (var i = 0; i < 3; i++) {
        await store.registerFailedAttempt(
          now.subtract(const Duration(hours: 1)),
        );
      }

      final outcome = await service.unlockWithPassword(
        session.header,
        'yanlis-parola-99',
      );

      expect(
        outcome.attempt,
        isA<PasswordRejected>().having(
          (attempt) => attempt.wait,
          'wait',
          const Duration(seconds: 5),
        ),
      );
    });

    test('saat geri alınınca bekleme atlanamıyor', () async {
      final (session, _) = await createVault();
      for (var i = 0; i < 8; i++) {
        await store.registerFailedAttempt(now);
      }

      now = now.subtract(const Duration(days: 30));
      final outcome = await service.unlockWithPassword(
        session.header,
        password,
      );

      expect(
        outcome.attempt,
        isA<PasswordMustWait>().having(
          (attempt) => attempt.wait,
          'wait',
          const Duration(minutes: 5),
        ),
      );
      // Süre geçmiş saate göre yeniden işliyor.
      final attempts = await store.readUnlockAttempts();
      expect(attempts.lastFailedAt, now);

      now = now.add(const Duration(minutes: 1));
      expect(await service.remainingWait(), const Duration(minutes: 4));
    });

    test('sayaç yeniden açılan veritabanında korunuyor', () async {
      final (session, _) = await createVault();
      await service.unlockWithPassword(session.header, 'yanlis-parola-99');

      final restarted = VaultService(
        sodium: sodium,
        store: VaultStore(database),
        clock: () => now,
      );
      await restarted.unlockWithPassword(session.header, 'yanlis-parola-99');

      final attempts = await store.readUnlockAttempts();
      expect(attempts.failedAttempts, 2);
    });

    test('sayaç sıfırlanırken hata olursa açılan anahtar siliniyor', () async {
      final (session, _) = await createVault();
      await database.customStatement(
        'CREATE TRIGGER fail_reset BEFORE DELETE ON unlock_state '
        "BEGIN SELECT RAISE(ABORT, 'reset-hata'); END;",
      );
      final tracking = _TrackingSodium(sodium);
      final tracked = VaultService(
        sodium: tracking,
        store: store,
        clock: () => now,
      );

      await expectLater(
        tracked.unlockWithPassword(session.header, password),
        throwsException,
      );

      expect(tracking.createdKeys, hasLength(1));
      expect(tracking.createdKeys.single.disposed, isTrue);
    });

    // Argon2id hata döndürürse (örneğin bellek ayrılamazsa) parola denenmemiş
    // olur: anlaşılır bir hata döner ve deneme sayılmaz.
    group('Argon2id hata verirse', () {
      late KdfFailingSodium failing;
      late VaultService failingService;

      setUp(() {
        failing = KdfFailingSodium();
        failingService = VaultService(
          sodium: failing,
          store: store,
          clock: () => now,
        );
      });

      test('anlaşılır hata dönüyor, deneme sayılmıyor', () async {
        final (session, _) = await createVault();
        int? duringKdf;
        failing.onRun = () async {
          duringKdf = (await store.readUnlockAttempts()).failedAttempts;
        };

        await expectLater(
          failingService.unlockWithPassword(session.header, password),
          throwsA(isA<KeyDerivationFailedException>()),
        );

        // Sayaç Argon2id'den önce diske yazıldı (uygulamayı öldürerek deneme
        // kazanılamaz); hata açıkça dönünce geri alındı.
        expect(failing.runs, 1);
        expect(duringKdf, 1);
        final attempts = await store.readUnlockAttempts();
        expect(attempts.failedAttempts, 0);
        expect(attempts.lastFailedAt, isNull);
        expect(await failingService.remainingWait(), Duration.zero);
      });

      test('önceki hatalı denemeler olduğu gibi kalıyor', () async {
        final (session, _) = await createVault();
        final earlier = now;
        for (var i = 0; i < 4; i++) {
          await store.registerFailedAttempt(earlier);
        }
        now = now.add(const Duration(seconds: 6));

        await expectLater(
          failingService.unlockWithPassword(session.header, password),
          throwsA(isA<KeyDerivationFailedException>()),
        );

        final attempts = await store.readUnlockAttempts();
        expect(attempts.failedAttempts, 4);
        expect(attempts.lastFailedAt, earlier);
        // Yeni bekleme doğmadı.
        expect(await failingService.remainingWait(), Duration.zero);
      });

      test('bekleme sürerken Argon2id hiç çalışmıyor', () async {
        final (session, _) = await createVault();
        for (var i = 0; i < 4; i++) {
          await store.registerFailedAttempt(now);
        }

        final outcome = await failingService.unlockWithPassword(
          session.header,
          password,
        );

        expect(outcome.attempt, isA<PasswordMustWait>());
        expect(failing.runs, 0);
        expect((await store.readUnlockAttempts()).failedAttempts, 4);
      });

      test(
        'parola değiştirmede de deneme sayılmıyor, üst bilgi aynı',
        () async {
          final (session, _) = await createVault();
          final before = session.header.toJsonString();

          await expectLater(
            failingService.changePassword(
              session,
              currentPassword: password,
              newPassword: newPassword,
            ),
            throwsA(isA<KeyDerivationFailedException>()),
          );

          expect((await store.readUnlockAttempts()).failedAttempts, 0);
          expect(session.header.toJsonString(), before);
          expect((await store.readHeader())!.toJsonString(), before);
        },
      );
    });
  });

  group('ana parola değiştirme', () {
    test('kayıtlar okunabilir kalıyor, eski parola çalışmıyor', () async {
      final (session, text) = await createVault();
      final recordId = sodium.randombytes.buf(16);
      final plain = Uint8List.fromList(utf8.encode('gizli içerik'));
      final blob = session.records.encrypt(
        recordId: recordId,
        type: 'login',
        plainText: plain,
      );

      final attempt = await service.changePassword(
        session,
        currentPassword: password,
        newPassword: newPassword,
      );
      expect(attempt, isA<PasswordAccepted>());

      final stored = (await service.readHeader())!;
      expect(stored.toJsonString(), session.header.toJsonString());

      final old = await service.unlockWithPassword(stored, password);
      expect(old.attempt, isA<PasswordRejected>());

      final fresh = await service.unlockWithPassword(stored, newPassword);
      addTearDown(fresh.session!.dispose);
      expect(
        fresh.session!.records.decrypt(
          recordId: recordId,
          type: 'login',
          blob: blob,
        ),
        plain,
      );

      final recovered = service.unlockWithRecoveryKey(stored, text);
      addTearDown(recovered.dispose);
      expect(
        recovered.records.decrypt(
          recordId: recordId,
          type: 'login',
          blob: blob,
        ),
        plain,
      );
    });

    test('mevcut parola yanlışsa hiçbir şey değişmiyor', () async {
      final (session, _) = await createVault();
      final before = session.header.toJsonString();

      final attempt = await service.changePassword(
        session,
        currentPassword: 'yanlis-parola-99',
        newPassword: newPassword,
      );

      expect(attempt, isA<PasswordRejected>());
      expect(session.header.toJsonString(), before);
      final stored = await service.readHeader();
      expect(stored?.toJsonString(), before);
    });

    test('kısa yeni parola reddediliyor', () async {
      final (session, _) = await createVault();

      expect(
        service.changePassword(
          session,
          currentPassword: password,
          newPassword: 'kisa',
        ),
        throwsArgumentError,
      );
    });
  });

  group('yeni kurtarma anahtarı', () {
    Future<PendingRecoveryKey> prepare(VaultSession session) async {
      final (attempt, pending) = await service.prepareNewRecoveryKey(
        session,
        password,
      );
      expect(attempt, isA<PasswordAccepted>());
      return pending!;
    }

    test('doğrulanınca yazılıyor, eski anahtar artık açmıyor', () async {
      final (session, oldText) = await createVault();
      final recordId = sodium.randombytes.buf(16);
      final plain = Uint8List.fromList(utf8.encode('gizli içerik'));
      final blob = session.records.encrypt(
        recordId: recordId,
        type: 'login',
        plainText: plain,
      );
      final pending = await prepare(session);
      expect(pending.recoveryKeyText, isNot(oldText));
      // Hazırlık diske bir şey yazmaz.
      expect(
        (await service.readHeader())!.toJsonString(),
        session.header.toJsonString(),
      );

      await service.confirmNewRecoveryKey(
        session,
        pending,
        pending.recoveryKeyText,
      );

      final stored = (await service.readHeader())!;
      expect(stored.toJsonString(), session.header.toJsonString());
      expect(
        () => service.unlockWithRecoveryKey(stored, oldText),
        throwsA(isA<WrongSecretException>()),
      );
      final recovered = service.unlockWithRecoveryKey(
        stored,
        pending.recoveryKeyText,
      );
      addTearDown(recovered.dispose);
      expect(
        recovered.records.decrypt(
          recordId: recordId,
          type: 'login',
          blob: blob,
        ),
        plain,
      );
      final opened = await service.unlockWithPassword(stored, password);
      addTearDown(opened.session!.dispose);
      expect(opened.attempt, isA<PasswordAccepted>());
    });

    test('yanlış parola hiçbir şey hazırlamıyor ve sayacı artırıyor', () async {
      final (session, _) = await createVault();
      final before = session.header.toJsonString();

      final (attempt, pending) = await service.prepareNewRecoveryKey(
        session,
        'yanlis-parola-99',
      );

      expect(attempt, isA<PasswordRejected>());
      expect(pending, isNull);
      expect(session.header.toJsonString(), before);
      expect((await store.readUnlockAttempts()).failedAttempts, 1);
    });

    test('bekleme sürerken parola denenmiyor', () async {
      final (session, _) = await createVault();
      for (var i = 0; i < 4; i++) {
        await store.registerFailedAttempt(now);
      }

      final (attempt, pending) = await service.prepareNewRecoveryKey(
        session,
        password,
      );

      expect(attempt, isA<PasswordMustWait>());
      expect(pending, isNull);
      expect((await store.readUnlockAttempts()).failedAttempts, 4);
    });

    test('yanlış yazılan anahtar diske yazdırmıyor', () async {
      final (session, oldText) = await createVault();
      final before = session.header.toJsonString();
      final pending = await prepare(session);

      await expectLater(
        service.confirmNewRecoveryKey(session, pending, 'ABCDE'),
        throwsA(isA<InvalidRecoveryKeyException>()),
      );
      await expectLater(
        service.confirmNewRecoveryKey(session, pending, oldText),
        throwsA(isA<WrongSecretException>()),
      );

      expect(session.header.toJsonString(), before);
      expect((await service.readHeader())!.toJsonString(), before);
    });

    test('arada parola değişirse yeni parola yuvası korunuyor', () async {
      final (session, _) = await createVault();
      final pending = await prepare(session);
      final changed = await service.changePassword(
        session,
        currentPassword: password,
        newPassword: newPassword,
      );
      expect(changed, isA<PasswordAccepted>());

      await service.confirmNewRecoveryKey(
        session,
        pending,
        pending.recoveryKeyText,
      );

      final stored = (await service.readHeader())!;
      final opened = await service.unlockWithPassword(stored, newPassword);
      addTearDown(opened.session!.dispose);
      expect(opened.attempt, isA<PasswordAccepted>());
      service.unlockWithRecoveryKey(stored, pending.recoveryKeyText).dispose();
    });

    test('başka kasanın bekleyen anahtarı kabul edilmiyor', () async {
      final (session, _) = await createVault();
      final pending = await prepare(session);
      final otherDatabase = VaultDatabase(NativeDatabase.memory());
      addTearDown(otherDatabase.close);
      final other = VaultService(
        sodium: sodium,
        store: VaultStore(otherDatabase),
        clock: () => now,
      );
      final otherPending = await other.prepareVault(password);
      final otherSession = await other.confirmRecoveryKey(
        otherPending,
        otherPending.recoveryKeyText,
      );
      addTearDown(otherSession.dispose);

      await expectLater(
        service.confirmNewRecoveryKey(
          otherSession,
          pending,
          pending.recoveryKeyText,
        ),
        throwsStateError,
      );
    });
  });

  group('yuva zamanları', () {
    test('parola değişikliği yalnızca parola zamanını yazıyor', () async {
      final (session, _) = await createVault();

      await service.changePassword(
        session,
        currentPassword: password,
        newPassword: newPassword,
      );

      final times = await store.readHeaderTimes();
      expect(times.passwordChangedAt, now);
      expect(times.recoveryChangedAt, isNull);
    });

    // Eşitleme bu arada öteki yuvayı diske yazmış olabilir; oturumun
    // elindeki üst bilgi o anda eski kalır (ikinci oturum bunu taklit eder).
    VaultSession staleCopy(VaultSession session) {
      final copy = service.openRestoredSession(
        session.header,
        sodium.secureCopy(session.vaultKey.extractBytes()),
      );
      addTearDown(copy.dispose);
      return copy;
    }

    test(
      'parola değişikliği arada yenilenen kurtarma yuvasını koruyor',
      () async {
        final (session, _) = await createVault();
        final other = staleCopy(session);
        final (_, pending) = await service.prepareNewRecoveryKey(
          other,
          password,
        );
        now = now.add(const Duration(minutes: 1));
        final renewedAt = now;
        await service.confirmNewRecoveryKey(
          other,
          pending!,
          pending.recoveryKeyText,
        );
        now = now.add(const Duration(minutes: 1));

        await service.changePassword(
          session,
          currentPassword: password,
          newPassword: newPassword,
        );

        final stored = (await service.readHeader())!;
        service
            .unlockWithRecoveryKey(stored, pending.recoveryKeyText)
            .dispose();
        final opened = await service.unlockWithPassword(stored, newPassword);
        addTearDown(() => opened.session?.dispose());
        expect(opened.attempt, isA<PasswordAccepted>());
        expect((await store.readHeaderTimes()).recoveryChangedAt, renewedAt);
        expect(session.header.toJsonString(), stored.toJsonString());
      },
    );

    test('kurtarma yenilemesi arada değişen parola yuvasını koruyor', () async {
      final (session, _) = await createVault();
      final (_, pending) = await service.prepareNewRecoveryKey(
        session,
        password,
      );
      final other = staleCopy(session);
      now = now.add(const Duration(minutes: 1));
      final changedAt = now;
      await service.changePassword(
        other,
        currentPassword: password,
        newPassword: newPassword,
      );
      now = now.add(const Duration(minutes: 1));

      await service.confirmNewRecoveryKey(
        session,
        pending!,
        pending.recoveryKeyText,
      );

      final stored = (await service.readHeader())!;
      final opened = await service.unlockWithPassword(stored, newPassword);
      addTearDown(() => opened.session?.dispose());
      expect(opened.attempt, isA<PasswordAccepted>());
      service.unlockWithRecoveryKey(stored, pending.recoveryKeyText).dispose();
      expect((await store.readHeaderTimes()).passwordChangedAt, changedAt);
    });

    test('kurtarma yenilemesi yalnızca kurtarma zamanını yazıyor', () async {
      final (session, _) = await createVault();
      final (_, pending) = await service.prepareNewRecoveryKey(
        session,
        password,
      );

      await service.confirmNewRecoveryKey(
        session,
        pending!,
        pending.recoveryKeyText,
      );

      final times = await store.readHeaderTimes();
      expect(times.passwordChangedAt, isNull);
      expect(times.recoveryChangedAt, now);
    });

    test('kurtarma anahtarıyla yeni parola, parola zamanını yazıyor', () async {
      final (session, text) = await createVault();
      final recovered = service.unlockWithRecoveryKey(session.header, text);
      addTearDown(recovered.dispose);

      await service.setNewPassword(recovered, newPassword);

      final times = await store.readHeaderTimes();
      expect(times.passwordChangedAt, now);
      expect(times.recoveryChangedAt, isNull);
    });
  });

  group('kurtarma anahtarıyla erişim', () {
    test('doğru anahtar açıyor, yeni parola belirlenebiliyor', () async {
      final (session, text) = await createVault();
      await service.unlockWithPassword(session.header, 'yanlis-parola-99');

      final recovered = service.unlockWithRecoveryKey(session.header, text);
      addTearDown(recovered.dispose);
      await service.setNewPassword(recovered, newPassword);

      final attempts = await store.readUnlockAttempts();
      expect(attempts.failedAttempts, 0);

      final stored = (await service.readHeader())!;
      final fresh = await service.unlockWithPassword(stored, newPassword);
      addTearDown(fresh.session!.dispose);
      expect(fresh.attempt, isA<PasswordAccepted>());

      final old = await service.unlockWithPassword(stored, password);
      expect(old.attempt, isA<PasswordRejected>());
    });

    test('geçersiz metin temiz hata veriyor', () async {
      final (session, _) = await createVault();

      expect(
        () => service.unlockWithRecoveryKey(session.header, 'gecersiz'),
        throwsA(isA<InvalidRecoveryKeyException>()),
      );
    });
  });
}

final class _TrackingSecureKey implements SecureKey {
  new(this._inner);

  final SecureKey _inner;
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    _inner.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _TrackingSodium implements SodiumSumo {
  new(this._inner);

  final SodiumSumo _inner;
  final List<_TrackingSecureKey> createdKeys = [];

  @override
  SecureKey secureCopy(Uint8List data) {
    final key = _TrackingSecureKey(_inner.secureCopy(data));
    createdKeys.add(key);
    return key;
  }

  @override
  CryptoSumo get crypto => _inner.crypto;

  @override
  Future<T> runIsolated<T>(
    SodiumIsolateCallback<T> callback, {
    List<SecureKey> secureKeys = const [],
    List<KeyPair> keyPairs = const [],
  }) =>
      _inner.runIsolated(callback, secureKeys: secureKeys, keyPairs: keyPairs);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
