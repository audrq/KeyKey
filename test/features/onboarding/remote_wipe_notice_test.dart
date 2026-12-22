import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/remote_wipe_notice_controller.dart';
import 'package:keykey/features/onboarding/data/remote_wipe_notice.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// "Bu cihazdaki kasa başka bir cihazdan silindi": kasa kalmadığı için bilgi
/// kasa dışında bir bayrak dosyasında. Tasarım:
/// resources/docs/senkron-durdurma.md, "Kasanın silinmesi".
void main() {
  late SodiumSumo sodium;

  setUpAll(() async => sodium = await SodiumSumoInit.init());

  group('bayrak dosyası', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('keykey-uzaktan');
    });

    tearDown(() => dir.delete(recursive: true));

    test('yoksa bayrak yok, yazılınca var, silinince yok', () async {
      final store = FileRemoteWipeNoticeStore(File('${dir.path}/uzaktan'));
      expect(await store.read(), isFalse);
      await store.write();
      expect(await store.read(), isTrue);
      await store.clear();
      expect(await store.read(), isFalse);
      // Olmayan dosyayı silmek sorun değil.
      await store.clear();
    });
  });

  group('kurulum ekranı', () {
    const text = 'Bu cihazdaki kasa başka bir cihazdan silindi.';

    testWidgets('bayrak varken bilgi gösteriliyor', (tester) async {
      await pumpKeyKey(
        tester,
        status: const VaultNotSetUp(),
        service: FakeVaultService(sodium),
        extraOverrides: [
          initialRemoteWipeNoticeProvider.overrideWithValue(true),
        ],
      );
      await skipIntro(tester);
      expect(find.text(text), findsOneWidget);
    });

    testWidgets('bayrak yokken gösterilmiyor', (tester) async {
      await pumpKeyKey(
        tester,
        status: const VaultNotSetUp(),
        service: FakeVaultService(sodium),
      );
      await skipIntro(tester);
      expect(find.text(text), findsNothing);
    });
  });

  group('denetleyici', () {
    test('gösterilince yazılıyor, kasa açılınca siliniyor', () async {
      final store = _MemoryStore();
      final service = FakeVaultService(sodium);
      final container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
          remoteWipeNoticeStoreProvider.overrideWithValue(store),
        ],
      );
      addTearDown(container.dispose);
      container.listen(remoteWipeNoticeProvider, (_, _) {});

      await container.read(remoteWipeNoticeProvider.notifier).show();
      expect(container.read(remoteWipeNoticeProvider), isTrue);
      expect(store.flag, isTrue);

      final vault = container.read(vaultControllerProvider.notifier);
      final key = (await vault.prepareVault(FakeVaultService.correctPassword))!;
      await vault.confirmSetup(key);
      await Future<void>.delayed(Duration.zero);

      expect(container.read(remoteWipeNoticeProvider), isFalse);
      expect(store.flag, isFalse);
    });

    // Bayrak silmeden önce yazılır; süreç silme bitmeden ölürse kasa yerinde
    // kalır. Açılışta kasa kuruluysa bayrak bayattır ve kalkar.
    test('açılışta kasa kuruluysa bayat bayrak siliniyor', () async {
      final store = _MemoryStore()..flag = true;
      final service = FakeVaultService(sodium);
      final container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(
            VaultLocked(service.header),
          ),
          remoteWipeNoticeStoreProvider.overrideWithValue(store),
          initialRemoteWipeNoticeProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      container.listen(remoteWipeNoticeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      expect(container.read(remoteWipeNoticeProvider), isFalse);
      expect(store.flag, isFalse);
    });

    test('açılışta kasa yoksa bayrak kalıyor', () async {
      final store = _MemoryStore()..flag = true;
      final container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(FakeVaultService(sodium)),
          initialVaultStatusProvider.overrideWithValue(const VaultNotSetUp()),
          remoteWipeNoticeStoreProvider.overrideWithValue(store),
          initialRemoteWipeNoticeProvider.overrideWithValue(true),
        ],
      );
      addTearDown(container.dispose);
      container.listen(remoteWipeNoticeProvider, (_, _) {});
      await Future<void>.delayed(Duration.zero);

      expect(container.read(remoteWipeNoticeProvider), isTrue);
      expect(store.flag, isTrue);
    });
  });
}

final class _MemoryStore implements RemoteWipeNoticeStore {
  bool flag = false;

  @override
  Future<void> write() async => flag = true;

  @override
  Future<void> clear() async => flag = false;
}
