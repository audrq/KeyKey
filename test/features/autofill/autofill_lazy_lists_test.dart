import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/ui/kk_card.dart';
import 'package:keykey/core/network/asset_links_client.dart';
import 'package:keykey/core/platform/sensitive_clipboard.dart';
import 'package:keykey/features/authenticator/application/otp_clock.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_matches.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';
import 'package:keykey/features/autofill/presentation/autofill_app.dart';
import 'package:keykey/features/autofill/presentation/autofill_card_pick_screen.dart';
import 'package:keykey/features/autofill/presentation/autofill_pick_screen.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/terms_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../support/fake_vault_service.dart';

class _FakeBridge implements AutofillBridge {
  new(this.target);

  final AutofillTarget? target;

  @override
  Future<AutofillTarget?> currentTarget() async => target;

  @override
  Future<bool> hasSigningCertificates(
    String packageName,
    List<String> certs,
  ) async => false;

  @override
  Future<List<AppDomain>> appDomains(String packageName) async => const [];

  @override
  Future<void> fill({
    required String username,
    required String password,
    required String notice,
  }) async {}

  @override
  Future<void> fillCard({
    required AutofillCard card,
    required String notice,
    CardFieldChoice? field,
    int? otherField,
  }) async {}

  @override
  Future<void> cancel() async {}

  @override
  Future<void> blockCurrentApp({required String notice}) async {}
}

class _FakeAssetLinks implements AssetLinksSource {
  @override
  Future<String?> fetch(String host) async => null;
}

/// Seçme pencereleri 2000 kayıtta yalnızca görünen satırları kurar; kısa
/// listede pencere içeriğe sığar.
void main() {
  const recordCount = 2000;
  late SodiumSumo sodium;
  late PublicSuffixList psl;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
    psl = PublicSuffixList.parse(File(publicSuffixListPath).readAsStringSync());
  });

  Uint8List idOf(int index, int kind) => Uint8List(16)
    ..[0] = index ~/ 256
    ..[1] = index % 256
    ..[15] = kind;

  LoginItem login(int index) => LoginItem(
    id: idOf(index, 1),
    content: LoginContent(
      name: 'Kayıt $index',
      username: 'kullanici$index@example.com',
      password: 'parola-$index',
    ),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  CardItem card(int index) => VaultRecord<CardContent>(
    id: idOf(index, 2),
    content: CardContent(name: 'Kart $index', number: '4111111111111111'),
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  Future<void> pumpAutofill(
    WidgetTester tester, {
    required AutofillTarget target,
    required List<LoginItem> logins,
    required List<CardItem> cards,
  }) async {
    tester.platformDispatcher.localesTestValue = [const Locale('tr')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    final service = FakeVaultService(sodium);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(
            VaultOpen(service.newSession()),
          ),
          loginRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeLoginRepository(items: logins),
          ),
          cardRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeRecordRepository<CardContent>(items: cards),
          ),
          recentRecordsStoreFactoryProvider.overrideWithValue(
            (_) => FakeRecentRecordsStore(),
          ),
          settingsRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeSettingsRepository(),
          ),
          otpRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeOtpRepository(),
          ),
          sensitiveClipboardProvider.overrideWithValue(RecordingClipboard()),
          otpClockProvider.overrideWithValue(() => DateTime.utc(2026)),
          autofillBridgeProvider.overrideWithValue(_FakeBridge(target)),
          publicSuffixListProvider.overrideWith((ref) => psl),
          initialTermsAcceptedProvider.overrideWithValue(true),
          assetLinksSourceProvider.overrideWithValue(_FakeAssetLinks()),
        ],
        child: const AutofillApp(),
      ),
    );
    await tester.pumpAndSettle();
  }

  int countOf(WidgetTester tester, Finder finder) =>
      tester.widgetList(finder).length;

  testWidgets('parola seçme penceresi 2000 kayıtta yalnızca görünen '
      'satırları kurar', (tester) async {
    await pumpAutofill(
      tester,
      target: const AutofillTarget(
        packageName: 'com.example.hedef',
        appLabel: 'Hedef',
      ),
      logins: [for (var i = 0; i < recordCount; i++) login(i)],
      cards: const [],
    );

    final rows = find.descendant(
      of: find.byType(AutofillPickScreen),
      matching: find.byType(KkCard),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('kart seçme penceresi 2000 kartta yalnızca görünen satırları '
      'kurar', (tester) async {
    await pumpAutofill(
      tester,
      target: const AutofillTarget(
        packageName: 'com.android.chrome',
        appLabel: 'Chrome',
        forCard: true,
      ),
      logins: const [],
      cards: [for (var i = 0; i < recordCount; i++) card(i)],
    );

    final rows = find.descendant(
      of: find.byType(AutofillCardPickScreen),
      matching: find.byType(KkCard),
    );
    expect(rows, findsWidgets);
    expect(countOf(tester, rows), lessThan(200));
  });

  testWidgets('kısa listede seçme penceresi içeriğe sığar', (tester) async {
    await pumpAutofill(
      tester,
      target: const AutofillTarget(
        packageName: 'com.example.hedef',
        appLabel: 'Hedef',
      ),
      logins: const [],
      cards: const [],
    );

    final list = find.descendant(
      of: find.byType(AutofillPickScreen),
      matching: find.byType(CustomScrollView),
    );
    expect(tester.getSize(list).height, lessThan(200));
  });
}
