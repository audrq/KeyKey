import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_empty_state.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/app/ui/kk_tile.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/presentation/favorites_screen.dart';
import 'package:keykey/features/vault/presentation/folder_screen.dart';
import 'package:keykey/features/vault/presentation/kasa_screen.dart';
import 'package:keykey/features/vault/presentation/login_edit_screen.dart';
import 'package:keykey/features/vault/presentation/trash_screen.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/features/vault/presentation/vault_screen.dart';
import 'package:keykey/features/vault/presentation/vault_search_results.dart';
import 'package:keykey/features/vault/presentation/wallet_card.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// Kasa sekmesinin özeti (tasarım belgesi, "Kasa").
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;

  setUpAll(() async => sodium = await SodiumSumoInit.init());
  setUp(() => service = FakeVaultService(sodium));

  LoginItem login(
    int id,
    String name, {
    bool favorite = false,
    String? folder,
    bool trashed = false,
  }) => FakeLoginRepository.item(
    LoginContent(
      name: name,
      username: '$name@keykey',
      password: 'parola-$id',
      favorite: favorite,
      folder: folder,
      trashedAt: trashed ? DateTime.utc(2026, 12) : null,
    ),
    id: id,
  );

  Future<void> pumpKasa(
    WidgetTester tester, {
    List<LoginItem> logins = const [],
    List<CardContent> cards = const [],
    List<NoteContent> notes = const [],
    int unreadable = 0,
  }) async {
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      location: AppRoutes.vault,
      logins: FakeLoginRepository(
        items: [...logins],
        unreadableCount: unreadable,
      ),
      cards: FakeRecordRepository<CardContent>(
        items: [
          for (final (i, card) in cards.indexed)
            FakeRecordRepository.item(card, id: 100 + i),
        ],
      ),
      notes: FakeRecordRepository<NoteContent>(
        items: [
          for (final (i, note) in notes.indexed)
            FakeRecordRepository.item(note, id: 150 + i),
        ],
      ),
    );
  }

  Finder inKasa(Finder finder) =>
      find.descendant(of: find.byType(KasaScreen), matching: finder);

  Future<void> tapInKasa(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(inKasa(finder).first);
    await tester.pumpAndSettle();
    await tester.tap(inKasa(finder).first);
    await tester.pumpAndSettle();
  }

  testWidgets('kaydı olmayan türün bölümü görünmez', (tester) async {
    await pumpKasa(tester, logins: [login(1, 'Posta'), login(2, 'Banka')]);
    expect(inKasa(find.text('Parolalar')), findsOneWidget);
    expect(inKasa(find.text('2')), findsOneWidget);
    for (final hidden in [
      'Kartlar',
      'Notlar',
      'Favoriler',
      'Klasörler',
      'Çöp kutusu',
    ]) {
      expect(inKasa(find.text(hidden)), findsNothing, reason: hidden);
    }
  });

  testWidgets('boş kasada ilk kaydı ekleme durumu, Parola ekle formu açar', (
    tester,
  ) async {
    await pumpKasa(tester);
    expect(inKasa(find.byType(KkEmptyState)), findsOneWidget);
    expect(inKasa(find.text('İlk kaydını ekle')), findsOneWidget);
    await tester.tap(inKasa(find.text('Parola ekle')));
    await tester.pumpAndSettle();
    expect(find.byType(LoginEditScreen), findsOneWidget);
  });

  testWidgets('en çok 10 favori karosu; 11. favoride › favoriler ekranı', (
    tester,
  ) async {
    await pumpKasa(
      tester,
      logins: [
        for (var i = 1; i <= 11; i++) login(i, 'Site $i', favorite: true),
      ],
    );
    expect(inKasa(find.byType(KkTile)), findsNWidgets(10));
    await tapInKasa(tester, find.text('Favoriler'));
    expect(find.byType(FavoritesScreen), findsOneWidget);
    expect(find.text('Site 11'), findsOneWidget);
  });

  testWidgets('10 favoride başlık dokunulmaz', (tester) async {
    await pumpKasa(
      tester,
      logins: [
        for (var i = 1; i <= 10; i++) login(i, 'Site $i', favorite: true),
      ],
    );
    expect(inKasa(find.byType(KkTile)), findsNWidgets(10));
    await tester.tap(inKasa(find.text('Favoriler')));
    await tester.pumpAndSettle();
    expect(find.byType(FavoritesScreen), findsNothing);
  });

  testWidgets('parolalarda ilk 5 satır; başlık tam listeyi açar', (
    tester,
  ) async {
    await pumpKasa(
      tester,
      logins: [for (var i = 1; i <= 7; i++) login(i, 'Site $i')],
    );
    expect(inKasa(find.byType(LoginTile)), findsNWidgets(5));
    expect(inKasa(find.text('Site 6')), findsNothing);
    await tapInKasa(tester, find.text('Parolalar'));
    expect(find.byType(VaultScreen), findsOneWidget);
  });

  testWidgets('kartlar yatay kart yüzleri, notlarda ilk 3 satır', (
    tester,
  ) async {
    await pumpKasa(
      tester,
      cards: [
        CardContent(name: 'Maaş kartı', number: '4111111111111111'),
        CardContent(name: 'Market kartı', number: '5555555555554444'),
      ],
      notes: [for (var i = 1; i <= 4; i++) NoteContent(name: 'Not $i')],
    );
    expect(inKasa(find.byType(WalletCard)), findsNWidgets(2));
    expect(inKasa(find.text('•••• 1111')), findsOneWidget);
    await tester.ensureVisible(inKasa(find.text('Notlar')));
    await tester.pumpAndSettle();
    expect(inKasa(find.byType(NoteTile)), findsNWidgets(3));
    await tapInKasa(tester, find.byType(WalletCard));
    expect(find.text('Maaş kartı'), findsWidgets);
    expect(find.byType(KasaScreen).hitTestable(), findsNothing);
  });

  testWidgets(
    'arama bölümlerin yerine gruplu sonuç gösterir, boşalınca döner',
    (tester) async {
      await pumpKasa(
        tester,
        logins: [login(1, 'Posta', favorite: true), login(2, 'Banka')],
        notes: [NoteContent(name: 'Posta kutusu şifresi')],
      );
      expect(inKasa(find.text('3 kayıtta ara')), findsOneWidget);
      await tester.enterText(inKasa(find.byType(TextField)), 'posta');
      await tester.pumpAndSettle();
      expect(inKasa(find.byType(VaultSearchResults)), findsOneWidget);
      expect(inKasa(find.byType(KkTile)), findsNothing);
      expect(inKasa(find.text('Banka')), findsNothing);
      expect(inKasa(find.text('Parolalar')), findsOneWidget);
      expect(inKasa(find.text('Notlar')), findsOneWidget);

      await tester.enterText(inKasa(find.byType(TextField)), '');
      await tester.pumpAndSettle();
      expect(inKasa(find.byType(VaultSearchResults)), findsNothing);
      expect(inKasa(find.byType(KkTile)), findsOneWidget);
    },
  );

  testWidgets('arama alanı yazarken ve temizlerken aynı durumda kalıyor', (
    tester,
  ) async {
    await pumpKasa(tester, logins: [login(1, 'Posta')]);
    final editable = inKasa(find.byType(EditableText));
    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      ),
    );
    final editableBefore = tester.state<EditableTextState>(editable);
    final scrollBefore = tester.state<ScrollableState>(scrollable);
    await tester.tap(editable);
    await tester.pumpAndSettle();
    await tester.enterText(editable, 'p');
    await tester.pumpAndSettle();
    expect(
      identical(tester.state<EditableTextState>(editable), editableBefore),
      isTrue,
    );
    expect(
      identical(tester.state<ScrollableState>(scrollable), scrollBefore),
      isTrue,
    );
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);

    await tester.enterText(editable, '');
    await tester.pumpAndSettle();
    expect(
      identical(tester.state<EditableTextState>(editable), editableBefore),
      isTrue,
    );
    expect(
      identical(tester.state<ScrollableState>(scrollable), scrollBefore),
      isTrue,
    );
    expect(tester.widget<EditableText>(editable).focusNode.hasFocus, isTrue);
  });

  testWidgets('klasör satırı sayısıyla, klasör ekranını açar', (tester) async {
    await pumpKasa(
      tester,
      logins: [
        login(1, 'Posta', folder: 'İş'),
        login(2, 'Banka'),
      ],
      cards: [
        CardContent(
          name: 'Şirket kartı',
          number: '4111111111111111',
          folder: 'İş',
        ),
      ],
    );
    await tester.ensureVisible(inKasa(find.text('Klasörler')));
    await tester.pumpAndSettle();
    expect(inKasa(find.text('2 kayıt')), findsOneWidget);
    await tapInKasa(tester, find.text('İş'));
    expect(find.byType(FolderScreen), findsOneWidget);
    final folder = find.byType(FolderScreen);
    expect(
      find.descendant(of: folder, matching: find.text('Posta')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: folder, matching: find.text('Şirket kartı')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: folder, matching: find.text('Banka')),
      findsNothing,
    );
  });

  testWidgets('çöp kutusunda türün satırı sayısıyla, o türün çöpünü açar', (
    tester,
  ) async {
    await pumpKasa(
      tester,
      logins: [
        login(1, 'Posta'),
        for (var i = 2; i <= 4; i++) login(i, 'Eski $i', trashed: true),
      ],
    );
    await tester.ensureVisible(inKasa(find.text('Silinen parolalar')));
    await tester.pumpAndSettle();
    expect(inKasa(find.text('3')), findsOneWidget);
    expect(inKasa(find.text('Silinen kartlar')), findsNothing);
    await tapInKasa(tester, find.text('Silinen parolalar'));
    expect(find.byType(TrashScreen), findsOneWidget);
  });

  testWidgets('okunamayan kayıtta kötü durum kartı', (tester) async {
    await pumpKasa(tester, logins: [login(1, 'Posta')], unreadable: 2);
    expect(
      find.descendant(
        of: inKasa(find.byType(KkStatusCard)),
        matching: find.textContaining('2 kayıt okunamadı'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('çöpe giden kayıt favorilerden ve klasörden hemen düşer', (
    tester,
  ) async {
    final posta = login(1, 'Posta', favorite: true, folder: 'İş');
    await pumpKasa(
      tester,
      logins: [
        posta,
        login(2, 'Banka', folder: 'İş'),
      ],
    );
    expect(inKasa(find.byType(KkTile)), findsOneWidget);
    await tapInKasa(tester, find.text('İş'));
    final folder = find.byType(FolderScreen);
    expect(find.descendant(of: folder, matching: find.text('Posta')), findsOne);

    final container = ProviderScope.containerOf(tester.element(folder));
    await container
        .read(loginsControllerProvider.notifier)
        .moveToTrash(posta, DateTime.utc(2026, 12, 5));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: folder, matching: find.text('Posta')),
      findsNothing,
    );
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(inKasa(find.byType(KkTile)), findsNothing);
    expect(inKasa(find.text('Favoriler')), findsNothing);
  });
}
