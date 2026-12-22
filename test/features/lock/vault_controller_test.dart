import 'dart:async';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/crypto/vault_crypto.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

void main() {
  const password = 'ilk-Ana-Parola-47';
  const newPassword = 'ikinci-Ana-Parola-58';

  late SodiumSumo sodium;
  late VaultDatabase database;
  late VaultService service;
  late ProviderContainer container;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    database = VaultDatabase(NativeDatabase.memory());
    service = VaultService(sodium: sodium, store: VaultStore(database));
    container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
      ],
    );
    addTearDown(container.dispose);
  });

  tearDown(() => database.close());

  VaultController controller() =>
      container.read(vaultControllerProvider.notifier);

  VaultStatus status() => container.read(vaultControllerProvider);

  /// Kurulu ve kilitli bir kasa hazırlar, kurtarma anahtarını döndürür.
  Future<String> setUpLockedVault() async {
    final text = (await controller().prepareVault(password))!;
    await controller().confirmSetup(text);
    controller().lock();
    return text;
  }

  group('kasanın silinmesi (başka cihazdan)', () {
    // Tasarım: resources/docs/senkron-durdurma.md, "Kasanın silinmesi".
    test('oturum kapanıyor, kasa silinip kurulum ekranına dönülüyor', () async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);
      final session = (status() as VaultOpen).session;
      var notified = 0;
      controller().addLockListener(() => notified++);

      await controller().erase();

      expect(notified, 1);
      expect(status(), isA<VaultNotSetUp>());
      expect(await service.readHeader(), isNull);
      expect(session.isDisposed, isTrue);
      // Yeniden kurulabiliyor.
      final again = (await controller().prepareVault(newPassword))!;
      await controller().confirmSetup(again);
      expect(status(), isA<VaultOpen>());
    });
  });

  group('oturumu değiştirme (senkron kasasına katılma)', () {
    test('eski oturum kapanıyor, kasa yeni oturumla açık', () async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);
      final old = (status() as VaultOpen).session;
      var notified = 0;
      controller().addLockListener(() => notified++);
      final fresh = service.openRestoredSession(
        old.header,
        sodium.secureRandom(32),
      );

      controller().replaceSession(fresh);

      expect((status() as VaultOpen).session, same(fresh));
      expect(old.isDisposed, isTrue);
      expect(fresh.isDisposed, isFalse);
      expect(notified, 1);
    });

    test('kasa açık değilken yeni oturum siliniyor', () async {
      await setUpLockedVault();
      final header = (status() as VaultLocked).header;
      final fresh = service.openRestoredSession(
        header,
        sodium.secureRandom(32),
      );

      expect(() => controller().replaceSession(fresh), throwsStateError);
      expect(fresh.isDisposed, isTrue);
      expect(status(), isA<VaultLocked>());
    });
  });

  group('kurulum', () {
    test('doğrulanınca kasa açılıyor', () async {
      final text = (await controller().prepareVault(password))!;
      expect(status(), isA<VaultNotSetUp>());
      expect(await service.readHeader(), isNull);

      await controller().confirmSetup(text);

      expect(status(), isA<VaultOpen>());
      expect(await service.readHeader(), isNotNull);
    });

    test(
      'yanlış anahtarda oluşturulan kasa bekliyor, yeniden denenebiliyor',
      () async {
        final text = (await controller().prepareVault(password))!;

        await expectLater(controller().confirmSetup('hatali'), throwsException);
        expect(status(), isA<VaultNotSetUp>());
        expect(await service.readHeader(), isNull);

        await controller().confirmSetup(text);
        expect(status(), isA<VaultOpen>());
      },
    );

    test('vazgeçince diskte bir şey kalmıyor', () async {
      await controller().prepareVault(password);

      controller().cancelSetup();

      expect(await service.readHeader(), isNull);
      expect(controller().confirmSetup('x'), throwsStateError);
    });

    test(
      'hazırlık sürerken vazgeçilirse oluşan kasa siliniyor ve beklemiyor',
      () async {
        final gated = _GatedPrepareService(sodium);
        final gate = Completer<void>();
        gated.queued.add((gate, FakeVaultService.recoveryKey));
        final local = ProviderContainer(
          overrides: [
            vaultServiceProvider.overrideWithValue(gated),
            initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
          ],
        );
        addTearDown(local.dispose);
        final ctrl = local.read(vaultControllerProvider.notifier);

        final running = ctrl.prepareVault(password);
        ctrl.cancelSetup();
        gate.complete();

        expect(await running, isNull);
        expect(
          gated.createdKeys[FakeVaultService.recoveryKey]!.disposed,
          isTrue,
        );
        expect(
          ctrl.confirmSetup(FakeVaultService.recoveryKey),
          throwsStateError,
        );
      },
    );

    test(
      'iki hazırlık üst üste çağrılırsa yalnızca sonuncusu geçerli oluyor',
      () async {
        final gated = _GatedPrepareService(sodium);
        final firstGate = Completer<void>();
        final secondGate = Completer<void>();
        gated.queued
          ..add((firstGate, FakeVaultService.recoveryKey))
          ..add((secondGate, FakeVaultService.newRecoveryKey));
        final local = ProviderContainer(
          overrides: [
            vaultServiceProvider.overrideWithValue(gated),
            initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
          ],
        );
        addTearDown(local.dispose);
        final ctrl = local.read(vaultControllerProvider.notifier);

        final first = ctrl.prepareVault(password);
        final second = ctrl.prepareVault(newPassword);
        // İkinci önce bitse bile birinci sonradan gelip onu ezmemeli.
        secondGate.complete();
        expect(await second, FakeVaultService.newRecoveryKey);
        firstGate.complete();
        expect(await first, isNull);

        expect(gated.createdKeys, hasLength(2));
        expect(
          gated.createdKeys[FakeVaultService.recoveryKey]!.disposed,
          isTrue,
        );
        expect(
          gated.createdKeys[FakeVaultService.newRecoveryKey]!.disposed,
          isFalse,
        );

        await ctrl.confirmSetup(FakeVaultService.newRecoveryKey);
        expect(local.read(vaultControllerProvider), isA<VaultOpen>());
      },
    );

    test(
      'hazırlık sürerken denetleyici kapanırsa oluşan kasa siliniyor',
      () async {
        final gated = _GatedPrepareService(sodium);
        final gate = Completer<void>();
        gated.queued.add((gate, FakeVaultService.recoveryKey));
        final local = ProviderContainer(
          overrides: [
            vaultServiceProvider.overrideWithValue(gated),
            initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
          ],
        );
        final ctrl = local.read(vaultControllerProvider.notifier);

        final running = ctrl.prepareVault(password);
        local.dispose();
        gate.complete();

        expect(await running, isNull);
        expect(
          gated.createdKeys[FakeVaultService.recoveryKey]!.disposed,
          isTrue,
        );
      },
    );
  });

  group('kilit', () {
    test('anahtarları siliyor ve üst bilgiyi koruyor', () async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);
      final session = (status() as VaultOpen).session;

      controller().lock();

      final locked = status();
      expect(locked, isA<VaultLocked>());
      expect(
        (locked as VaultLocked).header.toJsonString(),
        session.header.toJsonString(),
      );
      expect(session.isDisposed, isTrue);
      expect(() => session.vaultKey, throwsA(isA<VaultLockedException>()));
      expect(() => session.records, throwsA(isA<VaultLockedException>()));
    });

    test('kilitliyken yeniden kilitlemek zararsız', () async {
      await setUpLockedVault();

      controller().lock();

      expect(status(), isA<VaultLocked>());
    });

    test('Argon2id sürerken kilitlenirse kasa açılmıyor', () async {
      await setUpLockedVault();

      final pending = controller().unlockWithPassword(password);
      controller().lock();
      final attempt = await pending;

      expect(attempt, isA<PasswordAccepted>());
      expect(status(), isA<VaultLocked>());
    });

    test('kilitten sonra parolayla yeniden açılıyor', () async {
      await setUpLockedVault();

      final attempt = await controller().unlockWithPassword(password);

      expect(attempt, isA<PasswordAccepted>());
      expect(status(), isA<VaultOpen>());
    });

    test('yanlış parola kilitli bırakıyor', () async {
      await setUpLockedVault();

      final attempt = await controller().unlockWithPassword('yanlis-parola-9');

      expect(attempt, isA<PasswordRejected>());
      expect(status(), isA<VaultLocked>());
    });

    test('parola değişince kilit yeni üst bilgiyi kullanıyor', () async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);

      await controller().changePassword(
        currentPassword: password,
        newPassword: newPassword,
      );
      controller().lock();

      final old = await controller().unlockWithPassword(password);
      expect(old, isA<PasswordRejected>());
      final fresh = await controller().unlockWithPassword(newPassword);
      expect(fresh, isA<PasswordAccepted>());
    });
  });

  group('parola değişirken kilitlenirse', () {
    /// Kilit, işlemin farklı anlarına denk gelsin diye [delay] sonra çağrılır.
    /// Hangi anda gelirse gelsin çökmemeli, yeni parola geçerli olmalı ve
    /// bellekteki üst bilgi diskteki ile aynı kalmalı.
    Future<void> changeThenLock(Duration delay) async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);

      final pending = controller().changePassword(
        currentPassword: password,
        newPassword: newPassword,
      );
      await Future<void>.delayed(delay);
      controller().lock();
      expect(await pending, isA<PasswordAccepted>());

      final locked = status();
      expect(locked, isA<VaultLocked>());
      final stored = await service.readHeader();
      expect(
        (locked as VaultLocked).header.toJsonString(),
        stored?.toJsonString(),
      );

      final old = await controller().unlockWithPassword(password);
      expect(old, isA<PasswordRejected>());
      final fresh = await controller().unlockWithPassword(newPassword);
      expect(fresh, isA<PasswordAccepted>());
    }

    for (final milliseconds in [0, 1, 20, 150, 400]) {
      test('$milliseconds ms sonra kilit: tutarlı ve çökmüyor', () async {
        await changeThenLock(Duration(milliseconds: milliseconds));
      });
    }

    test(
      'üst bilgi yazıldıktan hemen sonra kilit: yeni parola geçerli',
      () async {
        final text = (await controller().prepareVault(password))!;
        await controller().confirmSetup(text);
        final before = (await service.readHeader())!.toJsonString();

        final pending = controller().changePassword(
          currentPassword: password,
          newPassword: newPassword,
        );
        while ((await service.readHeader())!.toJsonString() == before) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        controller().lock();
        await pending;

        final attempt = await controller().unlockWithPassword(newPassword);
        expect(attempt, isA<PasswordAccepted>());
      },
    );
  });

  group('yeni kurtarma anahtarı', () {
    Future<(String, PendingRecoveryKey)> openAndPrepare() async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);
      final (attempt, pending) = await controller().prepareNewRecoveryKey(
        password,
      );
      expect(attempt, isA<PasswordAccepted>());
      return (text, pending!);
    }

    test('doğrulanınca kilit yeni anahtarı kullanıyor', () async {
      final (oldText, pending) = await openAndPrepare();

      await controller().confirmNewRecoveryKey(
        pending,
        pending.recoveryKeyText,
      );
      controller().lock();

      expect(
        () => controller().unlockWithRecoveryKey(oldText),
        throwsA(isA<WrongSecretException>()),
      );
      controller().unlockWithRecoveryKey(pending.recoveryKeyText);
      expect(status(), isA<VaultRecovering>());
    });

    test('hazırlarken kilitlenirse yarıda kalıyor', () async {
      final text = (await controller().prepareVault(password))!;
      await controller().confirmSetup(text);
      final before = (await service.readHeader())!.toJsonString();

      final running = controller().prepareNewRecoveryKey(password);
      controller().lock();
      final (attempt, pending) = await running;

      expect(attempt, isA<PasswordInterrupted>());
      expect(pending, isNull);
      expect((await service.readHeader())!.toJsonString(), before);
    });

    test(
      'doğrularken kilitlenirse kilit diskteki üst bilgiyi kullanıyor',
      () async {
        final (_, pending) = await openAndPrepare();

        final running = controller().confirmNewRecoveryKey(
          pending,
          pending.recoveryKeyText,
        );
        controller().lock();
        await running;

        final locked = status() as VaultLocked;
        expect(
          locked.header.toJsonString(),
          (await service.readHeader())!.toJsonString(),
        );
        controller().unlockWithRecoveryKey(pending.recoveryKeyText);
        expect(status(), isA<VaultRecovering>());
      },
    );

    test('kilitliyken doğrulama yapılamıyor', () async {
      final (_, pending) = await openAndPrepare();
      controller().lock();

      await expectLater(
        controller().confirmNewRecoveryKey(pending, pending.recoveryKeyText),
        throwsA(isA<VaultLockedException>()),
      );
    });
  });

  // Windows Hello penceresi kipli değil: Hello beklerken kilit ekranı
  // kullanılabilir kalıyor. Hello sonradan biterse kasanın o anki hali
  // (parolayla açılmış ya da kurtarmada) değişmemeli.
  group('Hello beklerken başka yolla açılırsa', () {
    const texts = BiometricTexts(title: 'Başlık', negativeButton: 'Vazgeç');
    late _GatedBridge bridge;
    late String recoveryText;

    setUp(() async {
      bridge = _GatedBridge();
      final store = VaultStore(database);
      service = VaultService(sodium: sodium, store: store, biometric: bridge);
      container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
        ],
      );
      addTearDown(container.dispose);
      recoveryText = (await controller().prepareVault(password))!;
      await controller().confirmSetup(recoveryText);
      expect(
        await controller().enableBiometric(texts),
        isA<BiometricSuccess<void>>(),
      );
      controller().lock();
    });

    test('parolayla açılan oturum yerinde kalıyor', () async {
      bridge.gate = Completer<void>();
      final hello = controller().unlockWithBiometric(texts);
      await controller().unlockWithPassword(password);
      final opened = (status() as VaultOpen).session;

      bridge.gate!.complete();
      await hello;

      expect((status() as VaultOpen).session, same(opened));
      expect(opened.isDisposed, isFalse);
    });

    test('kurtarma yeni parola istemeye devam ediyor', () async {
      bridge.gate = Completer<void>();
      final hello = controller().unlockWithBiometric(texts);
      expect(
        () => controller().unlockWithRecoveryKey(recoveryText),
        returnsNormally,
      );
      expect(status(), isA<VaultRecovering>());

      bridge.gate!.complete();
      await hello;

      expect(status(), isA<VaultRecovering>());
    });
  });

  group('kurtarma', () {
    test('yeni parola belirlenmeden kasa açık sayılmıyor', () async {
      final text = await setUpLockedVault();

      controller().unlockWithRecoveryKey(text);
      expect(status(), isA<VaultRecovering>());

      await controller().setNewPassword(newPassword);
      expect(status(), isA<VaultOpen>());

      controller().lock();
      final attempt = await controller().unlockWithPassword(newPassword);
      expect(attempt, isA<PasswordAccepted>());
    });

    test('kurtarma sırasında kilitlenince anahtar siliniyor', () async {
      final text = await setUpLockedVault();
      controller().unlockWithRecoveryKey(text);
      final session = (status() as VaultRecovering).session;

      controller().lock();

      expect(status(), isA<VaultLocked>());
      expect(session.isDisposed, isTrue);
    });

    test('yeni parola yazılırken kilitlenince yeni parola geçerli', () async {
      final text = await setUpLockedVault();
      controller().unlockWithRecoveryKey(text);

      final pending = controller().setNewPassword(newPassword);
      controller().lock();
      await pending;

      expect(status(), isA<VaultLocked>());
      final attempt = await controller().unlockWithPassword(newPassword);
      expect(attempt, isA<PasswordAccepted>());
    });

    test('yanlış anahtar kilitli bırakıyor', () async {
      await setUpLockedVault();

      expect(
        () => controller().unlockWithRecoveryKey('gecersiz'),
        throwsException,
      );
      expect(status(), isA<VaultLocked>());
    });
  });
}

/// Keystore'u taklit eder; [gate] verilirse açma onu bekler.
final class _GatedBridge implements BiometricBridge {
  Completer<void>? gate;

  static const _tag = 16;

  @override
  Future<BiometricSupport> support() async => BiometricSupport.available;

  @override
  Future<BiometricOutcome<StoredBiometricSlot>> wrap(
    Uint8List plainText,
    Uint8List associatedData,
    BiometricTexts texts,
  ) async {
    final cipherText = Uint8List(plainText.length + _tag)
      ..setRange(0, plainText.length, plainText.map((byte) => byte ^ 0x5A));
    return BiometricSuccess(
      StoredBiometricSlot(iv: Uint8List(12), cipherText: cipherText),
    );
  }

  @override
  Future<BiometricOutcome<Uint8List>> unwrap(
    StoredBiometricSlot slot,
    Uint8List associatedData,
    BiometricTexts texts,
  ) async {
    await gate?.future;
    return BiometricSuccess(
      Uint8List.fromList(
        slot.cipherText
            .sublist(0, slot.cipherText.length - _tag)
            .map((byte) => byte ^ 0x5A)
            .toList(),
      ),
    );
  }

  @override
  Future<void> deleteKey() async {}
}

final class _TrackingSecureKey implements SecureKey {
  new(this.inner);

  final SecureKey inner;
  bool disposed = false;

  @override
  void dispose() {
    disposed = true;
    inner.dispose();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Her [prepareVault] çağrısını sıradaki kapıda bekletir ve üretilen
/// anahtarın silinip silinmediğini izler.
final class _GatedPrepareService extends FakeVaultService {
  new(super.sodium);

  final List<(Completer<void>, String)> queued = [];
  final Map<String, _TrackingSecureKey> createdKeys = {};

  @override
  Future<PendingVault> prepareVault(String password) async {
    final (gate, text) = queued.removeAt(0);
    await gate.future;
    final key = _TrackingSecureKey(sodium.secureRandom(32));
    createdKeys[text] = key;
    return PendingVault(
      CreatedVault(header: header, vaultKey: key, recoveryKeyText: text),
    );
  }

  @override
  Future<VaultSession> confirmRecoveryKey(
    PendingVault pending,
    String typedRecoveryKey,
  ) async {
    if (typedRecoveryKey != pending.recoveryKeyText) {
      throw const WrongSecretException();
    }
    final raw = pending.created.vaultKey;
    final real = raw is _TrackingSecureKey ? raw.inner : raw;
    return VaultSession(
      header: header,
      vaultKey: raw,
      records: RecordCipher(sodium, real, header.vaultId),
    );
  }
}
