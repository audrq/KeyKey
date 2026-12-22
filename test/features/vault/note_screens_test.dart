import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/features/vault/presentation/note_detail_screen.dart';
import 'package:keykey/features/vault/presentation/note_edit_screen.dart';
import 'package:keykey/features/vault/presentation/utf8_length_formatter.dart';
import 'package:keykey/features/vault/presentation/vault_screen.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeRecordRepository<NoteContent> notes;
  late RecordingClipboard clipboard;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    clipboard = RecordingClipboard();
    notes = FakeRecordRepository<NoteContent>(
      items: [
        FakeRecordRepository.item(
          NoteContent(name: 'Ev Wi-Fi', text: 'ağ: Ev\nparola: kirmizi-kapi'),
          id: 1,
        ),
      ],
    );
  });

  Future<void> pumpApp(WidgetTester tester) => pumpKeyKey(
    tester,
    status: VaultOpen(service.newSession()),
    service: service,
    notes: notes,
    clipboard: clipboard,
  );

  Future<void> go(WidgetTester tester, String location) async {
    unawaited(
      GoRouter.of(tester.element(find.byType(VaultScreen))).push(location),
    );
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextField, label);

  group('Utf8LengthLimitingFormatter', () {
    const formatter = Utf8LengthLimitingFormatter(NoteContent.maxTextBytes);
    const old = TextEditingValue(text: 'a');

    test('sınırı aşan değişiklik reddedilir', () {
      final next = TextEditingValue(text: 'ğ' * 33000);
      expect(formatter.formatEditUpdate(old, next), old);
    });

    test('sınır içindeki değişiklik geçer', () {
      final next = TextEditingValue(text: 'ğ' * 32000);
      expect(formatter.formatEditUpdate(old, next), next);
    });
  });

  testWidgets('ayrıntıda metin görünür, bütünü hassas panoya kopyalanır', (
    tester,
  ) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItem(loginIdHex(notes.items.first.id)));

    expect(find.byType(NoteDetailScreen), findsOneWidget);
    expect(find.text('ağ: Ev\nparola: kirmizi-kapi'), findsOneWidget);

    await tester.tap(find.text('Notu kopyala'));
    await tester.pump();

    expect(clipboard.copied, ['ağ: Ev\nparola: kirmizi-kapi']);
  });

  testWidgets('yeni not kaydedilir', (tester) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteNew);
    expect(find.byType(NoteEditScreen), findsOneWidget);

    await tester.enterText(field('Ad'), 'Kapı');
    await tester.enterText(field('Metin'), 'kod 4821');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(notes.items.last.content.name, 'Kapı');
    expect(notes.items.last.content.text, 'kod 4821');
    expect(find.byType(NoteEditScreen), findsNothing);
  });

  testWidgets('sınırı aşan metin kutuya girmez', (tester) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteNew);

    await tester.enterText(field('Metin'), 'ğ' * 33000);
    await tester.pump();

    expect(tester.widget<TextField>(field('Metin')).controller!.text, isEmpty);
    // Sessizce reddedilmez: kullanıcı neden girmediğini görür.
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text('Not en çok 64 KiB olabilir. Fazlası eklenmedi.'),
      findsOneWidget,
    );
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('kaydedilmemiş değişiklikle çıkarken onay ister', (tester) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteNew);

    await tester.enterText(field('Metin'), 'yarım');
    await tester.pump();
    await tester.state<NavigatorState>(find.byType(Navigator).last).maybePop();
    await tester.pumpAndSettle();

    expect(find.text('Değişiklikler silinsin mi?'), findsOneWidget);
  });

  testWidgets('var olan not düzenlenir', (tester) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItemEdit(loginIdHex(notes.items.first.id)));

    await tester.enterText(field('Metin'), 'yeni metin');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(notes.items.first.content.text, 'yeni metin');
    expect(notes.items.first.content.name, 'Ev Wi-Fi');
  });

  testWidgets('form açıkken gelen değişiklik kaydetmede ezilmiyor', (
    tester,
  ) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItemEdit(loginIdHex(notes.items.first.id)));
    final controller = ProviderScope.containerOf(
      tester.element(find.byType(NoteEditScreen)),
    ).read(notesControllerProvider.notifier);
    final item = notes.items.first;
    await controller.update(
      item,
      item.content.copyWith(name: 'Yazlık Wi-Fi', favorite: true),
    );

    await tester.enterText(field('Metin'), 'yeni metin');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    final saved = notes.items.first.content;
    expect(saved.text, 'yeni metin');
    expect(saved.name, 'Yazlık Wi-Fi');
    expect(saved.favorite, isTrue);
  });

  testWidgets('kayıt sürerken kilitlenirse hata çıkmıyor', (tester) async {
    final gate = notes.writeGate = Completer<void>();
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItemEdit(loginIdHex(notes.items.first.id)));
    await tester.enterText(field('Metin'), 'yeni metin');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pump();
    ProviderScope.containerOf(tester.element(find.byType(NoteEditScreen)))
        .read(vaultControllerProvider.notifier)
        .lock();
    await tester.pumpAndSettle();

    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('klasör adı harf farkıyla var olana bağlanıyor', (tester) async {
    notes.items.add(
      FakeRecordRepository.item(
        NoteContent(name: 'Diğer', text: 'x', folder: 'İş'),
        id: 2,
      ),
    );
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItemEdit(loginIdHex(notes.items.first.id)));
    await tester.ensureVisible(field('Klasör'));
    await tester.enterText(field('Klasör'), 'iş');
    await tester.pump();
    await tester.tap(find.text('Kaydet'));
    await tester.pumpAndSettle();

    expect(notes.items.first.content.folder, 'İş');
  });

  testWidgets('menüden çöp kutusuna taşınır', (tester) async {
    await pumpApp(tester);
    await go(tester, AppRoutes.noteItem(loginIdHex(notes.items.first.id)));

    await tester.tap(find.byTooltip('Diğer işlemler'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çöp kutusuna taşı'));
    await tester.pumpAndSettle();

    expect(notes.items.first.content.isTrashed, isTrue);
  });

  testWidgets(
    'gerçek veritabanında liste eskiyken form kaydı senkron değişikliğini '
    'ezmiyor',
    (tester) async {
      final database = VaultDatabase(NativeDatabase.memory());
      addTearDown(database.close);
      final store = VaultStore(database);
      final session = service.newSession();
      final clock = DateTime.utc(2026, 11, 20, 12);
      final repo = noteRepository(
        store: store,
        session: session,
        sodium: sodium,
        clock: () => clock,
      );
      final item = await repo.add(
        NoteContent(name: 'Ev Wi-Fi', text: 'eski', folder: 'Ev'),
      );
      await pumpKeyKey(
        tester,
        status: VaultOpen(session),
        service: service,
        notes: repo,
        clipboard: clipboard,
      );
      await go(tester, AppRoutes.noteItemEdit(loginIdHex(item.id)));

      // Senkron doğrudan veritabanını günceller; denetleyici listesi eski.
      final trashedAt = DateTime.utc(2026, 11, 20);
      await repo.update(
        item,
        item.content.copyWith(
          name: 'Yazlık Wi-Fi',
          favorite: true,
          folder: 'Tatil',
          trashedAt: trashedAt,
        ),
      );

      await tester.enterText(field('Metin'), 'yeni metin');
      await tester.pump();
      await tester.tap(find.text('Kaydet'));
      await tester.pumpAndSettle();

      final saved = (await repo.loadAll()).items.single.content;
      expect(saved.text, 'yeni metin');
      expect(saved.name, 'Yazlık Wi-Fi');
      expect(saved.favorite, isTrue);
      expect(saved.folder, 'Tatil');
      expect(saved.trashedAt, trashedAt);
    },
  );
}
