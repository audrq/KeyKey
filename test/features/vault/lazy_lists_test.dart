import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/features/home/presentation/home_screen.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/presentation/favorites_screen.dart';
import 'package:keykey/features/vault/presentation/folder_screen.dart';
import 'package:keykey/features/vault/presentation/kasa_screen.dart';
import 'package:keykey/features/vault/presentation/password_report_screen.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/features/vault/presentation/vault_search_results.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// Kayıt yüzeyleri 2000 kayıtta yalnızca görünen satırları kurar.
void main() {
  const recordCount = 2000;
  late SodiumSumo sodium;
  late FakeVaultService service;

  setUpAll(() async => sodium = await SodiumSumoInit.init());
  setUp(() => service = FakeVaultService(sodium));

  LoginItem login(
    int index, {
    String? folder,
    bool favorite = false,
    String? password,
  }) => LoginItem(
    id: Uint8List(16)
      ..[0] = index ~/ 256
      ..[1] = index % 256
      ..[15] = 1,
    content: LoginContent(
      name: 'Kayıt $index',
      username: 'kullanici$index@example.com',
      password: password ?? 'parola-$index',
      folder: folder,
      favorite: favorite,
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  Future<void> pumpVault(
    WidgetTester tester, {
    required List<LoginItem> items,
    String location = AppRoutes.vault,
  }) => pumpKeyKey(
    tester,
    status: VaultOpen(service.newSession()),
    service: service,
    location: location,
    logins: FakeLoginRepository(items: items),
  );

  int countOf(WidgetTester tester, Finder finder) =>
      tester.widgetList(finder).length;

  testWidgets('arama sonuçları 2000 kayıtta yalnızca görünen satırları kurar', (
    tester,
  ) async {
    final items = [for (var i = 0; i < recordCount; i++) login(i)];
    await pumpVault(tester, items: items);
    await tester.enterText(
      find.descendant(
        of: find.byType(KasaScreen),
        matching: find.byType(TextField),
      ),
      'kayıt',
    );
    await tester.pumpAndSettle();

    final rows = find.descendant(
      of: find.byType(VaultSearchResults),
      matching: find.byType(LoginTile),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('ana sayfa araması 2000 kayıtta yalnızca görünen satırları '
      'kurar', (tester) async {
    final items = [for (var i = 0; i < recordCount; i++) login(i)];
    await pumpVault(tester, items: items, location: AppRoutes.home);
    await tester.enterText(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(TextField),
      ),
      'kayıt',
    );
    await tester.pumpAndSettle();

    final rows = find.descendant(
      of: find.byType(HomeScreen),
      matching: find.byType(LoginTile),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('ana sayfa aramasında kaydırma sonuçları yeniden kurmuyor', (
    tester,
  ) async {
    final items = [for (var i = 0; i < recordCount; i++) login(i)];
    await pumpVault(tester, items: items, location: AppRoutes.home);
    await tester.enterText(
      find.descendant(
        of: find.byType(HomeScreen),
        matching: find.byType(TextField),
      ),
      'kayıt',
    );
    await tester.pumpAndSettle();
    expect(find.byType(VaultSearchResults), findsOneWidget);

    var rebuilds = 0;
    debugOnRebuildDirtyWidget = (element, _) {
      if (element.widget is VaultSearchResults) rebuilds++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();
    expect(rebuilds, 0);
  });

  testWidgets('klasör ekranı 2000 kayıtta yalnızca görünen satırları kurar', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < recordCount; i++) login(i, folder: 'İş'),
    ];
    await pumpVault(tester, items: items, location: AppRoutes.folder('İş'));

    final rows = find.descendant(
      of: find.byType(FolderScreen),
      matching: find.byType(LoginTile),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('favoriler 2000 kayıtta yalnızca görünen satırları kurar', (
    tester,
  ) async {
    final items = [
      for (var i = 0; i < recordCount; i++) login(i, favorite: true),
    ];
    await pumpVault(tester, items: items, location: AppRoutes.favorites);

    final rows = find.descendant(
      of: find.byType(FavoritesScreen),
      matching: find.byType(LoginTile),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('parola raporu 2000 zayıf kayıtta yalnızca görünen satırları '
      'kurar', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 3200)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final items = [
      for (var i = 0; i < recordCount; i++) login(i, password: 'kisa-$i'),
    ];
    await pumpVault(tester, items: items, location: AppRoutes.vaultReport);

    final rows = find.descendant(
      of: find.byType(PasswordReportScreen),
      matching: find.byType(ListTile),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });
}
