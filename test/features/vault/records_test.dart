import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

Uint8List _recordId(int value) {
  final id = Uint8List(16);
  id.buffer.asByteData().setUint32(0, value);
  return id;
}

Future<void> _seedRecords(
  VaultStore store,
  VaultSession session, {
  required String type,
  required int count,
  required Uint8List Function(int index) plainFor,
  int idBase = 0,
}) async {
  final now = DateTime.utc(2026);
  final records = <StoredRecord>[];
  for (var i = 0; i < count; i++) {
    final id = _recordId(idBase + i);
    final plain = i == 3
        ? Uint8List.fromList(utf8.encode('{"version":99}'))
        : plainFor(i);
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
          recordId: _recordId(idBase + 100000 + i),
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
  const secretNumber = '4111111111111111';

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
    now = DateTime.utc(2026, 11, 19, 12);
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

  VaultRecordRepository<CardContent> cardsFor(VaultSession session) =>
      cardRepository(
        store: store,
        session: session,
        sodium: sodium,
        clock: () => now,
      );

  VaultRecordRepository<NoteContent> notesFor(VaultSession session) =>
      noteRepository(
        store: store,
        session: session,
        sodium: sodium,
        clock: () => now,
      );

  group('depo', () {
    late VaultSession session;

    setUp(() async {
      session = await createSession();
    });

    test('eklenen kart yeniden okunuyor, düz metin diske gitmiyor', () async {
      final cards = cardsFor(session);
      final item = await cards.add(
        CardContent(name: 'Maaş', number: secretNumber),
      );

      final loaded = await cards.loadAll();

      expect(loaded.unreadableCount, 0);
      expect(loaded.items.single.id, item.id);
      expect(loaded.items.single.content.number, secretNumber);
      final stored = (await store.getRecord(item.id))!;
      expect(stored.type, 'card');
      expect(
        latin1.decode(stored.blob, allowInvalid: true),
        isNot(contains(secretNumber)),
      );
    });

    test('türler birbirine karışmıyor', () async {
      await cardsFor(session).add(CardContent(name: 'Kart'));
      await notesFor(session).add(NoteContent(name: 'Not'));

      final cards = await cardsFor(session).loadAll();
      final notes = await notesFor(session).loadAll();
      final logins = await LoginRepository(
        store: store,
        session: session,
        sodium: sodium,
      ).loadAll();

      expect(cards.items.single.content.name, 'Kart');
      expect(cards.unreadableCount, 0);
      expect(notes.items.single.content.name, 'Not');
      expect(notes.unreadableCount, 0);
      expect(logins.items, isEmpty);
      expect(logins.unreadableCount, 0);
    });

    test('bozuk kayıt sayılıyor, diğerleri yükleniyor', () async {
      final cards = cardsFor(session);
      await cards.add(CardContent(name: 'Sağlam'));
      final broken = await cards.add(CardContent(name: 'Bozuk'));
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

      final loaded = await cards.loadAll();

      expect(loaded.items.single.content.name, 'Sağlam');
      expect(loaded.unreadableCount, 1);
    });

    test('bu sürümün okuyamadığı içerik sayılıyor', () async {
      final id = sodium.randombytes.buf(16);
      await store.putRecord(
        StoredRecord(
          id: id,
          type: 'note',
          blob: session.records.encrypt(
            recordId: id,
            type: 'note',
            plainText: Uint8List.fromList(utf8.encode('{"version":99}')),
          ),
          createdAt: now,
          updatedAt: now,
        ),
      );

      final loaded = await notesFor(session).loadAll();

      expect(loaded.items, isEmpty);
      expect(loaded.unreadableCount, 1);
    });

    test('güncelleme içeriği ve zamanı değiştiriyor', () async {
      final notes = notesFor(session);
      final item = await notes.add(NoteContent(name: 'A', text: 'bir'));
      now = now.add(const Duration(minutes: 1));

      final updated = await notes.update(
        item,
        item.content.copyWith(text: 'iki'),
      );

      expect(updated.updatedAt, now);
      expect(updated.createdAt, item.createdAt);
      expect((await notes.loadAll()).items.single.content.text, 'iki');
    });

    test('kart: veritabanı bellekten yeniyken update dokunulmayan alanları '
        'ezmez', () async {
      final cards = cardsFor(session);
      final stale = await cards.add(
        CardContent(name: 'Maaş', pin: '1111', notes: 'ilk', folder: 'Banka'),
      );
      // Senkron başka cihazın değişikliğini veritabanına yazar.
      now = now.add(const Duration(minutes: 1));
      final syncedAt = now;
      await cards.update(
        stale,
        stale.content.copyWith(
          pin: '2222',
          favorite: true,
          folder: 'İş',
          trashedAt: syncedAt,
        ),
      );

      now = now.add(const Duration(minutes: 1));
      await cards.update(
        stale,
        stale.content.copyWith(name: 'Kredi', notes: 'kullanıcı'),
      );

      final read = (await cards.loadAll()).items.single.content;
      expect(read.name, 'Kredi');
      expect(read.notes, 'kullanıcı');
      expect(read.pin, '2222');
      expect(read.favorite, isTrue);
      expect(read.folder, 'İş');
      expect(read.trashedAt, syncedAt);
    });

    test(
      'not: veritabanı bellekten yeniyken update dokunulmayan alanları ezmez',
      () async {
        final notes = notesFor(session);
        final stale = await notes.add(
          NoteContent(name: 'Ev', text: 'ilk', folder: 'Kişisel'),
        );
        now = now.add(const Duration(minutes: 1));
        final syncedAt = now;
        await notes.update(
          stale,
          stale.content.copyWith(
            text: 'senkron-metin',
            favorite: true,
            folder: 'İş',
            trashedAt: syncedAt,
          ),
        );

        now = now.add(const Duration(minutes: 1));
        await notes.update(stale, stale.content.copyWith(name: 'Yazlık'));

        final read = (await notes.loadAll()).items.single.content;
        expect(read.name, 'Yazlık');
        expect(read.text, 'senkron-metin');
        expect(read.favorite, isTrue);
        expect(read.folder, 'İş');
        expect(read.trashedAt, syncedAt);
      },
    );

    test(
      'satır yoksa ya da açılamıyorsa update eski davranışını korur',
      () async {
        final cards = cardsFor(session);
        final item = await cards.add(CardContent(name: 'A', pin: '1111'));
        await cards.deletePermanently(item);

        final restored = await cards.update(
          item,
          item.content.copyWith(pin: '2222'),
        );
        expect(restored.content.pin, '2222');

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

        final recovered = await cards.update(
          restored,
          restored.content.copyWith(name: 'Kurtarıldı'),
        );
        expect(recovered.content.name, 'Kurtarıldı');
        expect(recovered.content.pin, '2222');
      },
    );

    test('süresi dolan çöp kutusu siliniyor, dolmayan kalıyor', () async {
      final cards = cardsFor(session);
      final old = await cards.add(
        CardContent(
          name: 'Eski',
          trashedAt: now.subtract(const Duration(days: 31)),
        ),
      );
      final recent = await cards.add(
        CardContent(
          name: 'Yeni',
          trashedAt: now.subtract(const Duration(days: 29)),
        ),
      );

      now = now.add(const Duration(hours: 1));

      final kept = await cards.purgeExpiredTrash([old, recent]);

      expect(kept.single.content.name, 'Yeni');
      expect(await store.getRecord(old.id), isNull);
      // Silme kaydı çöpe atılan sürümün zamanını taşıyor.
      expect((await store.allTombstones()).single.deletedAt, old.updatedAt);
    });

    test('toplu yükleme başlarken kilitlenince VaultLockedException, çökme '
        'yok', () async {
      await _seedRecords(
        store,
        session,
        type: VaultRecordRepository.cardType,
        count: 200,
        plainFor: (i) => CardContent(
          name: 'kart-$i',
          number: '4111111111111111',
        ).toJsonBytes(),
      );

      final future = cardsFor(session).loadAll();
      session.dispose();

      await expectLater(future, throwsA(isA<VaultLockedException>()));
    });

    test('toplu yüklemeden sonra kart ve not anahtarları çalışmaya devam '
        'ediyor', () async {
      await _seedRecords(
        store,
        session,
        type: VaultRecordRepository.cardType,
        count: 200,
        plainFor: (i) => CardContent(
          name: 'kart-$i',
          number: '4111111111111111',
        ).toJsonBytes(),
      );
      await _seedRecords(
        store,
        session,
        type: VaultRecordRepository.noteType,
        count: 200,
        idBase: 1000000,
        plainFor: (i) =>
            NoteContent(name: 'not-$i', text: 'metin-$i').toJsonBytes(),
      );

      final cards = await cardsFor(session).loadAll();
      expect(cards.unreadableCount, 4);
      expect(cards.items, hasLength(196));
      expect(cards.items.map((item) => item.content.name).toSet(), {
        for (var i = 4; i < 200; i++) 'kart-$i',
      });
      final notes = await notesFor(session).loadAll();
      expect(notes.unreadableCount, 4);
      expect(notes.items, hasLength(196));
      expect(notes.items.map((item) => item.content.name).toSet(), {
        for (var i = 4; i < 200; i++) 'not-$i',
      });

      final addedCard = await cardsFor(session)
          .add(CardContent(name: 'yeni-kart'));
      expect(addedCard.content.name, 'yeni-kart');
      final addedNote = await notesFor(session)
          .add(NoteContent(name: 'yeni-not'));
      expect(addedNote.content.name, 'yeni-not');
      expect((await cardsFor(session).loadAll()).items, hasLength(197));
      expect((await notesFor(session).loadAll()).items, hasLength(197));
    });
  });

  group('denetleyici', () {
    late ProviderContainer container;
    late VaultSession session;

    Future<RecordsLoaded<CardContent>> loaded() async {
      for (var i = 0; i < 200; i++) {
        final state = container.read(cardsControllerProvider);
        if (state is RecordsLoaded<CardContent>) return state;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('Kartlar yüklenmedi');
    }

    setUp(() async {
      session = await createSession();
      container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          cardRepositoryFactoryProvider.overrideWithValue(cardsFor),
          noteRepositoryFactoryProvider.overrideWithValue(notesFor),
        ],
      );
      addTearDown(container.dispose);
    });

    RecordsController<CardContent> controller() =>
        container.read(cardsControllerProvider.notifier);

    test('depo Error fırlatınca hata durumuna geçiyor, yeniden deneyince '
        'yükleniyor', () async {
      final repository = FakeRecordRepository<CardContent>(
        items: [
          FakeRecordRepository.item<CardContent>(CardContent(name: 'A'), id: 1),
        ],
      )..loadErrors.add(StateError('isolate öldü'));
      final failing = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          cardRepositoryFactoryProvider.overrideWithValue((_) => repository),
          noteRepositoryFactoryProvider.overrideWithValue(notesFor),
        ],
      );
      addTearDown(failing.dispose);

      expect(
        failing.read(cardsControllerProvider),
        isA<RecordsLoading<CardContent>>(),
      );
      for (
        var i = 0;
        i < 200 &&
            failing.read(cardsControllerProvider)
                is! RecordsFailed<CardContent>;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      expect(
        failing.read(cardsControllerProvider),
        isA<RecordsFailed<CardContent>>(),
      );

      await failing.read(cardsControllerProvider.notifier).retry();

      final state = failing.read(cardsControllerProvider);
      expect(state, isA<RecordsLoaded<CardContent>>());
      expect(
        (state as RecordsLoaded<CardContent>).items.single.content.name,
        'A',
      );
    });

    test('ekleme, çöp, geri alma ve silme durumu güncelliyor', () async {
      await loaded();

      final item = await controller().add(CardContent(name: 'A'));
      expect((await loaded()).items.single.content.name, 'A');

      await controller().setFavorite(item, favorite: true);
      expect((await loaded()).items.single.content.favorite, isTrue);

      await controller().moveToTrash((await loaded()).items.single, now);
      expect((await loaded()).trashed, hasLength(1));

      await controller().restoreById(item.id);
      expect((await loaded()).trashed, isEmpty);

      await controller().deletePermanently((await loaded()).items.single);
      expect((await loaded()).items, isEmpty);
    });

    // Son inceleme: senkron başka cihazın düzenlemesini yazdı, liste henüz
    // yenilenmedi. Favori eski kopyayı yazıp onu ezmesin; notta geçmiş
    // olmadığı için ezilen içerik tamamen kaybolurdu.
    test('favori, satırın bellekte olmayan en son haline uygulanır', () async {
      await loaded();
      final item = await controller().add(CardContent(name: 'A', pin: '1111'));
      await cardsFor(session).update(item, item.content.copyWith(pin: '2222'));

      await controller().setFavorite(item, favorite: true);

      final read = (await cardsFor(session).loadAll()).items.single;
      expect(read.content.pin, '2222');
      expect(read.content.favorite, isTrue);
      expect((await loaded()).items.single.content.pin, '2222');
    });

    test('saveEdit veritabanındaki son satıra tek işlemde uygulanır '
        '(kart ve not)', () async {
      await loaded();
      final card = await controller().add(
        CardContent(name: 'Maaş', pin: '1111', folder: 'Banka'),
      );
      // Senkron veritabanını doğrudan değiştirir; liste eski kalır.
      final trashedAt = now;
      await cardsFor(session).update(
        card,
        card.content.copyWith(
          pin: '9999',
          favorite: true,
          folder: 'İş',
          trashedAt: trashedAt,
        ),
      );

      // Formun _collect'i gibi: favorite=false, trashedAt=null ama adı değişti.
      await controller().saveEdit(
        card,
        CardContent(name: 'Kredi', pin: '1111', folder: 'Banka'),
      );

      final savedCard = (await cardsFor(session).loadAll()).items.single;
      expect(savedCard.content.name, 'Kredi');
      expect(savedCard.content.pin, '9999');
      expect(savedCard.content.favorite, isTrue);
      expect(savedCard.content.folder, 'İş');
      expect(savedCard.content.trashedAt, trashedAt);

      final notesController = container.read(notesControllerProvider.notifier);
      for (var i = 0; i < 200; i++) {
        if (container.read(notesControllerProvider)
            is RecordsLoaded<NoteContent>) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      final note = await notesController.add(
        NoteContent(name: 'Ev', text: 'ilk', folder: 'Ev'),
      );
      await notesFor(session).update(
        note,
        note.content.copyWith(
          text: 'senkron-not',
          favorite: true,
          folder: 'Tatil',
          trashedAt: trashedAt,
        ),
      );

      await notesController.saveEdit(
        note,
        NoteContent(name: 'Yazlık', text: 'ilk', folder: 'Ev'),
      );

      final savedNote = (await notesFor(session).loadAll()).items.single;
      expect(savedNote.content.name, 'Yazlık');
      expect(savedNote.content.text, 'senkron-not');
      expect(savedNote.content.favorite, isTrue);
      expect(savedNote.content.folder, 'Tatil');
      expect(savedNote.content.trashedAt, trashedAt);
    });

    test('senkron yeniden kurarken yapılan değişiklik kaybolmuyor', () async {
      await loaded();
      final item = await controller().add(CardContent(name: 'A', pin: '1111'));
      // Süresi dolan çöp, okumanın içinde bir yazma daha yapar.
      final old = await controller().add(CardContent(name: 'Eski'));
      await controller().moveToTrash(old, now);
      now = now.add(const Duration(days: 31));

      // Senkron öteki telefonun değişikliğini getirince denetleyiciyi yeniden
      // kurar; kullanıcının kaydı tam o sırada biter.
      container.invalidate(cardsControllerProvider);
      await controller().update(item, item.content.copyWith(pin: '2222'));

      final shown = (await loaded()).items.single;
      expect(shown.content.pin, '2222');
    });

    test('addAll hepsini ekliyor', () async {
      await loaded();

      await controller().addAll([
        CardContent(name: 'A'),
        CardContent(name: 'B'),
      ]);

      expect((await loaded()).items, hasLength(2));
    });

    test('findRecord onaltılık kimlikle buluyor', () async {
      await loaded();
      final item = await controller().add(CardContent(name: 'A'));

      final state = container.read(cardsControllerProvider);

      expect(findRecord(state, loginIdHex(item.id))?.content.name, 'A');
      expect(findRecord(state, 'ff' * 16), isNull);
    });

    test('kilit çözülmüş kartları o anda siliyor', () async {
      await controller().add(CardContent(name: 'A', number: secretNumber));
      await loaded();

      container.read(vaultControllerProvider.notifier).lock();

      expect(
        container.read(cardsControllerProvider),
        isA<RecordsLoading<CardContent>>(),
      );
      expect(
        () => controller().add(CardContent(name: 'B')),
        throwsA(isA<VaultLockedException>()),
      );
    });

    test('yükleme sürerken kilitlenince kartlar geri gelmiyor', () async {
      await cardsFor(session).add(CardContent(name: 'A'));
      container.read(cardsControllerProvider);

      container.read(vaultControllerProvider.notifier).lock();
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(
        container.read(cardsControllerProvider),
        isA<RecordsLoading<CardContent>>(),
      );
    });

    test('notlar ayrı denetleyicide', () async {
      await notesFor(session).add(NoteContent(name: 'Not'));

      for (var i = 0; i < 200; i++) {
        if (container.read(notesControllerProvider)
            is RecordsLoaded<NoteContent>) {
          break;
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }

      final state = container.read(notesControllerProvider);
      expect(state, isA<RecordsLoaded<NoteContent>>());
      expect(
        (state as RecordsLoaded<NoteContent>).items.single.content.name,
        'Not',
      );
    });
  });
}
