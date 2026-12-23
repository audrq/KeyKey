import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/app/ui/kk_tile.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/home/presentation/home_screen.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/vault/application/breach_check_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/presentation/login_detail_screen.dart';
import 'package:keykey/features/vault/presentation/password_report_screen.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

/// Ana sayfa (tasarım belgesi, "Ana sayfa").
void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;

  setUpAll(() async => sodium = await SodiumSumoInit.init());
  setUp(() => service = FakeVaultService(sodium));

  const strong = 'Gu9!kLm2#qWe7zXr';
  // 30. saniye: TOTP sayacı 1.
  final now = DateTime.fromMillisecondsSinceEpoch(30000, isUtc: true);

  LoginItem login(int id, String name, {String password = strong}) =>
      FakeLoginRepository.item(
        LoginContent(name: name, username: 'furkan', password: '$password$id'),
        id: id,
      );

  OtpItem otp(int id, String issuer) => FakeOtpRepository.item(
    OtpContent(
      parameters: OtpParameters.totp(secret: utf8.encode('$issuer-anahtar')),
      issuer: issuer,
    ),
    id: id,
  );

  Future<FakeRecentRecordsStore> pumpHome(
    WidgetTester tester, {
    List<LoginItem> logins = const [],
    List<OtpItem> otps = const [],
    int cards = 0,
    int notes = 0,
    RecentRecords recents = RecentRecords.empty,
    AppSettings settings = AppSettings.defaults,
  }) async {
    final store = FakeRecentRecordsStore()..saved = recents;
    await pumpKeyKey(
      tester,
      status: VaultOpen(service.newSession()),
      service: service,
      location: AppRoutes.home,
      logins: FakeLoginRepository(items: [...logins]),
      otps: FakeOtpRepository(items: [...otps]),
      cards: FakeRecordRepository<CardContent>(
        items: [
          for (var i = 0; i < cards; i++)
            FakeRecordRepository.item(CardContent(name: 'Kart $i'), id: 60 + i),
        ],
      ),
      notes: FakeRecordRepository<NoteContent>(
        items: [
          for (var i = 0; i < notes; i++)
            FakeRecordRepository.item(NoteContent(name: 'Not $i'), id: 80 + i),
        ],
      ),
      settings: FakeSettingsRepository(settings),
      recents: store,
      clock: () => now,
      settle: false,
    );
    await settle(tester);
    return store;
  }

  Finder inHome(Finder finder) =>
      find.descendant(of: find.byType(HomeScreen), matching: finder);

  group('özet satırı', () {
    testWidgets('kayıt ve 2FA kodu', (tester) async {
      await pumpHome(
        tester,
        logins: [for (var i = 1; i <= 10; i++) login(i, 'Site $i')],
        cards: 1,
        notes: 1,
        otps: [for (var i = 1; i <= 8; i++) otp(i, 'Hesap $i')],
      );
      expect(inHome(find.text('Kasanda 12 kayıt ve 8 2FA kodu var')), findsOne);
    });

    testWidgets('yalnızca kayıt ya da yalnızca 2FA', (tester) async {
      await pumpHome(tester, logins: [login(1, 'Posta')]);
      expect(inHome(find.text('Kasanda 1 kayıt var')), findsOneWidget);
    });

    testWidgets('yalnızca 2FA: hoş geldin ve sağlık kartı yok, 2FA var', (
      tester,
    ) async {
      await pumpHome(tester, otps: [otp(1, 'GitLab')]);
      expect(inHome(find.text('Kasanda 1 2FA kodu var')), findsOneWidget);
      expect(inHome(find.text("KeyKey'e hoş geldin")), findsNothing);
      expect(inHome(find.textContaining('Kasa sağlığı')), findsNothing);
      expect(inHome(find.text('2FA kodları')), findsOneWidget);
      expect(inHome(find.text('GitLab')), findsOneWidget);
    });
  });

  testWidgets('boş kasada hoş geldin kartı; Parola ekle formu açar', (
    tester,
  ) async {
    await pumpHome(tester);
    expect(inHome(find.text("KeyKey'e hoş geldin")), findsOneWidget);
    expect(inHome(find.text('Son kullanılanlar')), findsNothing);
    expect(inHome(find.text('2FA kodları')), findsNothing);
    await tester.tap(inHome(find.text('Parola ekle')));
    await settle(tester);
    expect(find.text('Yeni parola'), findsWidgets);
  });

  testWidgets('sağlık kartı puan ve sorunlarla; dokununca rapor açılır', (
    tester,
  ) async {
    await pumpHome(
      tester,
      logins: [
        login(1, 'Zayıf', password: '12'),
        for (var i = 2; i <= 5; i++) login(i, 'Site $i'),
      ],
    );
    final card = inHome(find.byType(KkStatusCard));
    expect(
      find.descendant(of: card, matching: find.text('Kasa sağlığı iyi')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: card, matching: find.text('1 zayıf')),
      findsOneWidget,
    );
    expect(find.descendant(of: card, matching: find.text('80')), findsOne);
    await tester.tap(card);
    await settle(tester);
    expect(find.byType(PasswordReportScreen), findsOneWidget);
  });

  testWidgets('ana sayfa sızıntı denetimini başlatmaz', (tester) async {
    await pumpHome(tester, logins: [login(1, 'Posta')]);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(HomeScreen)),
    );
    expect(container.read(breachCheckProvider.exists), isFalse);
  });

  testWidgets('son kullanılanlar karoda; açılınca ana sayfa ayrıntısı', (
    tester,
  ) async {
    final posta = login(1, 'Posta');
    await pumpHome(
      tester,
      logins: [posta, login(2, 'Banka')],
      recents: RecentRecords.empty.touch(posta.id, otp: false, at: now),
    );
    expect(inHome(find.text('Son kullanılanlar')), findsOneWidget);
    expect(inHome(find.byType(KkTile)), findsOneWidget);
    await tester.tap(inHome(find.byType(KkTile)));
    await settle(tester);
    expect(find.byType(LoginDetailScreen), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(LoginDetailScreen)))
          .state
          .uri
          .path,
      AppRoutes.homeLogin('00000000000000000000000000000001'),
    );
  });

  testWidgets('silinen kayıt karolardan düşer', (tester) async {
    final posta = login(1, 'Posta');
    await pumpHome(
      tester,
      logins: [posta, login(2, 'Banka')],
      recents: RecentRecords.empty.touch(posta.id, otp: false, at: now),
    );
    expect(inHome(find.byType(KkTile)), findsOneWidget);
    await ProviderScope.containerOf(tester.element(find.byType(HomeScreen)))
        .read(loginsControllerProvider.notifier)
        .moveToTrash(posta, now);
    await settle(tester);
    expect(inHome(find.byType(KkTile)), findsNothing);
    expect(inHome(find.text('Son kullanılanlar')), findsNothing);
  });

  testWidgets('ek onay açıkken kodlar gizli; Göster kimlik ister', (
    tester,
  ) async {
    await pumpHome(
      tester,
      otps: [otp(1, 'GitLab')],
      settings: AppSettings.defaults.copyWith(otpRequireAuth: true),
    );
    expect(inHome(find.text('Kodlar gizli')), findsOneWidget);
    expect(inHome(find.text('GitLab')), findsNothing);
    await tester.tap(inHome(find.text('Göster')));
    await settle(tester);
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.enterText(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.byType(TextField),
      ),
      FakeVaultService.correctPassword,
    );
    await tester.tap(find.text('Doğrula'));
    await settle(tester);
    expect(find.byType(BottomSheet), findsNothing);
    expect(inHome(find.text('Kodlar gizli')), findsNothing);
    expect(inHome(find.text('GitLab')), findsOneWidget);
  });

  testWidgets('arama 2FA hesaplarında da arar', (tester) async {
    await pumpHome(
      tester,
      logins: [login(1, 'GitHub')],
      otps: [otp(1, 'GitLab')],
    );
    await tester.enterText(inHome(find.byType(TextField)), 'git');
    await settle(tester);
    expect(inHome(find.text('Parolalar')), findsOneWidget);
    expect(inHome(find.text('2FA kodları')), findsOneWidget);
    expect(inHome(find.text('GitHub')), findsOneWidget);
    expect(inHome(find.text('GitLab')), findsOneWidget);
  });

  testWidgets('arama alanı yazarken ve temizlerken aynı durumda kalıyor', (
    tester,
  ) async {
    await pumpHome(tester, logins: [login(1, 'Posta')]);
    final editable = inHome(find.byType(EditableText));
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
    await settle(tester);
    await tester.enterText(editable, 'p');
    await settle(tester);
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
    await settle(tester);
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

  // Son inceleme (2026-12-05): Parolalar listesi Kasa sekmesinde açık
  // kalmışken ana sayfa aramasından aynı kayıt açılınca iki Hero aynı
  // etiketi taşıyordu (hata ayıklamada çerçeve hatası, yayında avatar gizli
  // sekmeden uçuyordu).
  testWidgets('Kasada liste açıkken aramadan ayrıntı açılır, Hero çakışmaz', (
    tester,
  ) async {
    await pumpHome(tester, logins: [login(1, 'GitHub')]);
    final router = GoRouter.of(tester.element(find.byType(HomeScreen)))
      ..go(AppRoutes.logins);
    await settle(tester);
    router.go(AppRoutes.home);
    await settle(tester);
    await tester.enterText(inHome(find.byType(TextField)), 'git');
    await settle(tester);
    await tester.tap(inHome(find.text('GitHub')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(LoginDetailScreen), findsOneWidget);
  });

  for (final (width, scale) in [(320.0, 1.0), (360.0, 2.0)]) {
    testWidgets('$width dp ve ${scale}x yazıda taşma yok', (tester) async {
      tester.view.physicalSize = Size(width * 3, 800 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final posta = login(1, 'Çok uzun adlı bir site kaydı');
      await pumpHome(
        tester,
        logins: [
          posta,
          login(2, 'Zayıf', password: '1'),
        ],
        otps: [otp(1, 'Çok uzun adlı bir hizmet')],
        recents: RecentRecords.empty.touch(posta.id, otp: false, at: now),
      );
      expect(tester.takeException(), isNull);
    });
  }
}

/// 2FA halkaları durmadan çizildiğinden pumpAndSettle bitmez.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
