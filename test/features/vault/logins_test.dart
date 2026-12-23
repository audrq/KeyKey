import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_passkey.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

Uint8List _loginRecordId(int value) {
  final id = Uint8List(16);
  id.buffer.asByteData().setUint32(0, value);
  return id;
}

Future<void> _seedLogins(
  VaultStore store,
  VaultSession session,
  int count,
) async {
  final now = DateTime.utc(2026);
  final records = <StoredRecord>[];
  for (var i = 0; i < count; i++) {
    final id = _loginRecordId(i);
    final Uint8List plain;
    const type = LoginRepository.recordType;
    if (i == 3) {
      plain = Uint8List.fromList(utf8.encode('{"version":99}'));
    } else {
      plain = LoginContent(
        name: 'site-$i',
        password: 'parola-$i',
      ).toJsonBytes();
    }
    Uint8List blob;
    try {
      if (i == 1) {
        blob = session.records.encrypt(
          recordId: id,
          type: RecordCipher.otpType,
          plainText: plain,
        );
      } else if (i == 2) {
        blob = session.records.encrypt(
          recordId: _loginRecordId(100000 + i),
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
  const secretName = 'gizli-site-adi';
  const secretPassword = 'gizli-parola-degeri';
  const secretFolder = 'gizli-klasor-adi';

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
    now = DateTime.utc(2026, 11, 5, 12);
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

  LoginRepository repositoryFor(VaultSession session) => LoginRepository(
    store: store,
    session: session,
    sodium: sodium,
    clock: () => now,
  );

  final icon = Uint8List.fromList([
    0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 7, //
  ]);
  LoginApp app({Uint8List? withIcon}) => LoginApp(
    packageName: 'com.github.android',
    certsSha256: ['a' * 64],
    icon: withIcon,
  );

  group('depo', () {
    late VaultSession session;
    late LoginRepository repository;

    setUp(() async {
      session = await createSession();
      repository = repositoryFor(session);
    });

    test('eklenen kayıt yeniden okunuyor', () async {
      final item = await repository.add(
        const LoginContent(name: secretName, password: secretPassword),
      );

      final loaded = await repository.loadAll();

      expect(loaded.unreadableCount, 0);
      expect(loaded.items, hasLength(1));
      expect(loaded.items.single.id, item.id);
      expect(loaded.items.single.content.name, secretName);
      expect(loaded.items.single.content.password, secretPassword);
      expect(loaded.items.single.createdAt, now);
    });

    test('kayıt kimlikleri farklı', () async {
      final first = await repository.add(const LoginContent(name: 'A'));
      final second = await repository.add(const LoginContent(name: 'A'));

      expect(first.id, isNot(second.id));
      expect(first.id, hasLength(16));
    });

    test('düzenleme eski parolayı geçmişe yazıyor', () async {
      final item = await repository.add(
        const LoginContent(name: 'A', password: 'eski'),
      );
      now = now.add(const Duration(days: 1));

      await repository.update(item, item.content.copyWith(password: 'yeni'));

      final read = (await repository.loadAll()).items.single;
      expect(read.content.password, 'yeni');
      expect(read.content.passwordHistory.single.password, 'eski');
      expect(read.content.passwordHistory.single.changedAt, now);
      expect(read.updatedAt, now);
      expect(read.createdAt, item.createdAt);
    });

    test(
      'veritabanı bellekten yeniyken update dokunulmayan alanı ezmez',
      () async {
        final passkey = LoginPasskey(
          credentialId: Uint8List.fromList([1, 2, 3]),
          rpId: 'posta.example.com',
          userHandle: Uint8List.fromList([4]),
          userName: 'ali',
          userDisplayName: 'Ali',
          privateKey: Uint8List.fromList([5, 6]),
          createdAt: now,
        );
        final stale = await repository.add(
          const LoginContent(
            name: 'Posta',
            username: 'ali',
            password: 'eski',
            notes: 'ilk-not',
            folder: 'Kişisel',
          ),
        );
        // Senkron veritabanına başka cihazın değişikliğini yazar; bellek eski.
        now = now.add(const Duration(minutes: 1));
        final syncedAt = now;
        final synced = await repository.updateMetadata(
          stale,
          stale.content.copyWith(
            password: 'senkron-parola',
            passwordHistory: [
              PasswordHistoryEntry(password: 'eski', changedAt: syncedAt),
            ],
            favorite: true,
            folder: 'İş',
            trashedAt: syncedAt,
            apps: [app()],
            passkeys: [passkey],
          ),
        );
        expect(synced.content.password, 'senkron-parola');

        // Kullanıcı eski kopya üzerinden yalnızca notu değiştirir.
        now = now.add(const Duration(minutes: 1));
        await repository.update(
          stale,
          stale.content.copyWith(notes: 'kullanici-notu'),
        );

        final read = (await repository.loadAll()).items.single;
        expect(read.content.notes, 'kullanici-notu');
        expect(read.content.password, 'senkron-parola');
        expect(read.content.passwordHistory.single.password, 'eski');
        expect(read.content.favorite, isTrue);
        expect(read.content.folder, 'İş');
        expect(read.content.trashedAt, syncedAt);
        expect(read.content.apps, [app()]);
        expect(read.content.passkeys, [passkey]);
      },
    );

    test(
      'veritabanı bellekten yeniyken parola değişikliğinde geçmiş son halden '
      'türer',
      () async {
        final stale = await repository.add(
          const LoginContent(name: 'Posta', password: 'ilk'),
        );
        now = now.add(const Duration(minutes: 1));
        await repository.update(
          stale,
          stale.content.copyWith(password: 'senkron', notes: 'senkron-not'),
        );

        now = now.add(const Duration(minutes: 1));
        await repository.update(
          stale,
          stale.content.copyWith(password: 'kullanici'),
        );

        final read = (await repository.loadAll()).items.single;
        expect(read.content.password, 'kullanici');
        expect(read.content.notes, 'senkron-not');
        expect(read.content.passwordHistory.map((e) => e.password).toList(), [
          'senkron',
          'ilk',
        ]);
      },
    );

    test(
      'satır yoksa ya da açılamıyorsa update eski davranışını korur',
      () async {
        final item = await repository.add(
          const LoginContent(name: 'A', password: 'eski'),
        );
        await repository.deletePermanently(item);
        now = now.add(const Duration(minutes: 1));

        final restored = await repository.update(
          item,
          item.content.copyWith(password: 'yeni'),
        );
        expect(restored.content.password, 'yeni');
        expect(restored.content.passwordHistory.single.password, 'eski');

        // Satır bozuksa açılamaz; yine verilen kopya üzerinden yazar.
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
        now = now.add(const Duration(minutes: 1));
        final recovered = await repository.update(
          restored,
          restored.content.copyWith(name: 'Kurtarıldı'),
        );
        expect(recovered.content.name, 'Kurtarıldı');
        expect(recovered.content.password, 'yeni');
      },
    );

    // Arka planda eklenen simge, başka cihazda sonradan yapılmış gerçek
    // bir düzenlemeyi senkronda ezmesin: zaman yalnızca 1 ms ilerler.
    test('simge eklemek kaydın zamanını yalnızca 1 ms ilerletir', () async {
      final item = await repository.add(
        LoginContent(name: 'GitHub', password: 'p', apps: [app()]),
      );
      now = now.add(const Duration(days: 3));

      await repository.attachAppIcons(item, {'com.github.android': icon});

      final read = (await repository.loadAll()).items.single;
      expect(read.content.apps.single.icon, icon);
      expect(read.content.password, 'p');
      expect(read.content.passwordHistory, isEmpty);
      expect(
        read.updatedAt,
        item.updatedAt.add(const Duration(milliseconds: 1)),
      );
    });

    // Son inceleme: senkron, başka cihazın parola değişikliğini veritabanına
    // yazdıktan sonra dosyasını yüklerken liste henüz yenilenmemiştir. Arka
    // plandaki simge yazımı bellekteki eski kopyayı yazıp yeni parolayı
    // ezmesin; satır değiştiyse yazmaz (sonraki yüklemede yeniden dener).
    test('satır bu arada değiştiyse simge yazılmıyor', () async {
      final item = await repository.add(
        LoginContent(name: 'GitHub', password: 'eski', apps: [app()]),
      );
      now = now.add(const Duration(days: 1));
      await repository.update(item, item.content.copyWith(password: 'yeni'));

      final written = await repository.attachAppIcons(item, {
        'com.github.android': icon,
      });

      expect(written, isNull);
      final read = (await repository.loadAll()).items.single;
      expect(read.content.password, 'yeni');
      expect(read.content.apps.single.icon, isNull);
    });

    test('favori ve çöp kutusu geçmişe dokunmuyor', () async {
      final item = await repository.add(
        const LoginContent(name: 'A', password: 'eski'),
      );

      await repository.updateMetadata(
        item,
        item.content.copyWith(favorite: true, trashedAt: now),
      );

      final read = (await repository.loadAll()).items.single;
      expect(read.content.favorite, isTrue);
      expect(read.content.isTrashed, isTrue);
      expect(read.content.passwordHistory, isEmpty);
    });

    test('kalıcı silinen kayıt gidiyor', () async {
      final item = await repository.add(const LoginContent(name: 'A'));

      await repository.deletePermanently(item);

      expect((await repository.loadAll()).items, isEmpty);
      expect(await store.allRecords(), isEmpty);
    });

    test('kalıcı silme, deponun saatiyle silme kaydı bırakıyor', () async {
      final item = await repository.add(const LoginContent(name: 'A'));
      now = now.add(const Duration(hours: 3));

      await repository.deletePermanently(item);

      final tombstone = (await store.allTombstones()).single;
      expect(tombstone.id, item.id);
      expect(tombstone.deletedAt, now);
    });

    test('bozuk kayıt listeyi düşürmüyor, dokunulmuyor', () async {
      await repository.add(const LoginContent(name: 'Sağlam'));
      final broken = await repository.add(const LoginContent(name: 'Bozuk'));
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

      expect(loaded.items.single.content.name, 'Sağlam');
      expect(loaded.unreadableCount, 1);
      expect((await store.getRecord(broken.id))!.blob, tampered);
    });

    test('bu sürümün okuyamadığı içerik listeyi düşürmüyor', () async {
      final id = sodium.randombytes.buf(16);
      await store.putRecord(
        StoredRecord(
          id: id,
          type: LoginRepository.recordType,
          blob: session.records.encrypt(
            recordId: id,
            type: LoginRepository.recordType,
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

    test('başka türden kayıtlar karışmıyor', () async {
      final id = sodium.randombytes.buf(16);
      await store.putRecord(
        StoredRecord(
          id: id,
          type: 'otp',
          blob: session.records.encrypt(
            recordId: id,
            type: 'otp',
            plainText: Uint8List.fromList([1]),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final loaded = await repository.loadAll();

      expect(loaded.items, isEmpty);
      expect(loaded.unreadableCount, 0);
    });

    test('süresi dolan çöp kutusu siliniyor, dolmayan kalıyor', () async {
      final old = await repository.updateMetadata(
        await repository.add(const LoginContent(name: 'Eski')),
        const LoginContent(name: 'Eski')
            .copyWith(trashedAt: now.subtract(const Duration(days: 30))),
      );
      final recent = await repository.updateMetadata(
        await repository.add(const LoginContent(name: 'Yeni')),
        const LoginContent(name: 'Yeni')
            .copyWith(trashedAt: now.subtract(const Duration(days: 29))),
      );
      final live = await repository.add(const LoginContent(name: 'Canlı'));
      now = now.add(const Duration(days: 2));

      final kept = await repository.purgeExpiredTrash([old, recent, live]);

      expect(kept.map((item) => item.content.name), ['Canlı']);
      expect(await store.getRecord(old.id), isNull);
      expect(await store.getRecord(live.id), isNotNull);
      // Silme kaydı çöpe atılan sürümün zamanını taşıyor: başka telefonda
      // daha sonra çöpten çıkarılan ya da değişen kayıt ona yeniliyor.
      expect(
        {for (final t in await store.allTombstones()) t.deletedAt},
        {old.updatedAt, recent.updatedAt},
      );
    });

    test('kilitlenince depo anahtara dokunamıyor, çökmüyor', () async {
      session.dispose();

      await expectLater(
        repository.add(const LoginContent(name: 'A')),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('toplu yükleme başlarken kilitlenince VaultLockedException, çökme '
        'yok', () async {
      await _seedLogins(store, session, 200);

      final future = repository.loadAll();
      session.dispose();

      await expectLater(future, throwsA(isA<VaultLockedException>()));
    });

    test(
      'toplu yüklemeden sonra oturumun anahtarı çalışmaya devam ediyor',
      () async {
        await _seedLogins(store, session, 200);

        final loaded = await repository.loadAll();
        expect(loaded.unreadableCount, 4);
        expect(loaded.items, hasLength(196));
        expect(loaded.items.map((item) => item.content.name).toSet(), {
          for (var i = 4; i < 200; i++) 'site-$i',
        });

        final added = await repository.add(
          const LoginContent(name: 'yeni', password: 'yeni-parola'),
        );
        expect(added.content.name, 'yeni');
        final again = await repository.loadAll();
        expect(again.items, hasLength(197));
        expect(again.unreadableCount, 4);
      },
    );
  });

  test('içerik dosyada düz metin olarak durmuyor', () async {
    final directory = Directory.systemTemp.createTempSync('keykey_login_');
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
    final repository = LoginRepository(
      store: fileStore,
      session: session,
      sodium: sodium,
    );

    final item = await repository.add(
      const LoginContent(
        name: secretName,
        username: 'gizli-kullanici',
        password: secretPassword,
        urls: ['https://gizli-adres.example.com'],
        notes: 'gizli-not-metni',
        folder: secretFolder,
      ),
    );
    await repository.update(
      item,
      item.content.copyWith(password: 'gizli-yeni-parola'),
    );
    await fileDatabase.close();

    final raw = file.readAsBytesSync();
    bool contains(String text) {
      final needle = utf8.encode(text);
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
      secretName,
      'gizli-kullanici',
      secretPassword,
      'gizli-yeni-parola',
      'gizli-adres',
      'gizli-not-metni',
      secretFolder,
    ]) {
      expect(contains(text), isFalse, reason: text);
    }
  });

  group('denetleyici', () {
    late ProviderContainer container;
    late VaultSession session;

    Future<LoginsLoaded> loaded() async {
      for (var i = 0; i < 200; i++) {
        final state = container.read(loginsControllerProvider);
        if (state is LoginsLoaded) return state;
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
          loginRepositoryFactoryProvider.overrideWithValue(repositoryFor),
        ],
      );
      addTearDown(container.dispose);
      // Kapanışta denetleyici oturumu siler, createSession'ın temizliği de
      // aynı oturumu siler; iki kez silmek zararsız.
    });

    LoginsController controller() =>
        container.read(loginsControllerProvider.notifier);

    test('depo Error fırlatınca hata durumuna geçiyor, yeniden deneyince '
        'yükleniyor', () async {
      final repository = FakeLoginRepository(
        items: [
          FakeLoginRepository.item(const LoginContent(name: 'Posta'), id: 1),
        ],
      )..loadErrors.add(StateError('isolate öldü'));
      final failing = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          loginRepositoryFactoryProvider.overrideWithValue((_) => repository),
        ],
      );
      addTearDown(failing.dispose);

      expect(failing.read(loginsControllerProvider), isA<LoginsLoading>());
      for (
        var i = 0;
        i < 200 && failing.read(loginsControllerProvider) is! LoginsFailed;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(failing.read(loginsControllerProvider), isA<LoginsFailed>());

      await failing.read(loginsControllerProvider.notifier).retry();

      final state = failing.read(loginsControllerProvider);
      expect(state, isA<LoginsLoaded>());
      expect((state as LoginsLoaded).items.single.content.name, 'Posta');
    });

    // Son inceleme: senkron başka cihazın parola değişikliğini veritabanına
    // yazdı, liste henüz yenilenmedi. Bu arada basılan favori, çöp kutusu ya
    // da klasör eski kopyayı yazıp yeni parolayı ezmesin; değişiklik
    // satırın en son haline uygulanır.
    test('favori, satırın bellekte olmayan en son haline uygulanır', () async {
      await loaded();
      final item = await controller().add(
        const LoginContent(name: 'Posta', password: 'eski'),
      );
      // Listeyi yenilemeden, başka bir yoldan (senkron gibi) yazılır.
      now = now.add(const Duration(minutes: 1));
      await repositoryFor(session)
          .update(item, item.content.copyWith(password: 'yeni'));

      await controller().setFavorite(item, favorite: true);

      final read = (await repositoryFor(session).loadAll()).items.single;
      expect(read.content.password, 'yeni');
      expect(read.content.favorite, isTrue);
      expect(read.content.passwordHistory.single.password, 'eski');
      final shown = (await loaded()).items.single;
      expect(shown.content.password, 'yeni');
      expect(shown.content.favorite, isTrue);
    });

    test('simge kaydın en son haline eklenir', () async {
      await loaded();
      final stale = await controller().add(
        LoginContent(name: 'GitHub', password: 'eski', apps: [app()]),
      );
      await repositoryFor(session)
          .update(stale, stale.content.copyWith(password: 'yeni'));
      await controller().reload();

      await controller().attachAppIcons(stale, {'com.github.android': icon});

      final saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.password, 'yeni');
      expect(saved.content.apps.single.icon, icon);
      final state = await loaded();
      expect(state.items.single.content.apps.single.icon, icon);
    });

    test(
      'simgesi zaten olan ya da bağlı olmayan uygulamaya dokunmaz',
      () async {
        await loaded();
        final item = await controller().add(
          LoginContent(
            name: 'GitHub',
            apps: [app(withIcon: icon)],
          ),
        );
        final other = Uint8List.fromList([...icon, 1]);

        await controller().attachAppIcons(item, {
          'com.github.android': other,
          'com.baska.uygulama': other,
        });

        final saved = (await repositoryFor(session).loadAll()).items.single;
        expect(saved.content.apps.single.icon, icon);
        expect(saved.updatedAt, item.updatedAt);
      },
    );

    test('silinmiş kayda simge eklenmez, kayıt geri gelmez', () async {
      await loaded();
      final item = await controller().add(
        LoginContent(name: 'GitHub', apps: [app()]),
      );
      await repositoryFor(session).deletePermanently(item);
      await controller().reload();

      await controller().attachAppIcons(item, {'com.github.android': icon});

      expect((await repositoryFor(session).loadAll()).items, isEmpty);
      expect((await loaded()).items, isEmpty);
    });

    test('kasa açılınca kayıtlar yükleniyor', () async {
      await repositoryFor(session).add(const LoginContent(name: 'A'));

      final state = await loaded();

      expect(state.items.single.content.name, 'A');
    });

    test('eski kopyayla yapılan yazmalar güncel kaydın üstüne', () async {
      await loaded();
      final stale = await controller().add(
        const LoginContent(name: 'A', password: 'eski'),
      );
      // Arka planda bekleme süresinde doldurma ekranı parolayı güncelledi;
      // dönüşte liste yeniden okundu.
      await repositoryFor(session)
          .update(stale, stale.content.copyWith(password: 'yeni'));
      await controller().reload();

      await controller().moveToFolder(stale, 'İş');
      await controller().setFavorite(stale, favorite: true);
      await controller().moveToTrash(stale, now);

      final saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.password, 'yeni');
      expect(saved.content.passwordHistory.single.password, 'eski');
      expect(saved.content.folder, 'İş');
      expect(saved.content.favorite, isTrue);
      expect(saved.content.isTrashed, isTrue);
    });

    // Form açıkken kayıt başka yerden (senkron) silinmiş olabilir. Kaydet,
    // kaydı diske geri yazar; listede de görünmeli, yoksa "kaydedildi"
    // denen kayıt bir sonraki okumaya dek kaybolmuş gibi durur.
    test('form açıkken silinen kayıt kaydedilince listede görünüyor', () async {
      await loaded();
      final item = await controller().add(const LoginContent(name: 'A'));
      await repositoryFor(session).deletePermanently(item);
      await controller().reload();
      expect((await loaded()).items, isEmpty);

      await controller().saveEdit(
        item,
        item.content.copyWith(password: 'yeni'),
      );

      final state = container.read(loginsControllerProvider) as LoginsLoaded;
      expect(state.items.single.content.password, 'yeni');
      final saved = (await repositoryFor(session).loadAll()).items;
      expect(saved.single.content.password, 'yeni');
    });

    test('yeniden okuma sürerken yapılan değişiklik kaybolmuyor', () async {
      // Senkron bitip liste yeniden okunurken kullanıcı parolayı değiştirdi
      // ve bir kayıt ekledi; okuma eski hali getirse de ikisi de kalmalı.
      await loaded();
      final item = await controller().add(
        const LoginContent(name: 'A', password: 'eski'),
      );
      // Süresi dolan çöp, okumanın içinde bir yazma daha yapar; kullanıcının
      // yazması o arada biter.
      final old = await controller().add(const LoginContent(name: 'Eski'));
      await controller().moveToTrash(old, now);
      now = now.add(const Duration(days: 31));

      final reloading = controller().reload();
      await controller().update(item, item.content.copyWith(password: 'yeni'));
      await controller().add(const LoginContent(name: 'B'));
      await reloading;

      final state = container.read(loginsControllerProvider) as LoginsLoaded;
      final names = state.items.map((i) => i.content.name).toList()..sort();
      expect(names, ['A', 'B']);
      final shown = state.items.firstWhere((i) => i.content.name == 'A');
      expect(shown.content.password, 'yeni');

      // Eski kopya geri yazılmıyor.
      await controller().setFavorite(shown, favorite: true);
      final saved = (await repositoryFor(session).loadAll()).items;
      expect(
        saved.firstWhere((i) => i.content.name == 'A').content.password,
        'yeni',
      );
    });

    test(
      "yeniden okuma bitmeden kaydedilen düzenleme passkey'i silmiyor",
      () async {
        await loaded();
        final item = await controller().add(
          const LoginContent(name: 'A', password: 'p'),
        );
        // Arka plandayken passkey penceresi kayda passkey ekledi.
        final passkey = LoginPasskey(
          credentialId: Uint8List.fromList([1]),
          rpId: 'github.com',
          userHandle: Uint8List.fromList([1]),
          userName: 'furkan',
          userDisplayName: '',
          privateKey: Uint8List.fromList([1]),
          createdAt: now,
        );
        await repositoryFor(session)
            .updateMetadata(item, item.content.copyWith(passkeys: [passkey]));

        // Dönüşte yeniden okuma başladı; bitmeden açık form kaydedildi.
        final reloading = controller().reload();
        final latest = controller().latest(item);
        await controller().update(
          latest,
          latest.content.copyWith(notes: 'not'),
        );
        await reloading;

        final saved = (await repositoryFor(session).loadAll()).items.single;
        expect(saved.content.notes, 'not');
        expect(saved.content.passkeys, hasLength(1));
      },
    );

    test(
      'form kaydı yeniden okumaları bekleyip son hale uygulanıyor',
      () async {
        await loaded();
        final original = await controller().add(
          const LoginContent(name: 'A', password: 'eski'),
        );
        // Arka planda: passkey penceresi passkey ekleyip uygulamayı bağladı,
        // doldurma da yeni parolayı kaydetti.
        final app = LoginApp(
          packageName: 'com.github.android',
          certsSha256: const [
            'abababababababababababababababababababababababababababababababab',
          ],
        );
        final passkey = LoginPasskey(
          credentialId: Uint8List.fromList([1]),
          rpId: 'github.com',
          userHandle: Uint8List.fromList([1]),
          userName: 'furkan',
          userDisplayName: '',
          privateKey: Uint8List.fromList([1]),
          createdAt: now,
        );
        final background = await repositoryFor(session).updateMetadata(
          original,
          original.content.copyWith(passkeys: [passkey], apps: [app]),
        );
        await repositoryFor(session)
            .update(background, background.content.copyWith(password: 'yeni'));

        // Dönüşte iki yeniden okuma üst üste; form ikisi bitmeden kaydedildi.
        final first = controller().reload();
        final second = controller().reload();
        await controller().saveEdit(
          original,
          original.content.copyWith(notes: 'not'),
        );
        await Future.wait([first, second]);

        final saved = (await repositoryFor(session).loadAll()).items.single;
        expect(saved.content.notes, 'not');
        expect(saved.content.password, 'yeni');
        expect(saved.content.passkeys, hasLength(1));
        expect(saved.content.apps, [app]);
      },
    );

    test('senkron alanı değiştirdi + liste eski: saveEdit ve tam içerikli '
        'update (doldurma/bağlama) ikisini de korur', () async {
      await loaded();
      final stale = await controller().add(
        const LoginContent(
          name: 'GitHub',
          username: 'furkan',
          password: 'ilk',
          notes: 'eski-not',
          folder: 'Kişisel',
        ),
      );
      // Senkron veritabanını doğrudan günceller; bellek listesi eski kalır.
      now = now.add(const Duration(minutes: 1));
      final syncedAt = now;
      await repositoryFor(session).updateMetadata(
        stale,
        stale.content.copyWith(
          notes: 'senkron-not',
          favorite: true,
          folder: 'İş',
          trashedAt: syncedAt,
        ),
      );

      // 1) Doldurma/tarayıcı kaydetme yolu: eski kopyayla yalnızca parolayı
      // güncelleme.
      now = now.add(const Duration(minutes: 1));
      await controller().update(
        stale,
        stale.content.copyWith(password: 'doldurma-parolasi'),
      );
      var saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.password, 'doldurma-parolasi');
      expect(saved.content.passwordHistory.single.password, 'ilk');
      expect(saved.content.notes, 'senkron-not');
      expect(saved.content.favorite, isTrue);
      expect(saved.content.folder, 'İş');
      expect(saved.content.trashedAt, syncedAt);

      // 2) Liste yenilendikten sonra bile eski kopyayla uygulama bağlama
      // (_bindApp yolu) gelen değişiklikleri ezmez.
      await controller().reload();
      now = now.add(const Duration(minutes: 1));
      await controller().update(stale, stale.content.copyWith(apps: [app()]));
      saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.apps, [app()]);
      expect(saved.content.password, 'doldurma-parolasi');
      expect(saved.content.notes, 'senkron-not');
      expect(saved.content.favorite, isTrue);
      expect(saved.content.folder, 'İş');
      expect(saved.content.trashedAt, syncedAt);

      // 3) Form açıkken (liste yenilenmeden) saveEdit dokunulmayanları korur.
      now = now.add(const Duration(minutes: 1));
      await repositoryFor(session)
          .update(saved, saved.content.copyWith(username: 'senkron-kullanici'));
      now = now.add(const Duration(minutes: 1));
      await controller().saveEdit(
        saved,
        saved.content.copyWith(name: 'GitHub İş'),
      );
      saved = (await repositoryFor(session).loadAll()).items.single;
      expect(saved.content.name, 'GitHub İş');
      expect(saved.content.username, 'senkron-kullanici');
      expect(saved.content.apps, [app()]);
      expect(saved.content.favorite, isTrue);
      expect(saved.content.folder, 'İş');
      expect(saved.content.trashedAt, syncedAt);
    });

    test('ekleme, düzenleme ve silme durumu güncelliyor', () async {
      await loaded();

      final item = await controller().add(const LoginContent(name: 'A'));
      expect((await loaded()).items.single.content.name, 'A');

      final updated = await controller().update(
        item,
        item.content.copyWith(name: 'B'),
      );
      expect((await loaded()).items.single.content.name, 'B');

      await controller().moveToTrash(updated, now);
      expect((await loaded()).trashed, hasLength(1));

      await controller().restore((await loaded()).trashed.single);
      expect((await loaded()).trashed, isEmpty);

      await controller().deletePermanently((await loaded()).items.single);
      expect((await loaded()).items, isEmpty);
    });

    test('kilit çözülmüş kayıtları o anda siliyor', () async {
      await controller().add(const LoginContent(name: secretName));
      await loaded();
      await controller().add(const LoginContent(name: 'İkinci'));

      LoginsState? last;
      container.listen(
        loginsControllerProvider,
        (_, next) => last = next,
        fireImmediately: true,
      );
      expect(last, isA<LoginsLoaded>());

      container.read(vaultControllerProvider.notifier).lock();

      // Araya await girmeden: arka planda kare çizilmediği için beklenemez.
      expect(last, isA<LoginsLoading>());
    });

    test('dinleyen olmasa da kilit kayıtları siliyor', () async {
      await repositoryFor(session).add(const LoginContent(name: secretName));
      await loaded();
      final notifier = controller();

      container.read(vaultControllerProvider.notifier).lock();

      expect(container.read(loginsControllerProvider), isA<LoginsLoading>());
      expect(
        () => notifier.add(const LoginContent(name: 'A')),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('yükleme sürerken kilitlenince kayıtlar geri gelmiyor', () async {
      await repositoryFor(session).add(const LoginContent(name: secretName));
      container.read(loginsControllerProvider);

      container.read(vaultControllerProvider.notifier).lock();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(container.read(loginsControllerProvider), isA<LoginsLoading>());
    });

    test('kilitten sonra yeniden açınca kayıtlar geliyor', () async {
      await repositoryFor(session).add(const LoginContent(name: 'A'));
      await loaded();

      final vault = container.read(vaultControllerProvider.notifier)..lock();
      await vault.unlockWithPassword(password);

      expect((await loaded()).items.single.content.name, 'A');
    });
  });
}
