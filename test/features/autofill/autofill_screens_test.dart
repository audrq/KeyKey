import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/ui/keykey_logo.dart';
import 'package:keykey/app/ui/kk_motion.dart';
import 'package:keykey/core/network/asset_links_client.dart';
import 'package:keykey/core/platform/sensitive_clipboard.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/features/authenticator/application/otp_clock.dart';
import 'package:keykey/features/authenticator/application/otp_generator.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_matches.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';
import 'package:keykey/features/autofill/presentation/autofill_app.dart';
import 'package:keykey/features/autofill/presentation/autofill_sheet_frame.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/lock_screen.dart';
import 'package:keykey/features/onboarding/application/terms_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/card_number.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

Never _throwBridgeFailure(Object? error, String code) {
  final failure =
      error ??
      PlatformException(
        code: code,
        message: 'gizli-mesaj',
        details: 'gizli-ayrinti',
      );
  if (failure is Exception) throw failure;
  if (failure is Error) throw failure;
  throw StateError('$failure');
}

/// Android tarafının yerine geçer; doldurulanı ve kapatılmayı kaydeder.
class FakeAutofillBridge implements AutofillBridge {
  new(this.target, {this.domains = const []});

  final AutofillTarget? target;

  /// Uygulamanın bildirdiği alan adları ve doğrulama durumu.
  final List<AppDomain> domains;
  ({String username, String password})? filled;
  String? notice;
  int fillCount = 0;
  AutofillCard? card;
  CardFieldChoice? cardField;
  int? cardOtherField;
  bool cancelled = false;

  /// "Bu uygulamada önerme" seçildi mi; [notice] bildirimi de kaydedilir.
  bool blocked = false;

  /// Doğruysa [blockCurrentApp] Android'deki bir hatayı taklit eder.
  bool failBlock = false;

  /// Doldurma ya da kapatma Android'de hata verir.
  bool failFill = false;
  bool failCard = false;
  bool failCancel = false;
  int cancelCalls = 0;

  /// Verilirse doldurma/kart/kapatma [PlatformException] yerine bunu fırlatır.
  Object? failFillError;
  Object? failCardError;
  Object? failCancelError;

  @override
  Future<AutofillTarget?> currentTarget() async => target;

  @override
  Future<bool> hasSigningCertificates(
    String packageName,
    List<String> certs,
  ) async =>
      packageName == target?.packageName &&
      certs.every(target!.certsSha256.contains);

  @override
  Future<List<AppDomain>> appDomains(String packageName) async =>
      packageName == target?.packageName ? domains : const [];

  @override
  Future<void> fill({
    required String username,
    required String password,
    required String notice,
  }) async {
    if (failFill) _throwBridgeFailure(failFillError, 'doldurulamadi');
    filled = (username: username, password: password);
    this.notice = notice;
    fillCount++;
  }

  @override
  Future<void> fillCard({
    required AutofillCard card,
    required String notice,
    CardFieldChoice? field,
    int? otherField,
  }) async {
    if (failCard) _throwBridgeFailure(failCardError, 'kart-doldurulamadi');
    this.card = card;
    cardField = field;
    cardOtherField = otherField;
    this.notice = notice;
    fillCount++;
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    if (failCancel) _throwBridgeFailure(failCancelError, 'iptal-edilemedi');
    cancelled = true;
  }

  @override
  Future<void> blockCurrentApp({required String notice}) async {
    if (failBlock) throw PlatformException(code: 'engel');
    blocked = true;
    this.notice = notice;
  }
}

/// [action] sürerken Flutter'a bildirilen hataları toplar.
Future<List<FlutterErrorDetails>> captureErrors(
  Future<void> Function() action,
) async {
  final errors = <FlutterErrorDetails>[];
  final previous = FlutterError.onError;
  FlutterError.onError = errors.add;
  try {
    await action();
  } finally {
    FlutterError.onError = previous;
  }
  return errors;
}

/// Kopyalamayı [release] çağrılana kadar bekletir.
class SlowClipboard extends RecordingClipboard {
  final _gate = Completer<void>();

  void release() => _gate.complete();

  @override
  Future<void> copy(String text) async {
    await _gate.future;
    await super.copy(text);
  }
}

/// Kopyalama Exception dışında bir hata fırlatır.
class FailingClipboard extends RecordingClipboard {
  @override
  Future<void> copy(String text) async => throw StateError('pano hatası');
}

/// Son kullanılanlar yazımını [release] çağrılana kadar bekletir.
class SlowRecentRecordsStore extends FakeRecentRecordsStore {
  final _gate = Completer<void>();

  void release() {
    if (!_gate.isCompleted) _gate.complete();
  }

  @override
  Future<void> save(RecentRecords value) async {
    await _gate.future;
    await super.save(value);
  }
}

/// Okumayı [gate] tamamlanana kadar bekletir.
class SlowLoginRepository extends FakeLoginRepository {
  new({super.items});

  final gate = Completer<void>();

  @override
  Future<LoadedLogins> loadAll() async {
    await gate.future;
    return await super.loadAll();
  }
}

/// `assetlinks.json` yerine geçer; sorulan alan adlarını kaydeder.
class FakeAssetLinks implements AssetLinksSource {
  new(this.bodies);

  final Map<String, String?> bodies;
  final asked = <String>[];

  /// Doluysa yanıt bu tamamlanana kadar bekler.
  Completer<void>? gate;

  @override
  Future<String?> fetch(String host) async {
    asked.add(host);
    await gate?.future;
    return bodies[host];
  }
}

void main() {
  late SodiumSumo sodium;
  late FakeVaultService service;
  late FakeLoginRepository logins;
  late FakeRecordRepository<CardContent> cards;
  late FakeOtpRepository otps;
  late FakeSettingsRepository settings;
  late FakeRecentRecordsStore recents;
  late RecordingClipboard clipboard;
  late PublicSuffixList psl;
  final now = DateTime.utc(2026, 11, 7, 9);

  const cert =
      'cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc';
  const app = AutofillTarget(
    packageName: 'io.github.aaudraa.ornekgiris',
    appLabel: 'Örnek Giriş',
    certsSha256: [cert],
  );

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
    // rootBundle büyük dosyayı izolede okuyor, sahte zamanlı testte bitmiyor.
    psl = PublicSuffixList.parse(File(publicSuffixListPath).readAsStringSync());
  });

  setUp(() {
    service = FakeVaultService(sodium);
    otps = FakeOtpRepository();
    settings = FakeSettingsRepository();
    recents = FakeRecentRecordsStore();
    clipboard = RecordingClipboard();
    cards = FakeRecordRepository<CardContent>(
      items: [
        FakeRecordRepository.item(
          CardContent(
            name: 'Örnek kart',
            cardholder: 'DENEME KİŞİ',
            number: '4111111111111111',
            expiry: CardExpiry(month: 12, year: 2028),
            securityCode: '123',
            pin: '1234',
          ),
          id: 11,
        ),
        FakeRecordRepository.item(
          CardContent(name: '', number: '5555555555554444'),
          id: 12,
        ),
        FakeRecordRepository.item(
          CardContent(
            name: 'Eski kart',
            number: '4000056655665556',
            trashedAt: DateTime.utc(2026, 11),
          ),
          id: 13,
        ),
      ],
    );
    logins = FakeLoginRepository(
      items: [
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Banka',
            username: 'ali@example.com',
            password: 'banka-parolasi',
            urls: ['https://banka.example.com'],
          ),
          id: 1,
        ),
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Posta',
            username: 'ali',
            password: 'posta-parolasi',
          ),
          id: 2,
        ),
        FakeLoginRepository.item(
          LoginContent(
            name: 'Örnek hesap',
            username: 'veli',
            password: 'ornek-parolasi',
            apps: [
              LoginApp(
                packageName: 'io.github.aaudraa.ornekgiris',
                certsSha256: const [cert],
              ),
            ],
          ),
          id: 3,
        ),
        // Aynı uygulamaya bağlı ikinci kayıt: iki eşleşme varken liste
        // açılır. Tek eşleşmenin doğrudan doldurulması ayrıca sınanır.
        FakeLoginRepository.item(
          LoginContent(
            name: 'Yedek hesap',
            username: 'zeynep',
            password: 'yedek-parolasi',
            apps: [
              LoginApp(
                packageName: 'io.github.aaudraa.ornekgiris',
                certsSha256: const [cert],
              ),
            ],
          ),
          id: 4,
        ),
      ],
    );
  });

  /// Uygulamaya bağlı ikinci kaydı çıkarır; geriye tek eşleşme kalır.
  void keepSingleAppMatch() =>
      logins.items.removeWhere((item) => item.content.name == 'Yedek hesap');

  /// Pencerede önce yalnızca eşleşenler var; ötekiler aranarak bulunur.
  Future<void> searchFor(WidgetTester tester, String query) async {
    await tester.enterText(
      find.widgetWithText(TextField, 'Başka bir kayıt ara'),
      query,
    );
    await tester.pumpAndSettle();
  }

  Future<FakeAutofillBridge> pumpAutofill(
    WidgetTester tester, {
    required VaultStatus status,
    AutofillTarget? target = app,
    LoginRepository? loginRepository,
    bool settle = true,
    bool termsAccepted = true,
    List<AppDomain> domains = const [],
    AssetLinksSource? assetLinks,
  }) async {
    tester.platformDispatcher.localesTestValue = [const Locale('tr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final bridge = FakeAutofillBridge(target, domains: domains);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(status),
          loginRepositoryFactoryProvider.overrideWithValue(
            (_) => loginRepository ?? logins,
          ),
          cardRepositoryFactoryProvider.overrideWithValue((_) => cards),
          recentRecordsStoreFactoryProvider.overrideWithValue((_) => recents),
          settingsRepositoryFactoryProvider.overrideWithValue((_) => settings),
          otpRepositoryFactoryProvider.overrideWithValue((_) => otps),
          sensitiveClipboardProvider.overrideWithValue(clipboard),
          otpClockProvider.overrideWithValue(() => now),
          autofillBridgeProvider.overrideWithValue(bridge),
          publicSuffixListProvider.overrideWith((ref) => psl),
          initialTermsAcceptedProvider.overrideWithValue(termsAccepted),
          assetLinksSourceProvider.overrideWithValue(
            assetLinks ?? FakeAssetLinks(const {}),
          ),
        ],
        child: const AutofillApp(),
      ),
    );
    if (settle) await tester.pumpAndSettle();
    return bridge;
  }

  testWidgets('istek yoksa kapatılabilir bir mesaj gösteriliyor', (
    tester,
  ) async {
    final bridge = await pumpAutofill(
      tester,
      status: VaultLocked(service.header),
      target: null,
    );

    expect(find.text('Doldurulacak bir form yok.'), findsOneWidget);
    await tester.tap(find.text('Kapat'));
    await tester.pump();
    expect(bridge.cancelled, isTrue);
  });

  testWidgets('kasa yoksa önce kurulması söyleniyor', (tester) async {
    await pumpAutofill(tester, status: const VaultNotSetUp());

    expect(find.text("Önce KeyKey'de bir kasa oluştur."), findsOneWidget);
  });

  testWidgets('koşullar kabul edilmeden kasa burada açılmıyor', (tester) async {
    // Güncelleyip KeyKey'i hiç açmamış kullanıcı.
    await pumpAutofill(
      tester,
      status: VaultLocked(service.header),
      termsAccepted: false,
    );

    expect(
      find.text("Önce KeyKey'i aç ve kullanım koşullarını kabul et."),
      findsOneWidget,
    );
    expect(find.byType(LockScreen), findsNothing);
  });

  testWidgets('parmak iziyle doldurmada klavye önce açılıp kapanmaz', (
    tester,
  ) async {
    // Proje sahibi (2026-12-04): parmak izi penceresinden önce klavye anlık
    // açılıp kapanıyor, pencerenin yarısı kararıyordu.
    service
      ..biometricSupportValue = BiometricSupport.available
      ..biometricEnabled = true
      ..nextBiometric = const BiometricCancelled()
      ..biometricGate = Completer<void>();
    await pumpAutofill(
      tester,
      status: VaultLocked(service.header),
      settle: false,
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(service.biometricPrompts, 1);
    expect(tester.testTextInput.isVisible, isFalse);
    service.biometricGate!.complete();
    await tester.pumpAndSettle();
    expect(tester.testTextInput.isVisible, isTrue);
  });

  testWidgets('kilitliyken kayıt adı görünmüyor, kurtarma yok', (tester) async {
    await pumpAutofill(tester, status: VaultLocked(service.header));

    expect(find.text('Örnek Giriş için'), findsOneWidget);
    expect(find.text('Parolamı unuttum'), findsNothing);
    expect(find.text('Banka'), findsNothing);
    expect(find.text('ali@example.com'), findsNothing);
  });

  testWidgets('ana parolayla açılıyor ve kayıtlar listeleniyor', (
    tester,
  ) async {
    await pumpAutofill(tester, status: VaultLocked(service.header));

    await tester.enterText(
      find.byType(TextField),
      FakeVaultService.correctPassword,
    );
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // Önce yalnızca eşleşenler.
    expect(find.text('Örnek hesap'), findsOneWidget);
    expect(find.text('Yedek hesap'), findsOneWidget);
    expect(find.text('Banka'), findsNothing);
  });

  testWidgets('eşleşen kayıt sormadan dolduruluyor ve kasa kilitleniyor', (
    tester,
  ) async {
    final bridge = await pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
    );

    await tester.tap(find.text('Örnek hesap'));
    await tester.pumpAndSettle();

    expect(find.text('Doldurmadan önce'), findsNothing);
    expect(bridge.filled, (username: 'veli', password: 'ornek-parolasi'));
    // Listeden seçilen doldurmada da bildirim çıkar.
    expect(bridge.notice, 'Örnek hesap dolduruldu');
    final container = ProviderScope.containerOf(
      tester.element(find.byType(AutofillHome)),
    );
    expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    // Seçilen kayıt kilitten önce son kullanılanlara yazıldı.
    expect([for (final use in recents.saved.vault) use.id[15]], [3]);
    // Ekran kapanırken kilit ekranı ve parmak izi penceresi yeniden açılmaz.
    expect(find.text('KeyKey kilitli'), findsNothing);
    expect(find.text('Örnek hesap'), findsNothing);
  });

  testWidgets(
    'köprü doldururken hata verirse bildiriliyor ve pencere kapatılıyor',
    (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );
      bridge.failFill = true;

      final errors = await captureErrors(() async {
        await tester.tap(find.text('Örnek hesap'));
        await tester.pumpAndSettle();
      });

      expect(errors, hasLength(1));
      expect(errors.single.library, 'KeyKey doldurma');
      expect(errors.single.exception, 'PlatformException: doldurulamadi');
      for (final secret in ['ornek-parolasi', 'gizli-mesaj', 'gizli-ayrinti']) {
        expect(
          '${errors.single.exception}',
          isNot(contains(secret)),
          reason: secret,
        );
      }
      expect(bridge.cancelled, isTrue);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AutofillHome)),
      );
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
      expect(find.byType(AutofillSheetFrame), findsNothing);
    },
  );

  testWidgets('köprü Exception dışı hata verirse yalnızca türü bildiriliyor', (
    tester,
  ) async {
    final bridge = await pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
    );
    bridge
      ..failFill = true
      ..failFillError = StateError('gizli-hata-metni');

    final errors = await captureErrors(() async {
      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();
    });

    expect(errors, hasLength(1));
    expect(errors.single.exception, 'StateError');
    expect('${errors.single.exception}', isNot(contains('gizli-hata-metni')));
    expect(bridge.cancelled, isTrue);
  });

  testWidgets(
    'doldurma ve iptal de hata verirse ikisi de bildirilip yutuluyor',
    (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );
      bridge
        ..failFill = true
        ..failCancel = true;

      final errors = await captureErrors(() async {
        await tester.tap(find.text('Örnek hesap'));
        await tester.pumpAndSettle();
      });

      expect(errors, hasLength(2));
      expect(errors.map((details) => details.library), [
        'KeyKey doldurma',
        'KeyKey doldurma',
      ]);
      expect(errors.map((details) => details.exception), [
        'PlatformException: doldurulamadi',
        'PlatformException: iptal-edilemedi',
      ]);
      expect(bridge.cancelCalls, 1);
      expect(bridge.cancelled, isFalse);
      expect(find.byType(AutofillSheetFrame), findsNothing);
    },
  );

  group('tek kesin eşleşme', () {
    testWidgets('kilit açılınca liste açılmadan dolduruluyor', (tester) async {
      keepSingleAppMatch();
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
      );

      await tester.enterText(
        find.byType(TextField),
        FakeVaultService.correctPassword,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(bridge.filled, (username: 'veli', password: 'ornek-parolasi'));
      expect(bridge.notice, 'Örnek hesap dolduruldu');
      expect(bridge.fillCount, 1);
      expect(find.text('Eşleşen kayıtlar'), findsNothing);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AutofillHome)),
      );
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    });

    testWidgets('kasa açıkken de bir kez dolduruluyor', (tester) async {
      keepSingleAppMatch();
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      expect(bridge.filled?.username, 'veli');
      expect(bridge.fillCount, 1);
    });

    testWidgets('adsız kayıtta bildirim genel', (tester) async {
      keepSingleAppMatch();
      final index = logins.items.indexWhere(
        (item) => item.content.name == 'Örnek hesap',
      );
      final item = logins.items[index];
      logins.items[index] = FakeLoginRepository.item(
        item.content.copyWith(name: ''),
        id: 3,
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      expect(bridge.notice, 'Kayıt dolduruldu');
    });

    testWidgets('tarayıcıda aynı sitenin tek kaydı sorulmadan dolduruluyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.android.chrome',
          appLabel: 'Chrome',
          webDomain: 'giris.banka.example.com',
          webScheme: 'https',
        ),
      );

      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(bridge.filled?.password, 'banka-parolasi');
      expect(bridge.notice, 'Banka dolduruldu');
    });

    testWidgets('çöpteki kayıt eşleşmiyor ve sormadan doldurulmuyor', (
      tester,
    ) async {
      final index = logins.items.indexWhere(
        (item) => item.content.name == 'Banka',
      );
      final item = logins.items[index];
      logins.items[index] = FakeLoginRepository.item(
        item.content.copyWith(trashedAt: DateTime.utc(2026, 11, 20)),
        id: item.id.last,
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.android.chrome',
          appLabel: 'Chrome',
          webDomain: 'giris.banka.example.com',
          webScheme: 'https',
        ),
      );

      expect(bridge.filled, isNull);
      expect(find.text('Eşleşen kayıtlar'), findsNothing);
    });
  });

  testWidgets('arama süzüyor', (tester) async {
    await pumpAutofill(tester, status: VaultOpen(service.newSession()));

    await tester.enterText(
      find.widgetWithText(TextField, 'Başka bir kayıt ara'),
      'posta',
    );
    await tester.pump();

    expect(find.text('Posta'), findsOneWidget);
    expect(find.text('Banka'), findsNothing);
  });

  group('2FA kodu', () {
    // "Örnek hesap" kaydının kimliği.
    final loginId = FakeLoginRepository.item(
      const LoginContent(name: ''),
      id: 3,
    ).id;
    final parameters = OtpParameters.totp(secret: utf8.encode('ornek-anahtar'));

    testWidgets('bağlı TOTP kodu doldurmadan önce kopyalanıyor', (
      tester,
    ) async {
      otps.items.add(
        FakeOtpRepository.item(
          OtpContent(parameters: parameters, loginId: loginId),
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();

      expect(clipboard.copied, [OtpGenerator.codeFor(parameters, now)]);
      expect(bridge.filled?.username, 'veli');
    });

    testWidgets('pano yavaş yanıt verse de doldurma kaybolmuyor', (
      tester,
    ) async {
      // Gerçek panoda kopyalama bir kanal yanıtı bekler; arada kare çizilir
      // ve doldurma ekranı kapanmış olur.
      final slow = SlowClipboard();
      clipboard = slow;
      otps.items.add(
        FakeOtpRepository.item(
          OtpContent(parameters: parameters, loginId: loginId),
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      slow.release();
      await tester.pumpAndSettle();

      expect(bridge.filled?.username, 'veli');
    });

    testWidgets('pano Error verse de doldurma yapılıyor', (tester) async {
      clipboard = FailingClipboard();
      otps.items.add(
        FakeOtpRepository.item(
          OtpContent(parameters: parameters, loginId: loginId),
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();

      expect(bridge.filled?.username, 'veli');
      expect(bridge.cancelCalls, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ayar kapalıysa kopyalanmıyor', (tester) async {
      settings.settings = const AppSettings(
        otpRequireAuth: false,
        autofillCopyOtp: false,
      );
      otps.items.add(
        FakeOtpRepository.item(
          OtpContent(parameters: parameters, loginId: loginId),
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();

      expect(clipboard.copied, isEmpty);
      expect(bridge.filled?.username, 'veli');
    });

    testWidgets('bağlı hesap yoksa kopyalanmıyor', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();

      expect(clipboard.copied, isEmpty);
      expect(bridge.filled, isNotNull);
    });
  });

  testWidgets('kapat düğmesi hiçbir şey doldurmuyor', (tester) async {
    final bridge = await pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
    );

    await tester.tap(find.byTooltip('Kapat'));
    await tester.pump();

    expect(bridge.cancelled, isTrue);
    expect(bridge.filled, isNull);
  });

  testWidgets('uygulamaya bağlı kayıt üstte, diğerleri altta', (tester) async {
    await pumpAutofill(tester, status: VaultOpen(service.newSession()));
    await tester.tap(find.widgetWithText(TextField, 'Başka bir kayıt ara'));
    await tester.pumpAndSettle();

    expect(find.text('Eşleşen kayıtlar'), findsOneWidget);
    expect(find.text('Diğer kayıtlar'), findsOneWidget);
    final matched = tester.getTopLeft(find.text('Örnek hesap')).dy;
    final header = tester.getTopLeft(find.text('Diğer kayıtlar')).dy;
    expect(matched, lessThan(header));
    expect(tester.getTopLeft(find.text('Banka')).dy, greaterThan(header));
  });

  testWidgets('imzası tutmayan uygulama eşleşmiyor', (tester) async {
    await pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
      target: const AutofillTarget(
        packageName: 'io.github.aaudraa.ornekgiris',
        appLabel: 'Örnek Giriş',
        certsSha256: [
          'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
        ],
      ),
    );

    expect(find.text('Eşleşen kayıtlar'), findsNothing);
    expect(
      find.text(
        'Örnek Giriş için kayıtlı giriş yok. Listeden kendin seçebilirsin.',
      ),
      findsOneWidget,
    );
    expect(find.text('Bütün kayıtlar'), findsOneWidget);
    expect(find.text('Örnek hesap'), findsOneWidget);
  });

  testWidgets('tarayıcıda aynı sitenin kaydı eşleşiyor', (tester) async {
    // İki eşleşme: liste açılır.
    logins.items.add(
      FakeLoginRepository.item(
        const LoginContent(
          name: 'Banka iş',
          username: 'ali.is',
          password: 'is-parolasi',
          urls: ['https://banka.example.com/is'],
        ),
        id: 5,
      ),
    );
    final bridge = await pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
      target: const AutofillTarget(
        packageName: 'com.android.chrome',
        appLabel: 'Chrome',
        webDomain: 'giris.banka.example.com',
        webScheme: 'https',
      ),
    );

    expect(find.text('giris.banka.example.com için'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextField, 'Başka bir kayıt ara'));
    await tester.pumpAndSettle();
    expect(find.text('Eşleşen kayıtlar'), findsOneWidget);
    final header = tester.getTopLeft(find.text('Diğer kayıtlar')).dy;
    expect(tester.getTopLeft(find.text('Banka')).dy, lessThan(header));
    expect(tester.getTopLeft(find.text('Örnek hesap')).dy, greaterThan(header));

    await tester.tap(find.text('Banka'));
    await tester.pumpAndSettle();
    // Eşleşen ve https: uyarı yok.
    expect(find.text('Doldurmadan önce'), findsNothing);
    expect(bridge.filled?.password, 'banka-parolasi');
  });

  testWidgets('arama eşleşmeyenleri de buluyor', (tester) async {
    await pumpAutofill(tester, status: VaultOpen(service.newSession()));

    await tester.enterText(
      find.widgetWithText(TextField, 'Başka bir kayıt ara'),
      'banka',
    );
    await tester.pump();

    expect(find.text('Banka'), findsOneWidget);
    expect(find.text('Örnek hesap'), findsNothing);
    expect(find.text('Eşleşen kayıtlar'), findsNothing);
  });

  group('uygulamanın sitesi', () {
    const githubCert =
        'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd';
    const github = AutofillTarget(
      packageName: 'com.github.android',
      appLabel: 'GitHub',
      certsSha256: [githubCert],
    );
    final approving = jsonEncode([
      {
        'relation': ['delegate_permission/common.get_login_creds'],
        'target': {
          'namespace': 'android_app',
          'package_name': 'com.github.android',
          'sha256_cert_fingerprints': [List.filled(32, 'DD').join(':')],
        },
      },
    ]);

    void addGithub({String name = 'GitHub', String user = 'ali', int id = 20}) {
      logins.items.add(
        FakeLoginRepository.item(
          LoginContent(
            name: name,
            username: user,
            password: 'github-parolasi-$id',
            urls: const ['https://github.com/login'],
          ),
          id: id,
        ),
      );
    }

    LoginItem githubItem([String name = 'GitHub']) =>
        logins.items.firstWhere((i) => i.content.name == name);

    AppSettings verifyOnline() =>
        AppSettings.defaults.copyWith(autofillVerifySites: true);

    // Proje sahibi (2026-12-04): bir uygulamaya ilk kez kayıt olurken
    // KeyKey uygulamayı daha iyi tanısın. Uygulamanın doğrulanmış sitesi
    // yeni kayda adres olarak girer: kayıt tarayıcıda ve masaüstünde de
    // eşleşir.
    group('kaydederken', () {
      const githubSave = AutofillTarget(
        packageName: 'com.github.android',
        appLabel: 'GitHub',
        certsSha256: [githubCert],
        save: AutofillSave(username: 'furkan', password: 'yeni-github-1'),
      );

      LoginItem savedItem() =>
          logins.items.singleWhere((i) => i.content.username == 'furkan');

      Future<void> save(WidgetTester tester) async {
        await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
        await tester.pumpAndSettle();
      }

      testWidgets('Android doğruladıysa site internetsiz eklenir', (
        tester,
      ) async {
        final links = FakeAssetLinks({'github.com': approving});
        await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: githubSave,
          domains: [AppDomain(host: '*.github.com', verified: true)],
          assetLinks: links,
        );
        expect(
          find.text('Bağlanacak site: https://github.com'),
          findsOneWidget,
        );
        await save(tester);
        expect(savedItem().content.urls, ['https://github.com']);
        expect(
          savedItem().content.apps.single.packageName,
          githubSave.packageName,
        );
        expect(links.asked, isEmpty);
      });

      testWidgets('ayar açıkken uygulamanın sitesi internetten doğrulanır', (
        tester,
      ) async {
        settings.settings = verifyOnline();
        final links = FakeAssetLinks({'github.com': approving});
        await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: githubSave,
          assetLinks: links,
        );
        expect(links.asked, ['github.com']);
        await save(tester);
        expect(savedItem().content.urls, ['https://github.com']);
      });

      testWidgets('ayar kapalıyken internete çıkılmaz, site eklenmez', (
        tester,
      ) async {
        final links = FakeAssetLinks({'github.com': approving});
        await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: githubSave,
          assetLinks: links,
        );
        await save(tester);
        expect(links.asked, isEmpty);
        expect(savedItem().content.urls, isEmpty);
      });

      testWidgets('site uygulamayı onaylamıyorsa eklenmez', (tester) async {
        settings.settings = verifyOnline();
        await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: githubSave,
          domains: [AppDomain(host: 'github.com', verified: false)],
          assetLinks: FakeAssetLinks({'github.com': null}),
        );
        expect(find.textContaining('Bağlanacak site'), findsNothing);
        await save(tester);
        expect(savedItem().content.urls, isEmpty);
      });

      testWidgets('web sayfası gösteren uygulamada site eklenmez', (
        tester,
      ) async {
        settings.settings = verifyOnline();
        final links = FakeAssetLinks({'github.com': approving});
        await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: const AutofillTarget(
            packageName: 'com.github.android',
            appLabel: 'GitHub',
            certsSha256: [githubCert],
            inWebView: true,
            save: AutofillSave(username: 'furkan', password: 'yeni-github-1'),
          ),
          domains: [AppDomain(host: 'github.com', verified: true)],
          assetLinks: links,
        );
        await save(tester);
        expect(links.asked, isEmpty);
        expect(savedItem().content.urls, isEmpty);
      });
    });

    testWidgets('Android doğruladıysa liste açılmadan doldurulup bağlanıyor', (
      tester,
    ) async {
      addGithub();
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        domains: [AppDomain(host: 'github.com', verified: true)],
      );

      expect(bridge.filled?.password, 'github-parolasi-20');
      expect(bridge.fillCount, 1);
      final apps = githubItem().content.apps;
      expect(apps.single.packageName, 'com.github.android');
      expect(apps.single.certsSha256, [githubCert]);
    });

    testWidgets('iki hesapta liste açılıyor, seçilen uyarısız bağlanıyor', (
      tester,
    ) async {
      addGithub();
      addGithub(name: 'GitHub iş', user: 'is', id: 21);
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        domains: [AppDomain(host: 'github.com', verified: true)],
      );

      expect(bridge.filled, isNull);
      await tester.tap(find.text('GitHub iş'));
      await tester.pumpAndSettle();

      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(bridge.filled?.password, 'github-parolasi-21');
      expect(githubItem('GitHub iş').content.apps, hasLength(1));
      expect(githubItem().content.apps, isEmpty);
    });

    testWidgets('kullanıcının seçtiği alan adı doğrulanmış sayılmıyor', (
      tester,
    ) async {
      addGithub();
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        domains: [AppDomain(host: 'github.com', verified: false)],
      );

      expect(bridge.filled, isNull);
      expect(find.text('Eşleşen kayıtlar'), findsNothing);
    });

    testWidgets('ayar kapalıyken internete çıkılmıyor', (tester) async {
      addGithub();
      final links = FakeAssetLinks({'github.com': approving});
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: links,
      );

      expect(links.asked, isEmpty);
      expect(bridge.filled, isNull);
    });

    testWidgets('ayar açıkken site onaylıyorsa doldurulup bağlanıyor', (
      tester,
    ) async {
      settings.settings = verifyOnline();
      addGithub();
      final links = FakeAssetLinks({'github.com': approving});
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: links,
      );

      expect(links.asked, ['github.com']);
      expect(bridge.filled?.password, 'github-parolasi-20');
      expect(githubItem().content.apps.single.certsSha256, [githubCert]);
    });

    testWidgets('bağlamadan sonra aynı siteye yeniden sorulmuyor', (
      tester,
    ) async {
      settings.settings = verifyOnline();
      addGithub();
      addGithub(name: 'GitHub iş', user: 'is', id: 21);
      final links = FakeAssetLinks({'github.com': approving});
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: links,
      );

      await tester.tap(find.text('GitHub'));
      await tester.pumpAndSettle();

      expect(bridge.filled?.password, 'github-parolasi-20');
      expect(links.asked, ['github.com']);
    });

    testWidgets('sitenin bir kaydı uygulamaya bağlıysa internete çıkılmıyor', (
      tester,
    ) async {
      settings.settings = verifyOnline();
      addGithub();
      addGithub(name: 'GitHub iş', user: 'is', id: 21);
      final bound = githubItem();
      logins.items[logins.items.indexOf(bound)] = FakeLoginRepository.item(
        bound.content.copyWith(
          apps: [
            LoginApp(
              packageName: 'com.github.android',
              certsSha256: const [githubCert],
            ),
          ],
        ),
        id: 20,
      );
      final links = FakeAssetLinks({'github.com': approving});
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: links,
      );

      expect(links.asked, isEmpty);
      expect(bridge.filled?.password, 'github-parolasi-20');
    });

    testWidgets('bağlama beklenmedik hatayla biterse liste geri geliyor', (
      tester,
    ) async {
      addGithub();
      logins.updateError = StateError('beklenmedik');
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        domains: [AppDomain(host: 'github.com', verified: true)],
      );

      expect(tester.takeException(), isStateError);
      expect(bridge.filled, isNull);
      expect(find.text('GitHub'), findsOneWidget);
    });

    testWidgets('site onaylamazsa eşleşme yok uyarısı', (tester) async {
      settings.settings = verifyOnline();
      addGithub();
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: FakeAssetLinks({'github.com': null}),
      );

      expect(bridge.filled, isNull);
      await searchFor(tester, 'github');
      await tester.tap(find.text('GitHub'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsOneWidget);
    });

    testWidgets('sorgu sürerken doğrulandığı yazıyor', (tester) async {
      settings.settings = verifyOnline();
      addGithub();
      final links = FakeAssetLinks({'github.com': approving})
        ..gate = Completer<void>();
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        assetLinks: links,
        settle: false,
      );
      for (var i = 0; i < 5; i++) {
        await tester.pump();
      }

      expect(find.text('Uygulamanın sitesi doğrulanıyor'), findsOneWidget);
      links.gate!.complete();
      await tester.pumpAndSettle();
      expect(bridge.filled?.password, 'github-parolasi-20');
    });

    testWidgets('uygulamanın web sayfasında uyarı kalıyor, bağlanmıyor', (
      tester,
    ) async {
      settings.settings = verifyOnline();
      addGithub();
      final links = FakeAssetLinks({'github.com': approving});
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.github.android',
          appLabel: 'GitHub',
          certsSha256: [githubCert],
          inWebView: true,
        ),
        domains: [AppDomain(host: 'github.com', verified: true)],
        assetLinks: links,
      );

      expect(bridge.filled, isNull);
      expect(links.asked, isEmpty);
      await searchFor(tester, 'github');
      await tester.tap(find.text('GitHub'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsOneWidget);
      await tester.tap(find.text('Yine de doldur'));
      await tester.pumpAndSettle();
      expect(bridge.filled?.password, 'github-parolasi-20');
      expect(githubItem().content.apps, isEmpty);
    });

    testWidgets('imzası tutmayan bağlı kayıt doğrulanmış sitede de uyarıyor', (
      tester,
    ) async {
      logins.items.add(
        FakeLoginRepository.item(
          LoginContent(
            name: 'GitHub eski',
            username: 'ali',
            password: 'eski',
            urls: const ['https://github.com'],
            apps: [
              LoginApp(
                packageName: 'com.github.android',
                certsSha256: const [cert],
              ),
            ],
          ),
          id: 22,
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: github,
        domains: [AppDomain(host: 'github.com', verified: true)],
      );

      expect(bridge.filled, isNull);
      await searchFor(tester, 'github');
      await tester.tap(find.text('GitHub eski'));
      await tester.pumpAndSettle();
      expect(find.textContaining('sahte'), findsWidgets);
    });

    String approvingFor(String packageName, String certHex) => jsonEncode([
      {
        'relation': ['delegate_permission/common.get_login_creds'],
        'target': {
          'namespace': 'android_app',
          'package_name': packageName,
          'sha256_cert_fingerprints': [
            [
              for (var i = 0; i < certHex.length; i += 2)
                certHex.substring(i, i + 2).toUpperCase(),
            ].join(':'),
          ],
        },
      },
    ]);

    testWidgets(
      'kardeş alt alan adında liste açılır, kullanıcı seçince bağlanır',
      (tester) async {
        const uniApp = AutofillTarget(
          packageName: 'edu.uni.ogrenci',
          appLabel: 'Öğrenci',
          certsSha256: [githubCert],
        );
        logins.items.add(
          FakeLoginRepository.item(
            const LoginContent(
              name: 'Üniversite Portal',
              username: 'ogrenci1',
              password: 'portal-parolasi',
              urls: ['https://portal.uni.edu'],
            ),
            id: 30,
          ),
        );
        final bridge = await pumpAutofill(
          tester,
          status: VaultOpen(service.newSession()),
          target: uniApp,
          domains: [AppDomain(host: 'ogrenci.uni.edu', verified: true)],
        );

        // Doğrudan dolmaz; liste açılır ve kayıt eşleşme olarak görünür.
        expect(bridge.filled, isNull);
        expect(find.text('Üniversite Portal'), findsOneWidget);

        await tester.tap(find.text('Üniversite Portal'));
        await tester.pumpAndSettle();

        expect(find.text('Doldurmadan önce'), findsNothing);
        expect(bridge.filled?.password, 'portal-parolasi');
        final portal = logins.items.firstWhere(
          (i) => i.content.name == 'Üniversite Portal',
        );
        expect(portal.content.apps.single.packageName, 'edu.uni.ogrenci');
        expect(portal.content.apps.single.certsSha256, [githubCert]);
      },
    );

    testWidgets('doğrulanan adın üst alan adında liste açılır', (tester) async {
      const ornekApp = AutofillTarget(
        packageName: 'com.ornek.app',
        appLabel: 'Örnek',
        certsSha256: [githubCert],
      );
      logins.items.add(
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Örnek Site',
            username: 'u',
            password: 'p-ornek',
            urls: ['https://ornek.com'],
          ),
          id: 31,
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: ornekApp,
        domains: [AppDomain(host: 'login.ornek.com', verified: true)],
      );
      expect(bridge.filled, isNull);
      expect(find.text('Örnek Site'), findsOneWidget);
    });

    testWidgets('www doğrulanmış adıyla kök alan adı doğrudan dolar', (
      tester,
    ) async {
      const ornekApp = AutofillTarget(
        packageName: 'com.ornek.app',
        appLabel: 'Örnek',
        certsSha256: [githubCert],
      );
      logins.items.add(
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Örnek Site',
            username: 'u',
            password: 'p-ornek',
            urls: ['https://ornek.com'],
          ),
          id: 31,
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: ornekApp,
        domains: [AppDomain(host: 'www.ornek.com', verified: true)],
      );
      expect(bridge.filled?.password, 'p-ornek');
    });

    testWidgets('joker doğrulanmış adla alt alan adı doğrudan dolar', (
      tester,
    ) async {
      const ornekApp = AutofillTarget(
        packageName: 'com.ornek.app',
        appLabel: 'Örnek',
        certsSha256: [githubCert],
      );
      logins.items.add(
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Örnek Giriş',
            username: 'u',
            password: 'p-giris',
            urls: ['https://giris.ornek.com'],
          ),
          id: 34,
        ),
      );
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: ornekApp,
        domains: [AppDomain(host: '*.ornek.com', verified: true)],
      );
      expect(bridge.filled?.password, 'p-giris');
    });

    testWidgets('çevrimiçi onaylanan kardeş alt alan adında liste açılır, '
        'seçince bağlanır', (tester) async {
      settings.settings = verifyOnline();
      const uniApp = AutofillTarget(
        packageName: 'edu.uni.ogrenci',
        appLabel: 'Öğrenci',
        certsSha256: [githubCert],
      );
      final links = FakeAssetLinks({
        'ogrenci.uni.edu': approvingFor('edu.uni.ogrenci', githubCert),
      });
      logins.items.add(
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Üniversite Portal',
            username: 'ogrenci1',
            password: 'portal-parolasi',
            urls: ['https://portal.uni.edu'],
          ),
          id: 32,
        ),
      );

      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: uniApp,
        domains: [AppDomain(host: 'ogrenci.uni.edu', verified: false)],
        assetLinks: links,
      );
      expect(links.asked, ['ogrenci.uni.edu']);
      expect(bridge.filled, isNull);
      expect(find.text('Üniversite Portal'), findsOneWidget);

      await tester.tap(find.text('Üniversite Portal'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(bridge.filled?.password, 'portal-parolasi');
      final portal = logins.items.firstWhere(
        (i) => i.content.name == 'Üniversite Portal',
      );
      expect(portal.content.apps.single.packageName, 'edu.uni.ogrenci');
    });

    testWidgets('çevrimiçi onaylanan adın alt alan adı doğrudan dolar', (
      tester,
    ) async {
      settings.settings = verifyOnline();
      const uniApp = AutofillTarget(
        packageName: 'edu.uni.ogrenci',
        appLabel: 'Öğrenci',
        certsSha256: [githubCert],
      );
      logins.items.add(
        FakeLoginRepository.item(
          const LoginContent(
            name: 'Öğrenci Giriş',
            username: 'ogrenci2',
            password: 'ogrenci-parolasi',
            urls: ['https://giris.ogrenci.uni.edu'],
          ),
          id: 33,
        ),
      );
      final links = FakeAssetLinks({
        'ogrenci.uni.edu': approvingFor('edu.uni.ogrenci', githubCert),
      });
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: uniApp,
        domains: [AppDomain(host: 'ogrenci.uni.edu', verified: false)],
        assetLinks: links,
      );
      expect(links.asked, ['ogrenci.uni.edu']);
      expect(bridge.filled?.password, 'ogrenci-parolasi');
      final sub = logins.items.firstWhere(
        (i) => i.content.name == 'Öğrenci Giriş',
      );
      expect(sub.content.apps.single.packageName, 'edu.uni.ogrenci');
    });
  });

  group('uyarılar', () {
    testWidgets('eşleşmeyen kayıtta uyarı; vazgeçince doldurulmuyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();

      expect(find.text('Doldurmadan önce'), findsOneWidget);
      expect(
        find.textContaining('Örnek Giriş uygulamasına bağlı değil'),
        findsOneWidget,
      );
      expect(
        find.textContaining('Paket: io.github.aaudraa.ornekgiris'),
        findsOneWidget,
      );
      expect(find.textContaining('İmza (SHA-256): CC:CC:CC'), findsOneWidget);

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(bridge.filled, isNull);
      expect(find.text('Banka'), findsOneWidget);
    });

    testWidgets('geri tuşu uyarıdan listeye döner, pencereyi kapatmaz', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsOneWidget);

      final handled = await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(handled, isTrue, reason: 'geri tuşu etkinliği kapatmamalı');
      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(find.text('Banka'), findsOneWidget);
      expect(bridge.filled, isNull);
      expect(bridge.cancelled, isFalse);

      // Listeden yeniden seçilebiliyor.
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsOneWidget);
    });

    testWidgets('onaylanınca dolduruluyor, bağlanmadan', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yine de doldur'));
      await tester.pumpAndSettle();

      expect(bridge.filled?.password, 'banka-parolasi');
      final banka = logins.items.firstWhere((i) => i.content.name == 'Banka');
      expect(banka.content.apps, isEmpty);
    });

    testWidgets('istenirse uygulama kayda bağlanıyor', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Uygulamayı bu kayda bağla'));
      await tester.pump();
      await tester.tap(find.text('Yine de doldur'));
      await tester.pumpAndSettle();

      expect(bridge.filled?.password, 'banka-parolasi');
      final banka = logins.items.firstWhere((i) => i.content.name == 'Banka');
      expect(banka.content.apps.single.packageName, app.packageName);
      expect(banka.content.apps.single.certsSha256, [cert]);
    });

    testWidgets('imzası tutmayan uygulamada sahte uyarısı, bağlama yok', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [
            'dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd',
          ],
        ),
      );

      await tester.tap(find.text('Örnek hesap'));
      await tester.pumpAndSettle();

      expect(find.text('Bu uygulama sahte olabilir'), findsOneWidget);
      expect(find.text('Uygulamayı bu kayda bağla'), findsNothing);
      // Tehlikeli seçenek turuncu ana düğme gibi görünmemeli.
      final fill = find.widgetWithText(FilledButton, 'Yine de doldur');
      final error = Theme.of(tester.element(fill)).colorScheme.error;
      final material = tester.widget<Material>(
        find.descendant(of: fill, matching: find.byType(Material)).first,
      );
      expect(material.color, error);
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(bridge.filled, isNull);
    });

    testWidgets('WebView ve şifresiz bağlantı uyarıları', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          untrustedWebDomain: 'banka.example.com',
        ),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('kendini banka.example.com olarak tanıtıyor'),
        findsOneWidget,
      );
    });

    testWidgets('alan adı bildirmeyen WebView uyarısı', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          inWebView: true,
        ),
      );

      await searchFor(tester, 'banka');
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('sayfanın kime ait olduğunu doğrulayamaz'),
        findsOneWidget,
      );
    });

    testWidgets('http sayfasında eşleşen kayıt da uyarılıyor', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.android.chrome',
          webDomain: 'banka.example.com',
          webScheme: 'http',
        ),
      );

      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Bağlantı şifresiz (http)'), findsOneWidget);
      expect(find.textContaining('kaydedilmemiş'), findsNothing);
      expect(find.textContaining('Paket:'), findsNothing);
    });
  });

  group('yarım pencere', () {
    Finder inFrame(Finder finder) =>
        find.descendant(of: find.byType(AutofillSheetFrame), matching: finder);

    testWidgets('pencere alttan yaylanarak açılır', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        settle: false,
      );
      double shownFrom() => tester
          .widget<FractionalTranslation>(
            find
                .descendant(
                  of: find.byType(AutofillSheetFrame),
                  matching: find.byType(FractionalTranslation),
                )
                .first,
          )
          .translation
          .dy;
      expect(shownFrom(), closeTo(1, 0.01));
      await tester.pump();
      await tester.pump(KkMotion.panelOpen ~/ 8);
      expect(shownFrom(), greaterThan(0));
      expect(shownFrom(), lessThan(1));
      await tester.pumpAndSettle();
      expect(shownFrom(), 0);
    });

    testWidgets('kilit ekranı pencerenin içinde', (tester) async {
      await pumpAutofill(tester, status: VaultLocked(service.header));

      expect(inFrame(find.byType(TextField)), findsOneWidget);
      expect(inFrame(find.text('Aç')), findsOneWidget);
    });

    testWidgets('seçim penceresi yalnızca eşleşenleri ve arama kutusunu '
        'gösterir; aramaya dokununca bütün kayıtlarda arar', (tester) async {
      await pumpAutofill(tester, status: VaultOpen(service.newSession()));

      expect(inFrame(find.text('Örnek hesap')), findsOneWidget);
      expect(inFrame(find.text('Yedek hesap')), findsOneWidget);
      expect(find.text('Banka'), findsNothing);
      expect(find.text('Posta'), findsNothing);

      await tester.tap(find.widgetWithText(TextField, 'Başka bir kayıt ara'));
      await tester.pumpAndSettle();
      expect(inFrame(find.text('Banka')), findsOneWidget);
      expect(inFrame(find.text('Posta')), findsOneWidget);
    });

    testWidgets('zemine dokunmak iptal eder', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.tapAt(const Offset(10, 10));
      await tester.pump();

      expect(bridge.cancelled, isTrue);
      expect(bridge.filled, isNull);
    });

    testWidgets('aşağı kaydırmak iptal eder', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      await tester.fling(
        find.byKey(AutofillSheetFrame.handleKey),
        const Offset(0, 300),
        1000,
      );
      await tester.pump();

      expect(bridge.cancelled, isTrue);
      expect(bridge.filled, isNull);
    });

    testWidgets('pencere arkadaki uygulamayı bulanıklaştırmıyor', (
      tester,
    ) async {
      await pumpAutofill(tester, status: VaultOpen(service.newSession()));
      expect(find.byType(BackdropFilter), findsNothing);
    });

    testWidgets('başlıkta logo ve eşleşme sayısı var', (tester) async {
      await pumpAutofill(tester, status: VaultOpen(service.newSession()));
      expect(inFrame(find.byType(KeyKeyLogo)), findsOneWidget);
      expect(inFrame(find.text('2 eşleşme')), findsOneWidget);
    });

    testWidgets('tutamaç biraz çekilip bırakılınca pencere yerine dönüyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );
      final handle = find.byKey(AutofillSheetFrame.handleKey);
      final start = tester.getTopLeft(handle).dy;

      final gesture = await tester.startGesture(tester.getCenter(handle));
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 100));
      }
      // Pencere parmağı izliyor.
      expect(tester.getTopLeft(handle).dy, greaterThan(start + 30));
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(tester.getTopLeft(handle).dy, start);
      expect(bridge.cancelled, isFalse);
    });

    testWidgets('yarıdan fazla çekince pencere kapanıyor', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );
      final handle = find.byKey(AutofillSheetFrame.handleKey);
      final sheetHeight =
          tester.getSize(find.byType(AutofillSheetFrame)).height -
          tester.getTopLeft(handle).dy;

      final gesture = await tester.startGesture(tester.getCenter(handle));
      final steps = (sheetHeight * 0.6 / 10).ceil();
      for (var i = 0; i < steps; i++) {
        await gesture.moveBy(const Offset(0, 10));
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(milliseconds: 300));
      await gesture.up();
      await tester.pumpAndSettle();

      expect(bridge.cancelled, isTrue);
      expect(bridge.filled, isNull);
    });

    testWidgets('uyarı ve onay pencerenin içinde', (tester) async {
      await pumpAutofill(tester, status: VaultOpen(service.newSession()));

      await tester.enterText(
        find.widgetWithText(TextField, 'Başka bir kayıt ara'),
        'banka',
      );
      await tester.pump();
      await tester.tap(find.text('Banka'));
      await tester.pumpAndSettle();

      expect(inFrame(find.text('Doldurmadan önce')), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(Dialog), findsNothing);
    });

    testWidgets('kaydetme ekranı da pencerenin içinde', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
        ),
      );

      expect(inFrame(find.widgetWithText(FilledButton, 'Kaydet')), findsOne);
    });
  });

  group('kaydetme', () {
    const saveApp = AutofillTarget(
      packageName: 'io.github.aaudraa.ornekgiris',
      appLabel: 'Örnek Giriş',
      certsSha256: [cert],
      save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
    );

    LoginItem? saved(String username) {
      for (final item in logins.items) {
        if (item.content.username == username) return item;
      }
      return null;
    }

    testWidgets('kilitliyken yalnızca hedef görünüyor, değer görünmüyor', (
      tester,
    ) async {
      await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
        target: saveApp,
      );

      expect(find.text('Örnek Giriş için kaydet'), findsOneWidget);
      expect(find.text('ayse'), findsNothing);
      expect(find.text('Örnek hesap'), findsNothing);
    });

    testWidgets('yeni kayıt uygulamaya bağlanıyor ve kasa kilitleniyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
        target: saveApp,
      );
      await tester.enterText(
        find.byType(TextField),
        FakeVaultService.correctPassword,
      );
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(find.text("KeyKey'e kaydet"), findsOneWidget);
      expect(find.text('Bağlanacak uygulama: Örnek Giriş'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      final item = saved('ayse');
      expect(item, isNotNull);
      expect(item!.content.name, 'Örnek Giriş');
      expect(item.content.password, 'yeni-parola-1');
      expect(item.content.urls, isEmpty);
      expect(item.content.apps, [
        LoginApp(packageName: saveApp.packageName, certsSha256: const [cert]),
      ]);
      expect(bridge.cancelled, isTrue);
      expect(bridge.filled, isNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AutofillHome)),
      );
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
      expect(find.text('KeyKey kilitli'), findsNothing);
    });

    testWidgets('düzenlenen değerler kaydediliyor', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: saveApp,
      );

      await tester.enterText(find.widgetWithText(TextField, 'Ad'), 'İş');
      await tester.enterText(
        find.widgetWithText(TextField, 'Kullanıcı adı'),
        'ayse.k',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      expect(saved('ayse.k')?.content.name, 'İş');
      expect(saved('ayse'), isNull);
    });

    testWidgets('tarayıcıda site adresi bağlanıyor', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.android.chrome',
          certsSha256: [cert],
          webDomain: 'www.yeni.example.com',
          webScheme: 'https',
          save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
        ),
      );

      expect(
        find.text('Bağlanacak site: https://www.yeni.example.com'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      final item = saved('ayse')!;
      expect(item.content.name, 'yeni.example.com');
      expect(item.content.urls, ['https://www.yeni.example.com']);
      expect(item.content.apps, isEmpty);
    });

    testWidgets('WebView sayfası değil, uygulama bağlanıyor', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          untrustedWebDomain: 'banka.example.com',
          save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
        ),
      );

      expect(find.textContaining('web sayfası gösteriyor'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      final item = saved('ayse')!;
      expect(item.content.urls, isEmpty);
      expect(item.content.apps.single.packageName, saveApp.packageName);
    });

    testWidgets('imzası okunamayan uygulama bağlanmıyor ve söyleniyor', (
      tester,
    ) async {
      // Android uygulamayı KeyKey'e göstermezse ad ve imza gelmez.
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'com.ornek.yeni',
          untrustedWebDomain: 'banka.example.com',
          save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
        ),
      );

      expect(
        find.textContaining('com.ornek.yeni uygulaması doğrulanamadığı için'),
        findsOneWidget,
      );
      expect(find.textContaining('web sayfası gösteriyor'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      final item = saved('ayse')!;
      expect(item.content.name, 'com.ornek.yeni');
      expect(item.content.apps, isEmpty);
      expect(item.content.urls, isEmpty);
    });

    testWidgets('aynı kullanıcı adlı kaydın parolası güncellenebiliyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          save: AutofillSave(username: 'veli', password: 'degisen-parola'),
        ),
      );

      expect(find.textContaining('Örnek hesap kaydında'), findsOneWidget);
      await tester.tap(find.text('Parolasını güncelle'));
      await tester.pumpAndSettle();

      final item = saved('veli')!;
      expect(item.content.password, 'degisen-parola');
      expect(item.content.passwordHistory.single.password, 'ornek-parolasi');
      expect(logins.items, hasLength(4));
      expect(bridge.cancelled, isTrue);
    });

    testWidgets('kayıt zaten varsa bunu söylüyor', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          save: AutofillSave(username: 'veli', password: 'ornek-parolasi'),
        ),
      );

      expect(
        find.text('Bu giriş Örnek hesap kaydında zaten var.'),
        findsOneWidget,
      );
      expect(find.text('Parolasını güncelle'), findsNothing);
    });

    testWidgets('köprü kapatırken hata verirse bildirilip yeniden deneniyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: saveApp,
      );
      bridge.failCancel = true;

      final errors = await captureErrors(() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
        await tester.pumpAndSettle();
      });

      expect(errors, hasLength(2));
      expect(
        errors.map((details) => details.library),
        everyElement('KeyKey doldurma'),
      );
      expect(errors.map((details) => details.exception), [
        'PlatformException: iptal-edilemedi',
        'PlatformException: iptal-edilemedi',
      ]);
      expect(bridge.cancelCalls, 2);
      expect(saved('ayse'), isNotNull);
      final container = ProviderScope.containerOf(
        tester.element(find.byType(AutofillHome)),
      );
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    });

    testWidgets('eşleşmeyen kaydın parolası önerilmiyor', (tester) async {
      // "Posta" kaydının kullanıcı adı aynı ama uygulamaya bağlı değil.
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          save: AutofillSave(username: 'ali', password: 'baska'),
        ),
      );

      expect(find.text('Parolasını güncelle'), findsNothing);
    });
  });

  group('kart', () {
    const cardApp = AutofillTarget(
      packageName: 'io.github.aaudraa.ornekgiris',
      appLabel: 'Örnek Giriş',
      certsSha256: [cert],
      forCard: true,
    );
    const cardSite = AutofillTarget(
      packageName: 'com.android.chrome',
      appLabel: 'Chrome',
      webDomain: 'odeme.example.com',
      webScheme: 'https',
      forCard: true,
    );
    const insecureSite = AutofillTarget(
      packageName: 'com.android.chrome',
      appLabel: 'Chrome',
      webDomain: 'odeme.example.com',
      webScheme: 'http',
      forCard: true,
    );

    Future<FakeAutofillBridge> pumpOpen(
      WidgetTester tester, {
      AutofillTarget target = cardApp,
    }) => pumpAutofill(
      tester,
      status: VaultOpen(service.newSession()),
      target: target,
    );

    VaultStatus vaultStatus(WidgetTester tester) =>
        ProviderScope.containerOf(tester.element(find.byType(AutofillHome)))
            .read(vaultControllerProvider);

    testWidgets('kilitliyken alt başlık kart için, kart adı görünmüyor', (
      tester,
    ) async {
      await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
        target: cardApp,
      );

      expect(find.text('Örnek Giriş için kart'), findsOneWidget);
      expect(find.text('Örnek kart'), findsNothing);
    });

    testWidgets('kartlar listeleniyor, parolalar ve çöpteki kart yok', (
      tester,
    ) async {
      await pumpOpen(tester);

      expect(find.text('Örnek Giriş için kart'), findsOneWidget);
      expect(find.text('Örnek kart'), findsOneWidget);
      expect(find.text('Mastercard •••• 4444'), findsWidgets);
      expect(find.text('Eski kart'), findsNothing);
      expect(find.text('Banka'), findsNothing);
      expect(find.text('Örnek hesap'), findsNothing);
      // Tam numara listede yok.
      expect(find.textContaining('4111111111111111'), findsNothing);
    });

    testWidgets('kasada kart yoksa söyleniyor', (tester) async {
      cards.items.clear();
      final bridge = await pumpOpen(tester);

      expect(
        find.text(
          "Kasada henüz kart yok. Kartı KeyKey'de Kartlar sekmesinden "
          'ekleyebilirsin.',
        ),
        findsOneWidget,
      );
      expect(bridge.fillCount, 0);
    });

    testWidgets('arama kart sahibini buluyor, numarayı bulmuyor', (
      tester,
    ) async {
      await pumpOpen(tester);

      await tester.enterText(
        find.widgetWithText(TextField, 'Kart ara'),
        'deneme',
      );
      await tester.pumpAndSettle();
      expect(find.text('Örnek kart'), findsOneWidget);
      expect(find.text('Mastercard •••• 4444'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Kart ara'),
        '4111',
      );
      await tester.pumpAndSettle();
      expect(find.text('Örnek kart'), findsNothing);
    });

    testWidgets('kart seçilince değerler veriliyor ve kasa kilitleniyor', (
      tester,
    ) async {
      final bridge = await pumpOpen(tester);

      await tester.tap(find.text('Örnek kart'));
      await tester.pumpAndSettle();

      final card = bridge.card!;
      expect(card.number, '4111111111111111');
      expect(card.cardholder, 'DENEME KİŞİ');
      expect(card.expMonth, 12);
      expect(card.expYear, 2028);
      expect(card.securityCode, '123');
      expect(bridge.notice, 'Örnek kart dolduruldu');
      expect(bridge.filled, isNull);
      expect(bridge.fillCount, 1);
      expect(vaultStatus(tester), isA<VaultLocked>());
      expect(recents.saved.vault, hasLength(1));
      // Kart doldurmada panoya hiçbir şey kopyalanmaz.
      expect(clipboard.copied, isEmpty);
    });

    testWidgets(
      'kart köprüsü hata verirse bildiriliyor ve pencere kapatılıyor',
      (tester) async {
        final bridge = await pumpOpen(tester);
        bridge.failCard = true;

        final errors = await captureErrors(() async {
          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();
        });

        expect(errors, hasLength(1));
        expect(errors.single.library, 'KeyKey doldurma');
        expect(
          errors.single.exception,
          'PlatformException: kart-doldurulamadi',
        );
        for (final secret in [
          '4111111111111111',
          'gizli-mesaj',
          'gizli-ayrinti',
        ]) {
          expect(
            '${errors.single.exception}',
            isNot(contains(secret)),
            reason: secret,
          );
        }
        expect(bridge.cancelled, isTrue);
        expect(vaultStatus(tester), isA<VaultLocked>());
        expect(find.byType(AutofillSheetFrame), findsNothing);
      },
    );

    testWidgets(
      'kart doldurma ve iptal de hata verirse ikisi de bildiriliyor',
      (tester) async {
        final bridge = await pumpOpen(tester);
        bridge
          ..failCard = true
          ..failCancel = true;

        final errors = await captureErrors(() async {
          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();
        });

        expect(errors, hasLength(2));
        expect(
          errors.map((details) => details.library),
          everyElement('KeyKey doldurma'),
        );
        expect(errors.map((details) => details.exception), [
          'PlatformException: kart-doldurulamadi',
          'PlatformException: iptal-edilemedi',
        ]);
        expect(bridge.cancelCalls, 1);
        expect(bridge.cancelled, isFalse);
        expect(find.byType(AutofillSheetFrame), findsNothing);
      },
    );

    testWidgets('adsız kartın bildiriminde marka ve son dört hane', (
      tester,
    ) async {
      final bridge = await pumpOpen(tester);

      await tester.tap(find.text('Mastercard •••• 4444').first);
      await tester.pumpAndSettle();

      expect(bridge.notice, 'Mastercard •••• 4444 dolduruldu');
      expect(bridge.card!.expMonth, isNull);
    });

    testWidgets('https sitede uyarı yok', (tester) async {
      final bridge = await pumpOpen(tester, target: cardSite);

      expect(find.text('odeme.example.com için kart'), findsOneWidget);
      await tester.tap(find.text('Örnek kart'));
      await tester.pumpAndSettle();

      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(bridge.card, isNotNull);
    });

    testWidgets('http sitede önce uyarı; vazgeçilirse doldurulmuyor', (
      tester,
    ) async {
      final bridge = await pumpOpen(tester, target: insecureSite);

      await tester.tap(find.text('Örnek kart'));
      await tester.pumpAndSettle();
      expect(find.text('Doldurmadan önce'), findsOneWidget);
      expect(
        find.text('Bağlantı şifresiz (http). Kart bilgileri ağda açık gider.'),
        findsOneWidget,
      );
      expect(find.text('Seçilen kart: Örnek kart'), findsOneWidget);

      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();
      expect(bridge.card, isNull);
      expect(find.text('Örnek kart'), findsOneWidget);
      expect(vaultStatus(tester), isA<VaultOpen>());
    });

    testWidgets('http sitede geri tuşu uyarıdan listeye döner', (tester) async {
      final bridge = await pumpOpen(tester, target: insecureSite);

      await tester.tap(find.text('Örnek kart'));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      expect(find.text('Doldurmadan önce'), findsNothing);
      expect(find.text('Örnek kart'), findsOneWidget);
      expect(bridge.card, isNull);
      expect(bridge.cancelled, isFalse);
    });

    testWidgets('http sitede onaylanırsa dolduruluyor', (tester) async {
      final bridge = await pumpOpen(tester, target: insecureSite);

      await tester.tap(find.text('Örnek kart'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yine de doldur'));
      await tester.pumpAndSettle();

      expect(bridge.card!.number, '4111111111111111');
      expect(vaultStatus(tester), isA<VaultLocked>());
    });

    testWidgets('giriş isteğinde kart listesi açılmıyor', (tester) async {
      await pumpAutofill(tester, status: VaultOpen(service.newSession()));

      expect(find.text('Örnek kart'), findsNothing);
      expect(find.text('Örnek hesap'), findsOneWidget);
    });

    group('adsız kart kutusu sorusu', () {
      const unlabeledApp = AutofillTarget(
        packageName: 'io.github.aaudraa.ornekgiris',
        appLabel: 'Örnek Giriş',
        certsSha256: [cert],
        forCard: true,
        cardFieldCount: 3,
        tappedCardField: 2,
      );
      const twoBoxApp = AutofillTarget(
        packageName: 'io.github.aaudraa.ornekgiris',
        appLabel: 'Örnek Giriş',
        certsSha256: [cert],
        forCard: true,
        cardFieldCount: 2,
        tappedCardField: 0,
      );
      const insecureUnlabeled = AutofillTarget(
        packageName: 'com.android.chrome',
        appLabel: 'Chrome',
        webDomain: 'odeme.example.com',
        webScheme: 'http',
        forCard: true,
        cardFieldCount: 3,
        tappedCardField: 2,
      );

      testWidgets('hedefsiz istekte soru çıkmıyor', (tester) async {
        final bridge = await pumpOpen(tester);

        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();

        expect(find.text('Dokunduğun kutu hangisi?'), findsNothing);
        expect(bridge.card, isNotNull);
        expect(bridge.cardField, isNull);
        expect(bridge.cardOtherField, isNull);
      });

      testWidgets(
        'numara seçilince ikinci sorudan isim kutusu da dolduruluyor',
        (tester) async {
          final bridge = await pumpOpen(tester, target: unlabeledApp);

          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();

          expect(find.text('Dokunduğun kutu hangisi?'), findsOneWidget);
          expect(
            find.text(
              'Bu uygulama kutuların adını bildirmiyor. KeyKey yanlış yere '
              'yazmasın diye soruyor.',
            ),
            findsOneWidget,
          );
          expect(find.text('Seçilen kart: Örnek kart'), findsOneWidget);
          expect(bridge.card, isNull);

          await tester.tap(find.text('Kart numarası'));
          await tester.pumpAndSettle();

          expect(
            find.text('Kart üzerindeki isim hangi kutuda?'),
            findsOneWidget,
          );
          expect(find.text('1. kutu'), findsOneWidget);
          expect(find.text('2. kutu'), findsOneWidget);
          expect(find.text('3. kutu'), findsNothing);
          expect(find.text('Kart numarası'), findsOneWidget);
          expect(find.text('Yalnızca bunu doldur'), findsOneWidget);
          expect(find.bySemanticsLabel('3 kutudan 1. kutu'), findsOneWidget);
          expect(find.bySemanticsLabel('3 kutudan 2. kutu'), findsOneWidget);
          expect(
            find.bySemanticsLabel('3 kutudan 3. kutu, Kart numarası'),
            findsOneWidget,
          );
          expect(bridge.card, isNull);

          // Dokunulan dolu kutuya basmak hiçbir şey yapmaz.
          await tester.tap(find.text('Kart numarası'));
          await tester.pumpAndSettle();
          expect(bridge.card, isNull);

          await tester.tap(find.text('2. kutu'));
          await tester.pumpAndSettle();

          expect(bridge.card!.number, '4111111111111111');
          expect(bridge.card!.cardholder, 'DENEME KİŞİ');
          expect(bridge.cardField, CardFieldChoice.number);
          expect(bridge.cardOtherField, 1);
          expect(bridge.notice, 'Örnek kart dolduruldu');
          expect(vaultStatus(tester), isA<VaultLocked>());
        },
      );

      testWidgets(
        'isim seçilince ikinci sorudan numara kutusu da dolduruluyor',
        (tester) async {
          final bridge = await pumpOpen(tester, target: unlabeledApp);

          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Kart üzerindeki isim'));
          await tester.pumpAndSettle();

          expect(find.text('Kart numarası hangi kutuda?'), findsOneWidget);
          expect(find.text('1. kutu'), findsOneWidget);
          expect(find.text('2. kutu'), findsOneWidget);
          expect(find.text('Kart üzerindeki isim'), findsOneWidget);
          expect(
            find.bySemanticsLabel('3 kutudan 3. kutu, Kart üzerindeki isim'),
            findsOneWidget,
          );
          expect(bridge.card, isNull);

          await tester.tap(find.text('1. kutu'));
          await tester.pumpAndSettle();

          expect(bridge.card!.cardholder, 'DENEME KİŞİ');
          expect(bridge.card!.number, '4111111111111111');
          expect(bridge.cardField, CardFieldChoice.holder);
          expect(bridge.cardOtherField, 0);
          expect(vaultStatus(tester), isA<VaultLocked>());
        },
      );

      testWidgets('yalnızca bunu doldur öteki kutuyu boş bırakıyor', (
        tester,
      ) async {
        final bridge = await pumpOpen(tester, target: unlabeledApp);

        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart numarası'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yalnızca bunu doldur'));
        await tester.pumpAndSettle();

        expect(bridge.card!.number, '4111111111111111');
        expect(bridge.cardField, CardFieldChoice.number);
        expect(bridge.cardOtherField, isNull);
        expect(bridge.fillCount, 1);
        expect(vaultStatus(tester), isA<VaultLocked>());
      });

      testWidgets('iki geniş kutu olsa da ikinci soru soruluyor', (
        tester,
      ) async {
        final bridge = await pumpOpen(tester, target: twoBoxApp);

        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart numarası'));
        await tester.pumpAndSettle();

        expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsOneWidget);
        expect(find.text('1. kutu'), findsNothing);
        expect(find.text('2. kutu'), findsOneWidget);
        expect(find.bySemanticsLabel('2 kutudan 2. kutu'), findsOneWidget);
        expect(bridge.card, isNull);

        await tester.tap(find.text('2. kutu'));
        await tester.pumpAndSettle();

        expect(bridge.cardField, CardFieldChoice.number);
        expect(bridge.cardOtherField, 1);
      });

      testWidgets('geri düğmesi ve geri tuşu ikinci sorudan birinciye, '
          'oradan listeye döner', (tester) async {
        final bridge = await pumpOpen(tester, target: unlabeledApp);

        // Ekrandaki Geri düğmeleri: 2. soru -> 1. soru -> kart listesi.
        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart numarası'));
        await tester.pumpAndSettle();
        expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsOneWidget);

        await tester.ensureVisible(find.text('Geri'));
        await tester.tap(find.text('Geri'));
        await tester.pumpAndSettle();
        expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsNothing);
        expect(find.text('Dokunduğun kutu hangisi?'), findsOneWidget);
        expect(bridge.card, isNull);
        expect(bridge.cancelled, isFalse);

        await tester.ensureVisible(find.text('Geri'));
        await tester.tap(find.text('Geri'));
        await tester.pumpAndSettle();
        expect(find.text('Dokunduğun kutu hangisi?'), findsNothing);
        expect(find.text('Örnek kart'), findsOneWidget);
        expect(bridge.card, isNull);
        expect(bridge.cancelled, isFalse);
        expect(vaultStatus(tester), isA<VaultOpen>());

        // Sistem geri tuşuyla zincir: 2. soru -> 1. soru -> kart listesi.
        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart üzerindeki isim'));
        await tester.pumpAndSettle();
        expect(find.text('Kart numarası hangi kutuda?'), findsOneWidget);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Kart numarası hangi kutuda?'), findsNothing);
        expect(find.text('Dokunduğun kutu hangisi?'), findsOneWidget);
        expect(bridge.card, isNull);
        expect(bridge.cancelled, isFalse);

        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Dokunduğun kutu hangisi?'), findsNothing);
        expect(find.text('Örnek kart'), findsOneWidget);
        expect(bridge.card, isNull);
        expect(bridge.cancelled, isFalse);
        expect(vaultStatus(tester), isA<VaultOpen>());
      });

      testWidgets(
        'kart sahibinin adı boşsa isim düğmesi kapalı ve ikinci soru sorulmaz',
        (tester) async {
          final bridge = await pumpOpen(tester, target: unlabeledApp);

          await tester.tap(find.text('Mastercard •••• 4444').first);
          await tester.pumpAndSettle();

          final holderButton = tester.widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, 'Kart üzerindeki isim'),
          );
          expect(holderButton.onPressed, isNull);

          await tester.tap(find.text('Kart üzerindeki isim'));
          await tester.pumpAndSettle();
          expect(bridge.card, isNull);

          await tester.tap(find.text('Kart numarası'));
          await tester.pumpAndSettle();
          expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsNothing);
          expect(bridge.card!.number, '5555555555554444');
          expect(bridge.cardField, CardFieldChoice.number);
          expect(bridge.cardOtherField, isNull);
        },
      );

      testWidgets('http uyarısı onaylandıktan sonra kutu soruları çıkıyor', (
        tester,
      ) async {
        final bridge = await pumpOpen(tester, target: insecureUnlabeled);

        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        expect(find.text('Doldurmadan önce'), findsOneWidget);
        expect(find.text('Dokunduğun kutu hangisi?'), findsNothing);

        await tester.tap(find.text('Yine de doldur'));
        await tester.pumpAndSettle();
        expect(find.text('Doldurmadan önce'), findsNothing);
        expect(find.text('Dokunduğun kutu hangisi?'), findsOneWidget);
        expect(bridge.card, isNull);

        await tester.tap(find.text('Kart numarası'));
        await tester.pumpAndSettle();
        expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsOneWidget);
        expect(bridge.card, isNull);

        await tester.tap(find.text('2. kutu'));
        await tester.pumpAndSettle();
        expect(bridge.card!.number, '4111111111111111');
        expect(bridge.cardField, CardFieldChoice.number);
        expect(bridge.cardOtherField, 1);
        expect(vaultStatus(tester), isA<VaultLocked>());
      });

      testWidgets('birinci soruda doldurma sürerken geri ve perde yok sayılır, '
          'bir kez dolar', (tester) async {
        final slow = SlowRecentRecordsStore();
        recents = slow;
        final bridge = await pumpOpen(tester, target: unlabeledApp);

        // Adı boş kart birinci sorudan doğrudan doldurur.
        await tester.tap(find.text('Mastercard •••• 4444').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart numarası'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Doldurma sürerken soru düğmeleri ve Geri düğmesi pasif.
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Kart numarası'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Kart üzerindeki isim'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Geri'))
              .onPressed,
          isNull,
        );

        // Geri tuşu, ekrandaki Geri düğmesi ve perdeden kapatma yok sayılır.
        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.tap(find.text('Geri'));
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();

        expect(find.text('Dokunduğun kutu hangisi?'), findsOneWidget);
        expect(bridge.cancelled, isFalse);

        slow.release();
        await tester.pumpAndSettle();

        expect(bridge.fillCount, 1);
        expect(bridge.cancelled, isFalse);
        expect(bridge.cardField, CardFieldChoice.number);
        expect(bridge.cardOtherField, isNull);
      });

      testWidgets('ikinci soruda doldurma sürerken her şey pasif, '
          'geri ve perde yok sayılır', (tester) async {
        final slow = SlowRecentRecordsStore();
        recents = slow;
        final bridge = await pumpOpen(tester, target: unlabeledApp);

        await tester.tap(find.text('Örnek kart'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Kart numarası'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2. kutu'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 50));

        // Kutu düğmeleri, Yalnızca bunu doldur ve Geri pasif.
        expect(
          tester
              .widget<InkWell>(
                find.ancestor(
                  of: find.text('1. kutu'),
                  matching: find.byType(InkWell),
                ),
              )
              .onTap,
          isNull,
        );
        expect(
          tester
              .widget<InkWell>(
                find.ancestor(
                  of: find.text('2. kutu'),
                  matching: find.byType(InkWell),
                ),
              )
              .onTap,
          isNull,
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.widgetWithText(OutlinedButton, 'Yalnızca bunu doldur'),
              )
              .onPressed,
          isNull,
        );
        expect(
          tester
              .widget<TextButton>(find.widgetWithText(TextButton, 'Geri'))
              .onPressed,
          isNull,
        );

        await tester.binding.handlePopRoute();
        await tester.pump();
        await tester.ensureVisible(find.text('Geri'));
        await tester.tap(find.text('Geri'));
        await tester.pump();
        await tester.tapAt(const Offset(10, 10));
        await tester.pump();

        expect(find.text('Kart üzerindeki isim hangi kutuda?'), findsOneWidget);
        expect(bridge.cancelled, isFalse);

        slow.release();
        await tester.pumpAndSettle();

        expect(bridge.fillCount, 1);
        expect(bridge.cancelled, isFalse);
        expect(bridge.cardField, CardFieldChoice.number);
        expect(bridge.cardOtherField, 1);
      });

      testWidgets(
        'ikinci soruda kutu düğmesine çift dokunma yalnızca bir kez doldurur',
        (tester) async {
          final slow = SlowRecentRecordsStore();
          recents = slow;
          final bridge = await pumpOpen(tester, target: unlabeledApp);

          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Kart numarası'));
          await tester.pumpAndSettle();

          // İkinci dokunuş aynı karede, üçüncüsü pasif düğme çizildikten sonra.
          await tester.tap(find.text('2. kutu'));
          await tester.tap(find.text('1. kutu'));
          await tester.pump();
          await tester.tap(find.text('2. kutu'));
          await tester.pump(const Duration(milliseconds: 50));

          slow.release();
          await tester.pumpAndSettle();

          expect(bridge.fillCount, 1);
          expect(bridge.cancelled, isFalse);
          expect(bridge.cardField, CardFieldChoice.number);
          expect(bridge.cardOtherField, 1);
        },
      );

      testWidgets(
        'yalnızca bunu doldur düğmesine çift dokunma yalnızca bir kez doldurur',
        (tester) async {
          final slow = SlowRecentRecordsStore();
          recents = slow;
          final bridge = await pumpOpen(tester, target: unlabeledApp);

          await tester.tap(find.text('Örnek kart'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Kart numarası'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Yalnızca bunu doldur'));
          await tester.tap(find.text('Yalnızca bunu doldur'));
          await tester.pump();
          await tester.tap(find.text('Yalnızca bunu doldur'));
          await tester.pump(const Duration(milliseconds: 50));

          slow.release();
          await tester.pumpAndSettle();

          expect(bridge.fillCount, 1);
          expect(bridge.cancelled, isFalse);
          expect(bridge.cardField, CardFieldChoice.number);
          expect(bridge.cardOtherField, isNull);
        },
      );

      testWidgets(
        'ikinci soru büyük yazıda ve koyu temada erişilebilir ve taşmaz',
        (tester) async {
          const fourBoxApp = AutofillTarget(
            packageName: 'io.github.aaudraa.ornekgiris',
            appLabel: 'Örnek Giriş',
            certsSha256: [cert],
            forCard: true,
            cardFieldCount: 4,
            tappedCardField: 2,
          );
          for (final (brightness, scale) in [
            (Brightness.light, 1.0),
            (Brightness.dark, 1.0),
            (Brightness.light, 2.0),
            (Brightness.dark, 2.0),
          ]) {
            tester.platformDispatcher
              ..platformBrightnessTestValue = brightness
              ..textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearAllTestValues);
            tester.view
              ..physicalSize = const Size(1080, 2400)
              ..devicePixelRatio = 2.625;
            addTearDown(tester.view.reset);

            await pumpOpen(tester, target: fourBoxApp);
            await tester.tap(find.text('Örnek kart'));
            await tester.pumpAndSettle();

            final handle = tester.ensureSemantics();
            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));

            await tester.ensureVisible(find.text('Kart numarası'));
            await tester.tap(find.text('Kart numarası'));
            await tester.pumpAndSettle();
            expect(
              find.text('Kart üzerindeki isim hangi kutuda?'),
              findsOneWidget,
            );

            await expectLater(
              tester,
              meetsGuideline(androidTapTargetGuideline),
            );
            await expectLater(
              tester,
              meetsGuideline(labeledTapTargetGuideline),
            );
            await expectLater(tester, meetsGuideline(textContrastGuideline));
            handle.dispose();
          }
        },
      );
    });
  });

  group('erişilebilirlik', () {
    const saveTarget = AutofillTarget(
      packageName: 'io.github.aaudraa.ornekgiris',
      appLabel: 'Örnek Giriş',
      certsSha256: [cert],
      save: AutofillSave(username: 'ayse', password: 'yeni-parola-1'),
    );
    const cardTarget = AutofillTarget(
      packageName: 'io.github.aaudraa.ornekgiris',
      appLabel: 'Örnek Giriş',
      certsSha256: [cert],
      forCard: true,
    );

    Future<void> checkGuidelines(WidgetTester tester) async {
      final handle = tester.ensureSemantics();
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      handle.dispose();
    }

    for (final (brightness, scale) in [
      (Brightness.light, 1.0),
      (Brightness.dark, 1.0),
      (Brightness.light, 2.0),
      (Brightness.dark, 2.0),
    ]) {
      for (final (name, target) in [
        ('doldurma', app),
        ('kaydetme', saveTarget),
        ('kart', cardTarget),
      ]) {
        testWidgets('$name, ${brightness.name}, yazı x$scale', (tester) async {
          tester.platformDispatcher
            ..platformBrightnessTestValue = brightness
            ..textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          tester.view
            ..physicalSize = const Size(1080, 2400)
            ..devicePixelRatio = 2.625;
          addTearDown(tester.view.reset);

          await pumpAutofill(
            tester,
            status: VaultLocked(service.header),
            target: target,
          );
          await checkGuidelines(tester);

          await tester.enterText(
            find.byType(TextField),
            FakeVaultService.correctPassword,
          );
          await tester.testTextInput.receiveAction(TextInputAction.done);
          await tester.pumpAndSettle();
          expect(find.byType(TextField), findsWidgets);
          await checkGuidelines(tester);
        });
      }
    }
  });

  // Proje sahibi (2026-12-06): yanlış yerde çıkan öneri bir dokunuşla o
  // uygulamada kapatılabilsin.
  group('bu uygulamada önerme', () {
    const blockLink = 'Bu uygulamada önerme';

    testWidgets('kilit adımında onaylanınca uygulama listeye giriyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
      );

      await tester.tap(find.text(blockLink));
      await tester.pumpAndSettle();
      expect(
        find.text('Örnek Giriş için doldurma önerilmesin mi?'),
        findsOneWidget,
      );
      expect(
        find.textContaining('ne doldurmayı ne kaydetmeyi önerir'),
        findsOneWidget,
      );
      await tester.tap(find.text('Önerme'));
      await tester.pumpAndSettle();

      expect(bridge.blocked, isTrue);
      // Android'in açık oturumu bitene kadar öneri o ekranda kalıyor.
      expect(
        bridge.notice,
        'Örnek Giriş için öneriler kapatıldı. Öneri bu ekrandan çıkınca '
        'kaybolur.',
      );
      expect(bridge.filled, isNull);
    });

    testWidgets('engellenemezse pencere boş kalmıyor, kapanıyor', (
      tester,
    ) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
      );
      bridge.failBlock = true;

      await tester.tap(find.text(blockLink));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Önerme'));
      await tester.pumpAndSettle();

      expect(bridge.blocked, isFalse);
      expect(bridge.cancelled, isTrue);
    });

    testWidgets('vazgeçince hiçbir şey olmuyor', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
      );

      await tester.tap(find.text(blockLink));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vazgeç'));
      await tester.pumpAndSettle();

      expect(bridge.blocked, isFalse);
      expect(bridge.cancelled, isFalse);
      expect(find.text(blockLink), findsOneWidget);
    });

    testWidgets('tarayıcıda bütün siteler için soruluyor', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
        target: const AutofillTarget(
          packageName: 'com.android.chrome',
          appLabel: 'Chrome',
          webDomain: 'giris.banka.example.com',
          webScheme: 'https',
        ),
      );

      expect(find.text(blockLink), findsNothing);
      await tester.tap(find.text('Bu tarayıcıda önerme'));
      await tester.pumpAndSettle();
      expect(find.text('Chrome için doldurma önerilmesin mi?'), findsOneWidget);
      expect(find.textContaining('bütün sitelerde'), findsOneWidget);
      await tester.tap(find.text('Önerme'));
      await tester.pumpAndSettle();

      expect(bridge.blocked, isTrue);
      expect(
        bridge.notice,
        'Chrome için öneriler kapatıldı. Öneri bu ekrandan çıkınca kaybolur.',
      );
    });

    testWidgets('kayıt seçme penceresinde de var', (tester) async {
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
      );

      expect(find.text('Yedek hesap'), findsOneWidget);
      await tester.ensureVisible(find.text(blockLink));
      await tester.tap(find.text(blockLink));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Önerme'));
      await tester.pumpAndSettle();

      expect(bridge.blocked, isTrue);
    });

    testWidgets('kart seçme penceresinde de var', (tester) async {
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          forCard: true,
        ),
      );

      expect(find.text(blockLink), findsOneWidget);
    });

    testWidgets('kaydederken yok', (tester) async {
      const saving = AutofillTarget(
        packageName: 'io.github.aaudraa.ornekgiris',
        appLabel: 'Örnek Giriş',
        certsSha256: [cert],
        save: AutofillSave(username: 'furkan', password: 'yeni-parola-1'),
      );
      await pumpAutofill(
        tester,
        status: VaultLocked(service.header),
        target: saving,
      );
      expect(find.text(blockLink), findsNothing);

      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: saving,
      );
      expect(find.text(blockLink), findsNothing);
    });
  });

  group('gerçek veritabanında senkron koruması', () {
    testWidgets(
      'kaydetme ekranında parola güncelleme senkronun yazdığı alanları ezmez',
      (tester) async {
        final database = VaultDatabase(NativeDatabase.memory());
        addTearDown(database.close);
        final store = VaultStore(database);
        final session = service.newSession();
        final backupKey = sodium.secureCopy(session.vaultKey.extractBytes());
        addTearDown(backupKey.dispose);
        var clock = DateTime.utc(2026, 11, 20, 12);
        final repo = LoginRepository(
          store: store,
          session: session,
          sodium: sodium,
          clock: () => clock,
        );
        final item = await repo.add(
          LoginContent(
            name: 'Örnek hesap',
            username: 'veli',
            password: 'ornek-parolasi',
            apps: [
              LoginApp(
                packageName: 'io.github.aaudraa.ornekgiris',
                certsSha256: const [cert],
              ),
            ],
          ),
        );
        await pumpAutofill(
          tester,
          status: VaultOpen(session),
          loginRepository: repo,
          target: const AutofillTarget(
            packageName: 'io.github.aaudraa.ornekgiris',
            appLabel: 'Örnek Giriş',
            certsSha256: [cert],
            save: AutofillSave(username: 'veli', password: 'degisen-parola'),
          ),
        );

        // Ekran açıkken senkron doğrudan veritabanına yazar; liste eski.
        clock = clock.add(const Duration(minutes: 1));
        await repo.updateMetadata(
          item,
          item.content.copyWith(
            notes: 'senkron-notu',
            favorite: true,
            folder: 'İş',
          ),
        );

        clock = clock.add(const Duration(minutes: 1));
        await tester.tap(find.text('Parolasını güncelle'));
        await tester.pumpAndSettle();

        final freshSession = service.openRestoredSession(
          session.header,
          sodium.secureCopy(backupKey.extractBytes()),
        );
        addTearDown(freshSession.dispose);
        final saved = (await LoginRepository(
          store: store,
          session: freshSession,
          sodium: sodium,
        ).loadAll()).items.single.content;
        expect(saved.password, 'degisen-parola');
        expect(saved.passwordHistory.single.password, 'ornek-parolasi');
        expect(saved.notes, 'senkron-notu');
        expect(saved.favorite, isTrue);
        expect(saved.folder, 'İş');
      },
    );

    testWidgets(
      'uygulama bağlama (_bindApp) senkronun yazdığı alanları ezmez',
      (tester) async {
        final database = VaultDatabase(NativeDatabase.memory());
        addTearDown(database.close);
        final store = VaultStore(database);
        final session = service.newSession();
        final backupKey = sodium.secureCopy(session.vaultKey.extractBytes());
        addTearDown(backupKey.dispose);
        var clock = DateTime.utc(2026, 11, 20, 12);
        final repo = LoginRepository(
          store: store,
          session: session,
          sodium: sodium,
          clock: () => clock,
        );
        final item = await repo.add(
          const LoginContent(
            name: 'Banka',
            username: 'ali@example.com',
            password: 'banka-parolasi',
            urls: ['https://banka.example.com'],
          ),
        );
        await pumpAutofill(
          tester,
          status: VaultOpen(session),
          loginRepository: repo,
        );

        await searchFor(tester, 'banka');
        await tester.tap(find.text('Banka'));
        await tester.pumpAndSettle();

        // Uyarı açıkken senkron doğrudan veritabanına yazar; liste eski.
        clock = clock.add(const Duration(minutes: 1));
        await repo.updateMetadata(
          item,
          item.content.copyWith(
            password: 'senkron-parolasi',
            notes: 'senkron-notu',
            favorite: true,
            folder: 'Finans',
          ),
        );

        clock = clock.add(const Duration(minutes: 1));
        await tester.tap(find.text('Uygulamayı bu kayda bağla'));
        await tester.pump();
        await tester.tap(find.text('Yine de doldur'));
        await tester.pumpAndSettle();

        final freshSession = service.openRestoredSession(
          session.header,
          sodium.secureCopy(backupKey.extractBytes()),
        );
        addTearDown(freshSession.dispose);
        final saved = (await LoginRepository(
          store: store,
          session: freshSession,
          sodium: sodium,
        ).loadAll()).items.single.content;
        expect(saved.apps.single.packageName, app.packageName);
        expect(saved.password, 'senkron-parolasi');
        expect(saved.notes, 'senkron-notu');
        expect(saved.favorite, isTrue);
        expect(saved.folder, 'Finans');
      },
    );
  });

  group('kayıtlar okunamayınca', () {
    const failed =
        'Kayıtlar okunamadı. Cihazın depolamasında geçici bir sorun olabilir.';

    Future<void> pumpFrames(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('seçim ekranı dönüp durmuyor, yeniden deneyince listeliyor', (
      tester,
    ) async {
      logins.loadErrors.add(StateError('isolate öldü'));
      final bridge = await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        settle: false,
      );
      await pumpFrames(tester);

      expect(find.text(failed), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(bridge.filled, isNull);

      await tester.tap(find.text('Yeniden dene'));
      await tester.pumpAndSettle();

      expect(find.text(failed), findsNothing);
      expect(find.text('Örnek hesap'), findsOneWidget);
    });

    testWidgets('kart ekranı dönüp durmuyor, yeniden deneyince listeliyor', (
      tester,
    ) async {
      cards.loadErrors.add(StateError('isolate öldü'));
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: const AutofillTarget(
          packageName: 'io.github.aaudraa.ornekgiris',
          appLabel: 'Örnek Giriş',
          certsSha256: [cert],
          forCard: true,
        ),
        settle: false,
      );
      await pumpFrames(tester);

      expect(find.text(failed), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);

      await tester.tap(find.text('Yeniden dene'));
      await tester.pumpAndSettle();

      expect(find.text(failed), findsNothing);
      expect(find.text('Örnek kart'), findsOneWidget);
    });
  });

  group('kaydet düğmesi', () {
    const saveApp = AutofillTarget(
      packageName: 'io.github.aaudraa.ornekgiris',
      appLabel: 'Örnek Giriş',
      certsSha256: [cert],
      save: AutofillSave(username: 'veli', password: 'yeni-parola-1'),
    );

    VoidCallback? saveAction(WidgetTester tester) => tester
        .widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet'))
        .onPressed;

    testWidgets('eşleşmeler yüklenirken kapalı, yinelenen kayıt oluşmuyor', (
      tester,
    ) async {
      final slow = SlowLoginRepository(items: logins.items);
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: saveApp,
        loginRepository: slow,
        settle: false,
      );
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(saveAction(tester), isNull);

      slow.gate.complete();
      await tester.pumpAndSettle();

      expect(saveAction(tester), isNotNull);
      expect(find.textContaining('Örnek hesap'), findsOneWidget);
    });

    testWidgets('kayıtlar okunamazsa yine kaydedilebiliyor', (tester) async {
      logins.loadErrors.add(StateError('isolate öldü'));
      await pumpAutofill(
        tester,
        status: VaultOpen(service.newSession()),
        target: saveApp,
      );

      expect(saveAction(tester), isNotNull);
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await tester.pumpAndSettle();

      expect(
        logins.items.map((item) => item.content.password),
        contains('yeni-parola-1'),
      );
    });
  });
}
