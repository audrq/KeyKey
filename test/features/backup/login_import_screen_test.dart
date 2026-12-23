import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/core/platform/document_files.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/backup/presentation/login_import_screen.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/vault_transaction.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';
import '../../support/passkey_test_keys.dart';

/// Eklemede [Error] (Exception değil) fırlatan 2FA deposu.
class _ErrorOtpRepository extends FakeOtpRepository {
  Error? addError;

  @override
  Future<OtpItem> add(OtpContent content) async {
    final error = addError;
    if (error != null) throw error;
    return await super.add(content);
  }
}

void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeDocumentFiles documents;
  late FakeLoginRepository logins;
  late FakeOtpRepository otps;
  late FakeRecordRepository<CardContent> cards;
  late FakeRecordRepository<NoteContent> notes;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
  });

  setUp(() {
    service = FakeVaultService(sodium);
    documents = FakeDocumentFiles();
    logins = FakeLoginRepository();
    otps = FakeOtpRepository();
    cards = FakeRecordRepository<CardContent>();
    notes = FakeRecordRepository<NoteContent>();
  });

  Uint8List fixture(String name) =>
      File('test/fixtures/import/logins/$name').readAsBytesSync();

  Future<void> openImport(
    WidgetTester tester, {
    List<Override> overrides = const [],
    Locale locale = const Locale('tr'),
  }) async {
    final english = locale.languageCode == 'en';
    await pumpKeyKey(
      tester,
      locale: locale,
      extraOverrides: overrides,
      status: VaultOpen(service.newSession()),
      service: service,
      logins: logins,
      otps: otps,
      cards: cards,
      notes: notes,
      documents: documents,
    );
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(
      tester.element(find.text(english ? 'Back up' : 'Yedekle')),
    );
    documents.readGate = () => container.read(externalActivityGateProvider);
    final tile = find.text(english ? 'Import' : 'İçe aktar');
    await tester.scrollUntilVisible(tile, 200);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
  }

  testWidgets('kayıtlar seçilip ekleniyor, 2FA bağlanıyor', (tester) async {
    final bytes = fixture('bitwarden.json');
    documents.nextOpen = DocumentOpened(bytes);
    await openImport(tester);

    expect(documents.gateWasActive, isTrue);
    // Okunan dosya bellekte bırakılmadı.
    expect(bytes.every((byte) => byte == 0), isTrue);
    expect(
      find.text('Bitwarden (JSON) dosyasından 4 kayıt okundu.'),
      findsOneWidget,
    );
    expect(
      find.text('1 satır desteklenmediği ya da bozuk olduğu için atlandı.'),
      findsOneWidget,
    );
    expect(find.text('Şirket'), findsOneWidget);
    expect(find.text('veli · sirket.example.com · 2FA ile'), findsOneWidget);
    expect(logins.items, isEmpty);

    await tester.tap(find.text('4 kaydı ekle'));
    await tester.pumpAndSettle();

    expect(find.text('Kaynak dosyayı sil'), findsOneWidget);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.textContaining('KeyKey bu dosyayı silemez'), findsOneWidget);
    expect(find.text('4 kayıt eklendi.'), findsOneWidget);
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(find.text('İçe aktar'), findsOneWidget);
    expect(cards.items.single.content.number, '4111111111111111');
    expect(notes.items.single.content.name, 'Not');

    expect(logins.items.map((item) => item.content.name), ['Şirket', 'Basit']);
    final company = logins.items.first;
    expect(company.content.folder, 'İş');
    final otp = otps.items.single;
    expect(otp.content.issuer, 'Sirket');
    expect(otp.content.parameters.digits, 8);
    expect(listEquals(otp.content.loginId, company.id), isTrue);
  });

  // Seçilenler tek işlemde yazılır: yarıda kalırsa hiçbiri kalmaz. Yoksa
  // yeniden denemede yazılmış girişler yinelenen çıkar, 2FA'ları eklenmezdi.
  testWidgets('yazma hata verirse hiçbiri kalmıyor, yeniden denenebiliyor', (
    tester,
  ) async {
    var transactions = 0;
    Future<T> transaction<T>(Future<T> Function() action) async {
      transactions++;
      final saved = (
        [...logins.items],
        [...otps.items],
        [...cards.items],
        [...notes.items],
      );
      try {
        return await action();
      } on Exception {
        // Veritabanı gibi geri alır.
        logins.items
          ..clear()
          ..addAll(saved.$1);
        otps.items
          ..clear()
          ..addAll(saved.$2);
        cards.items
          ..clear()
          ..addAll(saved.$3);
        notes.items
          ..clear()
          ..addAll(saved.$4);
        rethrow;
      }
    }

    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    otps.addErrors.add(const FileSystemException('disk dolu'));
    await openImport(
      tester,
      overrides: [vaultTransactionProvider.overrideWithValue(transaction)],
    );

    await tester.tap(find.text('4 kaydı ekle'));
    await tester.pumpAndSettle();

    expect(transactions, 1);
    expect(find.text('Kayıt kaydedilemedi.'), findsOneWidget);
    expect(logins.items, isEmpty);

    await tester.tap(find.text('4 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(logins.items.map((item) => item.content.name), ['Şirket', 'Basit']);
    expect(otps.items, hasLength(1));
    expect(cards.items, hasLength(1));
    expect(notes.items, hasLength(1));
  });

  testWidgets('kayıt sürerken geri çıkılamıyor', (tester) async {
    final gate = logins.writeGate = Completer<void>();
    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    await openImport(tester);

    await tester.tap(find.text('4 kaydı ekle'));
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginImportScreen), findsOneWidget);

    await tester.tap(find.byIcon(Icons.arrow_back_rounded));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginImportScreen), findsOneWidget);

    gate.complete();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(logins.items, hasLength(2));
    expect(otps.items, hasLength(1));
  });

  testWidgets('yazarken ekran kapansa da işlem tamamlanıyor', (tester) async {
    final gate = logins.writeGate = Completer<void>();
    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    await openImport(tester);
    final element = tester.element(find.byType(LoginImportScreen));
    final container = ProviderScope.containerOf(element);

    await tester.tap(find.text('4 kaydı ekle'));
    await tester.pump();

    // PopScope dışından ekran kapandı (ör. yönlendirme değişti).
    GoRouter.of(element).go(AppRoutes.logins);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LoginImportScreen), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();

    expect(logins.items.map((item) => item.content.name), ['Şirket', 'Basit']);
    expect(otps.items, hasLength(1));
    expect(cards.items, hasLength(1));
    expect(notes.items, hasLength(1));
    final state = container.read(loginsControllerProvider) as LoginsLoaded;
    expect(state.items.map((item) => item.content.name), ['Şirket', 'Basit']);
  });

  testWidgets(
    'ekran kapandıktan sonra işlem StateError ile geri alınınca listeler '
    'diskteki hale dönüyor',
    (tester) async {
      final errorOtps = _ErrorOtpRepository()
        ..addError = StateError('beklenmeyen hata');
      otps = errorOtps;
      Future<T> transaction<T>(Future<T> Function() action) async {
        final saved = (
          [...logins.items],
          [...otps.items],
          [...cards.items],
          [...notes.items],
        );
        try {
          return await action();
        } on Object {
          logins.items
            ..clear()
            ..addAll(saved.$1);
          otps.items
            ..clear()
            ..addAll(saved.$2);
          cards.items
            ..clear()
            ..addAll(saved.$3);
          notes.items
            ..clear()
            ..addAll(saved.$4);
          rethrow;
        }
      }

      final gate = logins.writeGate = Completer<void>();
      documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
      await openImport(
        tester,
        overrides: [vaultTransactionProvider.overrideWithValue(transaction)],
      );
      final element = tester.element(find.byType(LoginImportScreen));
      final container = ProviderScope.containerOf(element);

      await tester.tap(find.text('4 kaydı ekle'));
      await tester.pump();

      GoRouter.of(element).go(AppRoutes.logins);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(LoginImportScreen), findsNothing);

      gate.complete();
      await tester.pumpAndSettle();

      expect(logins.items, isEmpty);
      final state = container.read(loginsControllerProvider) as LoginsLoaded;
      expect(state.items, isEmpty);
    },
  );

  Map<String, Object?> droppedDataLogin(String name, {String? password}) => {
    'type': 1,
    'name': name,
    'passwordHistory': [
      {'lastUsedDate': '2026-01-01T00:00:00.000Z', 'password': 'eski'},
    ],
    'fields': [
      {'name': 'Kullanıcı', 'value': 'u', 'type': 3, 'linkedId': 100},
    ],
    'login': {'username': 'u', 'password': password ?? 'p'},
  };

  testWidgets('parola geçmişi ve bağlı alanlar önizlemede söyleniyor', (
    tester,
  ) async {
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [droppedDataLogin('Geçmişli')],
          }),
        ),
      ),
    );
    await openImport(tester);

    expect(
      find.text(
        '1 kaydın parola geçmişi alınmadı; KeyKey parola geçmişini içe '
        'aktarmaz.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        '1 kaydın bağlı özel alanları alınmadı; KeyKey bunları içe aktarmaz.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('alınmayan veri yoksa bildirim çıkmıyor', (tester) async {
    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    await openImport(tester);

    expect(find.textContaining('parola geçmişi'), findsNothing);
    expect(find.textContaining('bağlı özel alanlar'), findsNothing);
  });

  testWidgets('İngilizce tekil bildirimler', (tester) async {
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [droppedDataLogin('Bir')],
          }),
        ),
      ),
    );
    await openImport(tester, locale: const Locale('en'));
    expect(
      find.text(
        'The password history of 1 entry was not imported; KeyKey does not '
        'import password history.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Linked custom fields of 1 entry were not imported; KeyKey does not '
        'import linked custom fields.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('İngilizce çoğul bildirimler', (tester) async {
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [
              droppedDataLogin('Bir', password: 'p1'),
              droppedDataLogin('İki', password: 'p2'),
            ],
          }),
        ),
      ),
    );
    await openImport(tester, locale: const Locale('en'));
    expect(
      find.text(
        'The password history of 2 entries was not imported; KeyKey does '
        'not import password history.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Linked custom fields of 2 entries were not imported; KeyKey does '
        'not import linked custom fields.',
      ),
      findsOneWidget,
    );
  });

  testWidgets("passkey'ler önizlemede sayılıp kayıtla ekleniyor", (
    tester,
  ) async {
    Map<String, Object?> credential(String id, {String curve = 'P-256'}) => {
      'credentialId': id,
      'keyType': 'public-key',
      'keyAlgorithm': 'ECDSA',
      'keyCurve': curve,
      'keyValue': p256Pkcs8B64Url,
      'rpId': 'github.com',
      'userHandle': 'AQ',
      'userName': 'furkan',
      'userDisplayName': '',
      'creationDate': '2026-03-05T12:00:00.000Z',
    };
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'encrypted': false,
          'items': [
            {
              'type': 1,
              'name': 'GitHub',
              'login': {
                'username': 'furkan',
                'password': 'parola',
                'fido2Credentials': [
                  credential('b64.AQ'),
                  credential('b64.Ag'),
                  credential('b64.Aw', curve: 'P-384'),
                ],
              },
            },
            {
              'type': 1,
              'name': 'webauthn.io',
              'login': {
                'fido2Credentials': [credential('b64.BA')],
              },
            },
          ],
        }),
      ),
    );
    documents.nextOpen = DocumentOpened(bytes);
    await openImport(tester);

    expect(find.text('Kayıtlarla birlikte 3 passkey alınacak.'), findsOne);
    expect(find.textContaining('1 passkey alınamadı'), findsOne);
    expect(find.text('furkan · Passkey ile'), findsOneWidget);

    await tester.tap(find.text('2 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(logins.items.map((item) => item.content.passkeys.length), [2, 1]);
  });

  testWidgets("kasadaki kayda passkey'leri ekleniyor, yeni kayıt açılmıyor", (
    tester,
  ) async {
    // 1.10'da passkey'siz aktarılmış kayıt; 1.11'de aynı dosya yeniden.
    logins.items.add(
      FakeLoginRepository.item(
        const LoginContent(
          name: 'GitHub',
          username: 'furkan',
          password: 'parola',
        ),
      ),
    );
    Map<String, Object?> credential(String id) => {
      'credentialId': id,
      'keyType': 'public-key',
      'keyAlgorithm': 'ECDSA',
      'keyCurve': 'P-256',
      'keyValue': p256Pkcs8B64Url,
      'rpId': 'github.com',
      'userHandle': 'AQ',
      'userName': 'furkan',
      'userDisplayName': '',
      'creationDate': '2026-03-05T12:00:00.000Z',
    };
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [
              {
                'type': 1,
                'name': 'GitHub',
                'login': {
                  'username': 'furkan',
                  'password': 'parola',
                  'fido2Credentials': [
                    credential('b64.AQ'),
                    credential('b64.Ag'),
                  ],
                },
              },
            ],
          }),
        ),
      ),
    );
    await openImport(tester);

    expect(
      find.text("furkan · Passkey ile · Passkey'ler kasadaki kayda eklenecek"),
      findsOneWidget,
    );
    await tester.tap(find.text('1 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    final item = logins.items.single;
    expect(item.content.name, 'GitHub');
    expect(item.content.passkeys, hasLength(2));
  });

  Map<String, Object?> githubCredential(String id) => {
    'credentialId': id,
    'keyType': 'public-key',
    'keyAlgorithm': 'ECDSA',
    'keyCurve': 'P-256',
    'keyValue': p256Pkcs8B64Url,
    'rpId': 'github.com',
    'userHandle': 'AQ',
    'userName': 'furkan',
    'userDisplayName': '',
    'creationDate': '2026-03-05T12:00:00.000Z',
  };

  Map<String, Object?> bitwardenLogin(
    String name, {
    String? totp,
    List<Map<String, Object?>> passkeys = const [],
  }) => {
    'type': 1,
    'name': name,
    'login': {
      'username': 'furkan',
      'password': 'parola-$name',
      'totp': ?totp,
      'fido2Credentials': passkeys,
    },
  };

  testWidgets('karışık seçimde 2FA doğru kayda bağlanıyor, ayrı sayılıyor', (
    tester,
  ) async {
    logins.items.add(
      FakeLoginRepository.item(
        const LoginContent(
          name: 'GitHub',
          username: 'furkan',
          password: 'parola-GitHub',
        ),
        id: 7,
      ),
    );
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [
              bitwardenLogin('Forum', totp: 'JBSWY3DPEHPK3PXP'),
              bitwardenLogin(
                'GitHub',
                totp: 'GEZDGNBVGY3TQOJQ',
                passkeys: [githubCredential('b64.AQ')],
              ),
              bitwardenLogin('Banka', totp: 'MFRGGZDFMZTWQ2LK'),
            ],
          }),
        ),
      ),
    );
    await openImport(tester);
    await tester.tap(find.text('3 kaydı ekle'));
    await tester.pumpAndSettle();

    expect(
      find.text('2 kayıt eklendi, 1 kayda passkey eklendi.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    final byName = {for (final item in logins.items) item.content.name: item};
    expect(byName.keys, unorderedEquals(['GitHub', 'Forum', 'Banka']));
    expect(byName['GitHub']!.content.passkeys, hasLength(1));
    String issuerOf(LoginItem item) => otps.items
        .singleWhere((otp) => listEquals(otp.content.loginId, item.id))
        .content
        .issuer;
    expect(issuerOf(byName['Forum']!), 'Forum');
    expect(issuerOf(byName['GitHub']!), 'GitHub');
    expect(issuerOf(byName['Banka']!), 'Banka');
  });

  testWidgets('hedef kayıt bu arada silindiyse yeni kayıt açılıyor', (
    tester,
  ) async {
    logins.items.add(
      FakeLoginRepository.item(
        const LoginContent(
          name: 'GitHub',
          username: 'furkan',
          password: 'parola-GitHub',
        ),
        id: 7,
      ),
    );
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [
              bitwardenLogin('GitHub', passkeys: [githubCredential('b64.AQ')]),
            ],
          }),
        ),
      ),
    );
    await openImport(tester);
    // Önizleme açıkken kayıt kalıcı silindi (örneğin senkronla).
    final container = ProviderScope.containerOf(
      tester.element(find.text('1 kaydı ekle')),
    );
    final controller = container.read(loginsControllerProvider.notifier);
    await controller.deletePermanently(logins.items.single);
    await tester.tap(find.text('1 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    final item = logins.items.single;
    expect(item.id[0], 200, reason: 'silinen kayıt geri yazılmadı, yenisi');
    expect(item.content.passkeys, hasLength(1));
  });

  testWidgets('kasada olan kayıt seçilmemiş geliyor', (tester) async {
    logins.items.add(
      FakeLoginRepository.item(
        const LoginContent(
          name: 'Eski',
          username: 'veli',
          password: 'deneme-Sirket-5',
          urls: ['https://sirket.example.com/'],
        ),
      ),
    );
    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    await openImport(tester);

    expect(find.text('Kasanda zaten olan kayıtlar seçilmedi.'), findsOneWidget);
    expect(
      find.text('veli · sirket.example.com · 2FA ile · Kasanda var'),
      findsOneWidget,
    );
    await tester.tap(find.text('3 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(logins.items.map((item) => item.content.name), ['Eski', 'Basit']);
    expect(otps.items, isEmpty);
  });

  testWidgets('kart ve not kendi simgeleriyle listede', (tester) async {
    documents.nextOpen = DocumentOpened(fixture('bitwarden.json'));
    await openImport(tester);

    final cardTile = find.ancestor(
      of: find.text('Kart'),
      matching: find.byType(CheckboxListTile),
    );
    expect(
      find.descendant(
        of: cardTile,
        matching: find.byIcon(Icons.credit_card_rounded),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: cardTile,
        matching: find.text('Visa •••• 1111 · 01/28'),
      ),
      findsOneWidget,
    );
    final noteTile = find.ancestor(
      of: find.text('Not'),
      matching: find.byType(CheckboxListTile),
    );
    expect(
      find.descendant(
        of: noteTile,
        matching: find.byIcon(Icons.sticky_note_2_outlined),
      ),
      findsOneWidget,
    );
  });

  testWidgets('nota taşınan değer söyleniyor, kasadaki kart seçilmiyor', (
    tester,
  ) async {
    cards.items.add(
      FakeRecordRepository.item(
        CardContent(name: 'Kart', number: '4111111111111111'),
      ),
    );
    documents.nextOpen = DocumentOpened(
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'encrypted': false,
            'items': [
              {
                'type': 3,
                'name': 'Kart',
                'card': {'number': '4111111111111111'},
              },
              {
                'type': 3,
                'name': 'Bozuk',
                'card': {'number': 'abc'},
              },
            ],
          }),
        ),
      ),
    );
    await openImport(tester);

    expect(find.text('Visa •••• 1111 · Kasanda var'), findsOneWidget);
    expect(find.text('Bazı değerler kartın notuna taşındı'), findsOneWidget);
    await tester.tap(find.text('1 kaydı ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();

    expect(cards.items.map((item) => item.content.name), ['Kart', 'Bozuk']);
    expect(cards.items.last.content.notes, 'Kart numarası: abc');
  });

  testWidgets('seçim kaldırılınca düğme kapanıyor', (tester) async {
    documents.nextOpen = DocumentOpened(fixture('chrome_simple.csv'));
    await openImport(tester);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    final button = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Ekle'),
    );
    expect(button.onPressed, isNull);
  });

  group('okunamayan dosya söyleniyor', () {
    Future<void> expectMessage(
      WidgetTester tester,
      DocumentOpenResult result,
      String message,
    ) async {
      documents.nextOpen = result;
      await openImport(tester);
      expect(find.text(message), findsOneWidget);
      expect(find.text('Kaynak dosyayı sil'), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);
    }

    testWidgets('şifreli Bitwarden', (tester) async {
      await expectMessage(
        tester,
        DocumentOpened(fixture('bitwarden_password_protected.json')),
        'Bu Bitwarden dosyası parolayla şifrelenmiş ve KeyKey onu açamıyor. '
        "Bitwarden'dan şifresiz bir .json ya da .csv dışa aktarması al.",
      );
    });

    testWidgets('tanınmayan', (tester) async {
      await expectMessage(
        tester,
        DocumentOpened(Uint8List.fromList([1, 2, 3])),
        'Bu dosya tanınmadı. Bitwarden (JSON veya CSV), Chrome (CSV), '
        'Firefox (CSV), KeePassXC (CSV) dışa aktarması ya da KeePass '
        'dosyası (.kdbx) seç.',
      );
    });

    testWidgets('çok büyük', (tester) async {
      await expectMessage(tester, const DocumentTooLarge(), 'Dosya çok büyük.');
    });
  });
}
