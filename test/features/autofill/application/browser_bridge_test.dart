import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/vault_header.dart';
import 'package:keykey/core/platform/browser_link.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/core/storage/vault_database.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/features/autofill/application/autofill_matches.dart';
import 'package:keykey/features/autofill/application/browser_bridge.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/autofill/application/save_editor.dart';
import 'package:keykey/features/autofill/data/locked_site_index.dart';
import 'package:keykey/features/autofill/data/never_save_sites.dart';
import 'package:keykey/features/autofill/data/quick_fill_choices.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';
import 'package:keykey/features/lock/application/lock_clock.dart';
import 'package:keykey/features/lock/application/quick_fill_grace.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../../../support/fake_browser_api.dart';
import '../../../support/fake_desktop_api.dart';
import '../../../support/fake_vault_service.dart';

/// Zen eklentisinin Dart tarafı. Tasarım: resources/docs/
/// tarayici-eklentisi.md, "Akış" ve "Öneri listesi".
LoginItem login(String name, List<String> urls, {String username = 'furkan'}) =>
    LoginItem(
      id: Uint8List.fromList(name.codeUnits),
      content: LoginContent(
        name: name,
        username: username,
        password: 'parola-$name',
        urls: urls,
      ),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

void main() {
  late SodiumSumo sodium;
  late PublicSuffixList psl;
  late FakeVaultService service;
  late FakeBrowserApi api;
  late BrowserLink link;
  late FakeDesktopApi desktop;
  late FakeLockClock clock;
  late ProviderContainer container;
  late File indexFile;
  late File neverFile;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
    psl = PublicSuffixList.parse(File(publicSuffixListPath).readAsStringSync());
  });

  setUp(() async {
    service = FakeVaultService(sodium);
    api = FakeBrowserApi();
    link = BrowserLink(api, listen: false);
    desktop = FakeDesktopApi();
    clock = FakeLockClock();
    final temp = Directory.systemTemp.createTempSync('kilitli');
    addTearDown(() async {
      // Liste yazımı testten uzun sürebilir: bitmesi beklenir.
      for (var i = 0; i < 50; i++) {
        try {
          temp.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      }
    });
    indexFile = File('${temp.path}/kilitli_oneriler.bin');
    neverFile = File('${temp.path}/sorulmayacak.bin');
    final database = VaultDatabase(NativeDatabase.memory());
    addTearDown(database.close);
    container = ProviderContainer(
      overrides: [
        vaultServiceProvider.overrideWithValue(service),
        initialVaultStatusProvider.overrideWithValue(
          VaultOpen(service.newSession()),
        ),
        loginRepositoryFactoryProvider.overrideWithValue(
          (_) => FakeLoginRepository(
            items: [
              login('GitHub', ['https://github.com/login']),
              login('GitHub iş', ['github.com'], username: 'furkan-is'),
              login('Steam', ['https://store.steampowered.com']),
            ],
          ),
        ),
        publicSuffixListProvider.overrideWith((ref) => psl),
        browserLinkProvider.overrideWithValue(link),
        desktopBridgeProvider.overrideWithValue(
          DesktopBridge(desktop, listen: false),
        ),
        quickFillChoicesProvider.overrideWithValue(
          QuickFillChoices(VaultStore(database), sodium),
        ),
        lockClockProvider.overrideWithValue(clock),
        lockedSiteIndexFileProvider.overrideWithValue(indexFile),
        neverSaveSitesFileProvider.overrideWithValue(neverFile),
      ],
    );
    addTearDown(container.dispose);
    container
      ..listen(browserBridgeProvider, (_, _) {})
      ..listen(quickFillControllerProvider, (_, _) {})
      ..listen(loginsControllerProvider, (_, _) {});
    link.onConnection(1, true);
    await pumpEventQueue();
    api.sent.clear();
  });

  /// Liste dosyası gerçek diskte yazılır; olay kuyruğu onu beklemez.
  Future<void> indexWritten({bool exists = true}) async {
    for (var i = 0; i < 100 && indexFile.existsSync() != exists; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(indexFile.existsSync(), exists);
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }

  /// Eklenti bağlanınca (hello) site listesi yazılmaya başlar.
  Future<void> extensionConnected() async {
    link.onMessage(1, jsonEncode({'v': 1, 'type': 'hello', 'version': '1'}));
    await indexWritten();
  }

  Future<Map<String, Object?>> ask(Map<String, Object?> message) async {
    api.sent.clear();
    link.onMessage(1, jsonEncode({'v': 1, ...message}));
    await pumpEventQueue();
    // Kilitliyken yanıt site listesini diskten okur: olay kuyruğu bekler.
    for (var i = 0; i < 200 && api.sent.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    return api.sent.last.$2;
  }

  Map<String, Object?> suggest(String origin) => {
    'id': 7,
    'type': 'suggest',
    'origin': origin,
    'field': 'usernameAndPassword',
    'tabId': 3,
    'frameId': 0,
  };

  test('bağlanınca köprü başlar ve kasanın durumu gönderilir', () async {
    expect(api.started, isTrue);
    link.onConnection(2, true);
    await pumpEventQueue();
    expect(api.sent.single.$1, 2);
    expect(api.sent.single.$2, {'v': 1, 'type': 'vault', 'state': 'open'});
    expect(container.read(browserBridgeProvider).connections, {1, 2});
  });

  test('öneri: yalnızca adresi eşleşen kayıtlar, parola yok', () async {
    final reply = await ask(suggest('https://github.com'));
    expect(reply['type'], 'suggestions');
    expect(reply['id'], 7);
    expect(reply['state'], 'open');
    final items = (reply['items']! as List).cast<Map<String, Object?>>();
    expect(items.map((i) => i['name']), ['GitHub', 'GitHub iş']);
    expect(items.first['username'], 'furkan');
    expect(jsonEncode(reply), isNot(contains('parola')));
    expect(items.first['token'], isA<String>());
  });

  test('alt alan adı aynı siteyle eşleşir, benzer ad eşleşmez', () async {
    var reply = await ask(suggest('https://gist.github.com'));
    expect(reply['items']! as List, hasLength(2));
    reply = await ask(suggest('https://github.com.sahte.example'));
    expect(reply['items'], isEmpty);
  });

  test('site listesi kapalıyken kilitliyken yalnızca "locked", kayıt adı '
      'yok', () async {
    await extensionConnected();
    await container
        .read(desktopSettingsProvider.notifier)
        .change((s) => s.copyWith(lockedSuggestions: false));
    await indexWritten(exists: false);
    container.read(vaultControllerProvider.notifier).lock();
    await pumpEventQueue();
    final reply = await ask(suggest('https://github.com'));
    expect(reply, {'v': 1, 'id': 7, 'type': 'suggestions', 'state': 'locked'});
  });

  test('eklenti hiç bağlanmadıysa site listesi yazılmaz', () async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(indexFile.existsSync(), isFalse);
    await extensionConnected();
    expect(
      container.read(desktopSettingsProvider).value!.extensionSeen,
      isTrue,
    );
  });

  test('kasa uzaktan silinince site listesi de silinir', () async {
    await extensionConnected();
    await container.read(vaultControllerProvider.notifier).erase();
    await indexWritten(exists: false);
  });

  test('kasa yedekle değişince eski kasanın listesi silinir', () async {
    await extensionConnected();
    final open = container.read(vaultControllerProvider) as VaultOpen;
    final h = open.session.header;
    final other = VaultHeader(
      vaultId: Uint8List.fromList(h.vaultId.map((b) => b ^ 0xFF).toList()),
      kdf: h.kdf,
      passwordSlot: h.passwordSlot,
      recoverySlot: h.recoverySlot,
    );
    container.read(vaultControllerProvider.notifier).lockReplaced(other);
    await indexWritten(exists: false);
  });

  // Proje sahibi (2026-12-08): kilitliyken de o sitedeki üyelik
  // görünsün; parola için kasa açılsın.
  test('kilitliyken site listesinden eşleşenler gelir, parola yok', () async {
    await extensionConnected();
    container.read(vaultControllerProvider.notifier).lock();
    await pumpEventQueue();
    final reply = await ask(suggest('https://github.com'));
    expect(reply['state'], 'locked');
    final items = (reply['items']! as List).cast<Map<String, Object?>>();
    expect(items.map((i) => i['name']), ['GitHub', 'GitHub iş']);
    expect(jsonEncode(reply), isNot(contains('parola')));
  });

  test(
    "kilitliyken listeden seçilen kayıt Hello'dan sonra doldurulur",
    () async {
      await extensionConnected();
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      service
        ..biometricSupportValue = BiometricSupport.available
        ..biometricEnabled = true
        ..nextBiometric = const BiometricSuccess(null);
      final reply = await ask(suggest('https://github.com'));
      final token =
          ((reply['items']! as List).first as Map<String, Object?>)['token'];
      api.sent.clear();
      link.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'id': 8,
          'type': 'fill',
          'token': token,
          'origin': 'https://github.com',
          'tabId': 3,
          'frameId': 0,
        }),
      );
      await pumpEventQueue(times: 200);
      expect(service.biometricPrompts, 1);
      final fillNow = api.sent
          .map((m) => m.$2)
          .firstWhere((m) => m['type'] == 'fillNow');
      expect(fillNow['username'], 'furkan');
      expect(fillNow['password'], 'parola-GitHub');
      expect(desktop.calls, isNot(contains('enterQuickFill')));
    },
  );

  test(
    'kilitliyken listeden seçilen kayıt: Hello yoksa pencere açılır',
    () async {
      await extensionConnected();
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      final reply = await ask(suggest('https://github.com'));
      final token =
          ((reply['items']! as List).first as Map<String, Object?>)['token'];
      api.sent.clear();
      link.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'id': 8,
          'type': 'fill',
          'token': token,
          'origin': 'https://github.com',
          'tabId': 3,
          'frameId': 0,
        }),
      );
      await pumpEventQueue(times: 200);
      expect(
        container.read(quickFillControllerProvider),
        isA<QuickFillActive>(),
      );
      expect(api.sent.map((m) => m.$2['type']), isNot(contains('fillNow')));
    },
  );

  test(
    'Zen önde değilse kilitliyken listeden gelen istek Hello sormaz',
    () async {
      await extensionConnected();
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      service
        ..biometricSupportValue = BiometricSupport.available
        ..biometricEnabled = true
        ..nextBiometric = const BiometricSuccess(null);
      final reply = await ask(suggest('https://github.com'));
      final token =
          ((reply['items']! as List).first as Map<String, Object?>)['token'];
      api.foreground = false;
      link.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'type': 'fill',
          'token': token,
          'origin': 'https://github.com',
          'tabId': 3,
          'frameId': 0,
        }),
      );
      await pumpEventQueue(times: 200);
      expect(service.biometricPrompts, 0);
      expect(container.read(vaultControllerProvider), isA<VaultLocked>());
    },
  );

  test('desteklenmeyen köken: liste beklemeden kapanır', () async {
    final reply = await ask(suggest('https://example.com.'));
    expect(reply, {
      'v': 1,
      'id': 7,
      'type': 'suggestions',
      'state': 'unsupported',
    });
  });

  test('bekleyen anahtarlar tavanı aşmaz, süresi geçenler atılır', () async {
    String firstToken(Map<String, Object?> reply) =>
        ((reply['items']! as List).first as Map<String, Object?>)['token']!
            as String;
    final oldest = firstToken(await ask(suggest('https://github.com')));
    // Her öneri iki anahtar üretir; tavan 200.
    for (var i = 0; i < 101; i++) {
      await ask(suggest('https://github.com'));
    }
    api.sent.clear();
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'type': 'fill',
        'token': oldest,
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
      }),
    );
    await pumpEventQueue();
    expect(api.sent, isEmpty);
  });

  test('şifresiz sayfada öneri yok', () async {
    final reply = await ask(suggest('http://github.com'));
    expect(reply['state'], 'insecure');
    expect(reply.containsKey('items'), isFalse);
  });

  test('listeden tıklanan kayıt yalnızca o çerçeveye doldurulur', () async {
    final reply = await ask(suggest('https://github.com'));
    final token =
        ((reply['items']! as List).first as Map<String, Object?>)['token'];
    final fillNow = await ask({
      'id': 8,
      'type': 'fill',
      'token': token,
      'origin': 'https://github.com',
      'tabId': 3,
      'frameId': 0,
    });
    expect(fillNow['type'], 'fillNow');
    expect(fillNow['tabId'], 3);
    expect(fillNow['frameId'], 0);
    expect(fillNow['origin'], 'https://github.com');
    expect(fillNow['username'], 'furkan');
    expect(fillNow['password'], 'parola-GitHub');
  });

  test(
    'anahtar başka kökende, ikinci kez ya da süresi geçince geçmez',
    () async {
      Future<String> token() async {
        final reply = await ask(suggest('https://github.com'));
        return ((reply['items']! as List).first
                as Map<String, Object?>)['token']!
            as String;
      }

      Future<bool> fills(String t, String origin) async {
        api.sent.clear();
        link.onMessage(
          1,
          jsonEncode({
            'v': 1,
            'type': 'fill',
            'token': t,
            'origin': origin,
            'tabId': 3,
            'frameId': 0,
          }),
        );
        await pumpEventQueue();
        return api.sent.any((s) => s.$2['type'] == 'fillNow');
      }

      expect(await fills(await token(), 'https://sahte.example'), isFalse);
      final once = await token();
      unawaited(fills(once, 'https://github.com'));
      await pumpEventQueue();
      expect(await fills(once, 'https://github.com'), isFalse);
      final old = await token();
      clock.advance(const Duration(minutes: 2, seconds: 1));
      expect(await fills(old, 'https://github.com'), isFalse);
    },
  );

  test('Zen önde değilse listeden gelen istek doldurulmaz', () async {
    final reply = await ask(suggest('https://github.com'));
    final token =
        ((reply['items']! as List).first as Map<String, Object?>)['token'];
    api
      ..foreground = false
      ..sent.clear();
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'type': 'fill',
        'token': token,
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
      }),
    );
    await pumpEventQueue();
    expect(api.sent, isEmpty);
  });

  test('kilitlenince anahtarlar silinir', () async {
    final reply = await ask(suggest('https://github.com'));
    final token =
        ((reply['items']! as List).first as Map<String, Object?>)['token'];
    container.read(vaultControllerProvider.notifier).lock();
    await pumpEventQueue();
    expect(api.sent.last.$2, {'v': 1, 'type': 'vault', 'state': 'locked'});
    api.sent.clear();
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'type': 'fill',
        'token': token,
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
      }),
    );
    await pumpEventQueue();
    expect(api.sent, isEmpty);
  });

  Future<void> chooseLocked() async {
    container.read(vaultControllerProvider.notifier).lock();
    await pumpEventQueue(times: 200);
    desktop.calls.clear();
    api.sent.clear();
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'id': 9,
        'type': 'choose',
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
        'field': 'password',
      }),
    );
    await pumpEventQueue(times: 200);
  }

  // Proje sahibi (2026-12-08): kilitliyken eklentiden KeyKey penceresi
  // açılmasın, yalnızca Hello sorulsun; liste kilit açılınca kendini yeniler.
  test(
    'kilitliyken "açmak için tıkla" yalnızca Hello ister, pencere açılmaz',
    () async {
      service
        ..biometricSupportValue = BiometricSupport.available
        ..biometricEnabled = true
        ..nextBiometric = const BiometricSuccess(null);
      await chooseLocked();
      expect(service.biometricPrompts, 1);
      expect(container.read(vaultControllerProvider), isA<VaultOpen>());
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
      expect(desktop.calls, isNot(contains('enterQuickFill')));
      expect(
        api.sent.map((m) => m.$2),
        contains(equals({'v': 1, 'type': 'vault', 'state': 'open'})),
      );
      // Pencere gizliyken açılan kasa kısayolun 2 dakikasıyla açık kalır.
      expect(container.read(quickFillGraceProvider.notifier).active, isTrue);
    },
  );

  test('Hello iptal edilirse ana parola için seçim penceresi açılır, Hello '
      'yeniden sorulmaz', () async {
    service
      ..biometricSupportValue = BiometricSupport.available
      ..biometricEnabled = true
      ..nextBiometric = const BiometricCancelled();
    await chooseLocked();
    expect(service.biometricPrompts, 1);
    expect(container.read(quickFillControllerProvider), isA<QuickFillActive>());
    expect(desktop.calls, contains('enterQuickFill'));
    final quickFill = container.read(quickFillControllerProvider.notifier);
    expect(quickFill.biometricJustTried, isTrue);
    expect(container.read(quickFillGraceProvider.notifier).active, isFalse);
  });

  test('Hello kurulu değilse seçim penceresi açılır', () async {
    await chooseLocked();
    expect(service.biometricPrompts, 0);
    expect(container.read(quickFillControllerProvider), isA<QuickFillActive>());
    final quickFill = container.read(quickFillControllerProvider.notifier);
    expect(quickFill.biometricJustTried, isFalse);
  });

  test('"Başka bir kayıt seç" seçim penceresini bu site için açar', () async {
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'id': 9,
        'type': 'choose',
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
        'field': 'password',
      }),
    );
    await pumpEventQueue();
    final state = container.read(quickFillControllerProvider);
    expect(state, isA<QuickFillActive>());
    final target = (state as QuickFillActive).target;
    expect(target.frame?.origin.host, 'github.com');
    expect(target.field, QuickFillField.password);
    expect(desktop.calls, contains('enterQuickFill'));
  });

  test(
    "kısayol Zen'deyken site eklentiden öğrenilir, doldurma eklentiyle",
    () async {
      container
          .read(desktopBridgeProvider)!
          .onHotkey(
            QuickFillTargetInfo(
              exeName: 'zen.exe',
              title: 'GitHub — Zen Browser',
              focusKnown: true,
              field: QuickFillField.unknown,
            ),
          );
      await pumpEventQueue();
      final context = api.sent.last;
      expect(context.$2['type'], 'context');
      link.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'id': context.$2['id'],
          'type': 'context',
          'found': true,
          'origin': 'https://github.com',
          'tabId': 4,
          'frameId': 2,
          'field': 'usernameOnly',
        }),
      );
      await pumpEventQueue();
      final state = container.read(quickFillControllerProvider);
      final target = (state as QuickFillActive).target;
      expect(target.frame?.tabId, 4);
      expect(target.siteTitle, 'github.com');

      final filled = container
          .read(quickFillControllerProvider.notifier)
          .fill(login('GitHub', ['github.com']), QuickFillAction.both);
      await pumpEventQueue();
      final fillNow = api.sent.last.$2;
      expect(fillNow['type'], 'fillNow');
      // Kademeli girişin ilk sayfası: yalnızca kullanıcı adı.
      expect(fillNow['username'], 'furkan');
      expect(fillNow.containsKey('password'), isFalse);
      link.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'id': fillNow['id'],
          'type': 'filled',
          'result': 'ok',
        }),
      );
      await filled;
      expect(container.read(quickFillControllerProvider), isA<QuickFillIdle>());
      expect(desktop.typed, isEmpty);
    },
  );

  test('kısayol: iki tarayıcı bağlıysa yalnızca öndekine sorulur', () async {
    // 1: arka plandaki Zen, 2: öndeki Firefox.
    link.onConnection(2, true);
    await pumpEventQueue();
    api.foregroundConnections = {2};
    api.sent.clear();
    container
        .read(desktopBridgeProvider)!
        .onHotkey(
          QuickFillTargetInfo(
            exeName: 'firefox.exe',
            title: 'GitHub — Mozilla Firefox',
            focusKnown: true,
            field: QuickFillField.unknown,
          ),
        );
    await pumpEventQueue();
    final context = api.sent.single;
    expect(context.$1, 2);
    expect(context.$2['type'], 'context');
    link.onMessage(
      2,
      jsonEncode({
        'v': 1,
        'id': context.$2['id'],
        'type': 'context',
        'found': true,
        'origin': 'https://github.com',
        'tabId': 7,
        'frameId': 0,
        'field': 'password',
      }),
    );
    await pumpEventQueue();
    final target =
        (container.read(quickFillControllerProvider) as QuickFillActive).target;
    expect(target.frame?.connection, 2);
    expect(target.siteTitle, 'github.com');
  });

  test('eklenti köken değişti derse doldurulmadı denir', () async {
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'id': 9,
        'type': 'choose',
        'origin': 'https://github.com',
        'tabId': 3,
        'frameId': 0,
      }),
    );
    await pumpEventQueue();
    final filled = container
        .read(quickFillControllerProvider.notifier)
        .fill(login('GitHub', ['github.com']), QuickFillAction.both);
    await pumpEventQueue();
    final fillNow = api.sent.last.$2;
    link.onMessage(
      1,
      jsonEncode({
        'v': 1,
        'id': fillNow['id'],
        'type': 'filled',
        'result': 'originChanged',
      }),
    );
    await filled;
    expect(container.read(quickFillControllerProvider), isA<QuickFillFailed>());
  });

  test('eklenti yanıt vermezse kısayol bugünkü gibi açılır', () async {
    container
        .read(desktopBridgeProvider)!
        .onHotkey(
          QuickFillTargetInfo(
            exeName: 'zen.exe',
            title: 'GitHub — Zen Browser',
            focusKnown: true,
            field: QuickFillField.unknown,
          ),
        );
    await Future<void>.delayed(const Duration(milliseconds: 450));
    await pumpEventQueue();
    final target =
        (container.read(quickFillControllerProvider) as QuickFillActive).target;
    expect(target.frame, isNull);
    expect(target.siteTitle, 'GitHub');
  });

  test('bozuk ve bilinmeyen mesajlar yok sayılır', () async {
    api.sent.clear();
    for (final raw in [
      'json değil',
      '[]',
      '{"v":2,"type":"suggest"}',
      '{"v":1,"type":"bilinmeyen"}',
      '{"v":1,"id":1,"type":"suggest","origin":"javascript:alert(1)"}',
      '{"v":1,"type":"fill","token":"yok","origin":"https://github.com","tabId":1,"frameId":0}',
    ]) {
      link.onMessage(1, raw);
    }
    await pumpEventQueue();
    // Desteklenmeyen kökene yalnızca veri içermeyen "unsupported" gider.
    expect(api.sent.map((s) => s.$2['state']), ['unsupported']);
  });

  group('kaydetme önerisi (Faz 9)', () {
    Map<String, Object?> offer({
      String origin = 'https://github.com',
      String username = 'yeni',
      String password = 'yeni-parola',
      String? oldPassword,
    }) => {
      'id': 11,
      'type': 'offer',
      'origin': origin,
      'tabId': 3,
      'username': username,
      'password': password,
      'oldPassword': ?oldPassword,
    };

    Future<String> act(String token, String action) async {
      final reply = await ask({
        'id': 12,
        'type': 'offerAction',
        'token': token,
        'action': action,
      });
      expect(reply['type'], 'offerResult');
      expect(reply['id'], 12);
      return reply['result']! as String;
    }

    List<LoginItem> items() =>
        (container.read(loginsControllerProvider) as LoginsLoaded).items
            .toList();

    Future<void> loaded() async {
      for (
        var i = 0;
        i < 100 && container.read(loginsControllerProvider) is! LoginsLoaded;
        i++
      ) {
        await pumpEventQueue();
      }
    }

    setUp(loaded);

    test('eşleşme yok: new, site kayıtlı alan adı', () async {
      final reply = await ask(offer(origin: 'https://www.gitlab.com'));
      expect(reply['type'], 'offerState');
      expect(reply['id'], 11);
      expect(reply['state'], 'new');
      expect(reply['site'], 'gitlab.com');
      expect(reply['token'], isA<String>());
      expect(jsonEncode(reply), isNot(contains('yeni-parola')));
    });

    test('aynı kullanıcı adı, farklı şifre: update ve kaydın adı', () async {
      final reply = await ask(offer(username: ' furkan '));
      expect(reply['state'], 'update');
      expect(reply['name'], 'GitHub');
    });

    test('aynı şifre skip: KeyKey doldurduysa sorulmaz', () async {
      final reply = await ask(
        offer(username: 'furkan', password: 'parola-GitHub'),
      );
      expect(reply['state'], 'skip');
      expect(reply['token'], isNull);
    });

    test("kullanıcı adsız: KeyKey'in doldurduğu şifre skip", () async {
      final reply = await ask(offer(username: '', password: 'parola-GitHub'));
      expect(reply['state'], 'skip');
    });

    test('kullanıcı adsız şifre değiştirme: eski şifreyi tutan kayıt '
        'güncellenir', () async {
      final reply = await ask(
        offer(username: '', oldPassword: 'parola-GitHub iş'),
      );
      expect(reply['state'], 'update');
      expect(reply['name'], 'GitHub iş');
      expect(await act(reply['token']! as String, 'save'), 'updated');
      final updated = items().firstWhere((i) => i.content.name == 'GitHub iş');
      expect(updated.content.password, 'yeni-parola');
      expect(updated.content.username, 'furkan-is');
    });

    test('kullanıcı adsız, sitede tek kayıt: o kayıt güncellenir', () async {
      final reply = await ask(
        offer(origin: 'https://store.steampowered.com', username: ''),
      );
      expect(reply['state'], 'update');
      expect(reply['name'], 'Steam');
    });

    test('kullanıcı adsız, birden çok kayıt ve eski şifre yok: new', () async {
      final reply = await ask(offer(username: ''));
      expect(reply['state'], 'new');
    });

    test('http ve ayar kapalıyken skip', () async {
      expect((await ask(offer(origin: 'http://github.com')))['state'], 'skip');
      await container
          .read(desktopSettingsProvider.notifier)
          .change((s) => s.copyWith(offerSave: false));
      expect((await ask(offer()))['state'], 'skip');
    });

    test('kilitliyken locked', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      expect((await ask(offer()))['state'], 'locked');
    });

    test('save new kaydeder: ad, kullanıcı adı, şifre, adres', () async {
      final token =
          (await ask(offer(origin: 'https://www.gitlab.com')))['token']!
              as String;
      expect(await act(token, 'save'), 'saved');
      final saved = items().firstWhere((i) => i.content.name == 'gitlab.com');
      expect(saved.content.username, 'yeni');
      expect(saved.content.password, 'yeni-parola');
      expect(saved.content.urls, ['https://www.gitlab.com']);
    });

    test('update yalnızca tıklamayla ve yalnızca eşleşen kayda', () async {
      final token = (await ask(offer(username: 'furkan')))['token']! as String;
      final before = items().firstWhere((i) => i.content.name == 'GitHub');
      expect(before.content.password, 'parola-GitHub');
      expect(await act(token, 'save'), 'updated');
      expect(
        items().firstWhere((i) => i.content.name == 'GitHub').content.password,
        'yeni-parola',
      );
      expect(
        items()
            .firstWhere((i) => i.content.name == 'GitHub iş')
            .content
            .password,
        'parola-GitHub iş',
      );
    });

    test('token bir kez kullanılır', () async {
      final token =
          (await ask(offer(origin: 'https://gitlab.com')))['token']! as String;
      expect(await act(token, 'save'), 'saved');
      expect(await act(token, 'save'), 'failed');
    });

    test('kilitliyken save Hello sonra kaydeder', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      final token = (await ask(offer(username: 'furkan')))['token']! as String;
      service
        ..biometricSupportValue = BiometricSupport.available
        ..biometricEnabled = true
        ..nextBiometric = const BiometricSuccess(null);
      expect(await act(token, 'save'), 'updated');
      expect(service.biometricPrompts, 1);
      await loaded();
      expect(
        items().firstWhere((i) => i.content.name == 'GitHub').content.password,
        'yeni-parola',
      );
    });

    test('kilitliyken Hello yoksa pencere açılır; kasa açılınca kayıtla '
        'eşleşip düzenlemeye geçer', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      final token = (await ask(offer(username: 'furkan')))['token']! as String;
      desktop.calls.clear();
      expect(await act(token, 'save'), 'editing');
      expect(desktop.calls, contains('showMainWindow'));
      expect(container.read(saveEditorProvider), isNull);
      await container
          .read(vaultControllerProvider.notifier)
          .unlockWithPassword(FakeVaultService.correctPassword);
      await loaded();
      await pumpEventQueue();
      final request = container.read(saveEditorProvider);
      expect(request, isNotNull);
      expect(request!.draft.password, 'yeni-parola');
      // Kilitliyken kayıt bilinmiyordu; açılınca GitHub'ın kaydı bulunur.
      final github = items().firstWhere((i) => i.content.name == 'GitHub');
      expect(request.existingId, github.id);
    });

    test('kilitli bekleyen düzenleme 5 dakika sonra düşer', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      final token = (await ask(offer()))['token']! as String;
      expect(await act(token, 'edit'), 'editing');
      clock.advance(BrowserBridge.editLifetime + const Duration(seconds: 1));
      await container
          .read(vaultControllerProvider.notifier)
          .unlockWithPassword(FakeVaultService.correctPassword);
      await loaded();
      await pumpEventQueue();
      expect(container.read(saveEditorProvider), isNull);
    });

    test('Zen önde değilse yok sayılır', () async {
      final token =
          (await ask(offer(origin: 'https://gitlab.com')))['token']! as String;
      api.foreground = false;
      expect(await act(token, 'save'), 'cancelled');
      expect(items().where((i) => i.content.name == 'gitlab.com'), isEmpty);
      api.foreground = true;
      expect(await act(token, 'save'), 'saved');
    });

    test('never siteyi ekler; o sitede bir daha sorulmaz', () async {
      final token =
          (await ask(offer(origin: 'https://www.gitlab.com')))['token']!
              as String;
      expect(await act(token, 'never'), 'cancelled');
      expect(await NeverSaveSites(neverFile, desktop).read(), {'gitlab.com'});
      expect(
        (await ask(offer(origin: 'https://about.gitlab.com')))['state'],
        'skip',
      );
      expect(await act(token, 'save'), 'failed');
    });

    test(
      'edit: yeni kayıtta taslakla, güncellemede kaydın kimliğiyle',
      () async {
        var token =
            (await ask(offer(origin: 'https://gitlab.com')))['token']!
                as String;
        expect(await act(token, 'edit'), 'editing');
        var request = container.read(saveEditorProvider)!;
        expect(request.existingId, isNull);
        expect(request.draft.name, 'gitlab.com');
        expect(request.draft.urls, ['https://gitlab.com']);
        token = (await ask(offer(username: 'furkan')))['token']! as String;
        expect(await act(token, 'edit'), 'editing');
        request = container.read(saveEditorProvider)!;
        expect(request.existingId, Uint8List.fromList('GitHub'.codeUnits));
        expect(request.draft.password, 'yeni-parola');
        expect(request.draft.username, 'furkan');
      },
    );

    test('offerDone ve 2 dakika sonra token geçersiz', () async {
      var token =
          (await ask(offer(origin: 'https://gitlab.com')))['token']! as String;
      link.onMessage(
        1,
        jsonEncode({'v': 1, 'type': 'offerDone', 'token': token}),
      );
      await pumpEventQueue();
      expect(await act(token, 'save'), 'failed');
      token =
          (await ask(offer(origin: 'https://gitlab.com')))['token']! as String;
      clock.advance(BrowserBridge.tokenLifetime + const Duration(seconds: 1));
      expect(await act(token, 'save'), 'failed');
    });

    test('başka bağlantının tokenı geçersiz', () async {
      final token =
          (await ask(offer(origin: 'https://gitlab.com')))['token']! as String;
      link.onConnection(2, true);
      await pumpEventQueue();
      api.sent.clear();
      link.onMessage(
        2,
        jsonEncode({
          'v': 1,
          'id': 12,
          'type': 'offerAction',
          'token': token,
          'action': 'save',
        }),
      );
      await pumpEventQueue(times: 50);
      expect(api.sent.last.$2['result'], 'failed');
    });

    BrowserBridge bridge() => container.read(browserBridgeProvider.notifier);

    Future<String> offerOn(int connection) async {
      api.sent.clear();
      link.onMessage(
        connection,
        jsonEncode({'v': 1, ...offer(origin: 'https://gitlab.com')}),
      );
      for (var i = 0; i < 200 && api.sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      return api.sent.last.$2['token']! as String;
    }

    test('bağlantı kopunca yalnızca onun önerileri silinir', () async {
      link.onConnection(2, true);
      await pumpEventQueue();
      final first = await offerOn(1);
      final second = await offerOn(2);
      expect(bridge().heldOffers, {first, second});
      link.onConnection(1, false);
      await pumpEventQueue();
      expect(bridge().heldOffers, {second});
    });

    test('bağlantı kopunca bekleyen düzenleme silinmez', () async {
      container.read(vaultControllerProvider.notifier).lock();
      await pumpEventQueue();
      final token = (await ask(offer()))['token']! as String;
      expect(await act(token, 'edit'), 'editing');
      link.onConnection(1, false);
      await pumpEventQueue();
      expect(bridge().hasPendingEdit, isTrue);
    });

    test('yanıtı beklerken kopan bağlantının önerisi tutulmaz', () async {
      link
        ..onMessage(1, jsonEncode({'v': 1, ...offer()}))
        ..onConnection(1, false);
      await pumpEventQueue(times: 50);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(bridge().heldOffers, isEmpty);
    });

    test('gerçek veritabanında tarayıcı parola güncellemesi senkronun yazdığı '
        'alanları ezmez', () async {
      final db = VaultDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final store = VaultStore(db);
      final session = service.newSession();
      var now = DateTime.utc(2026, 11, 20, 12);
      final repo = LoginRepository(
        store: store,
        session: session,
        sodium: sodium,
        clock: () => now,
      );
      final item = await repo.add(
        const LoginContent(
          name: 'GitHub',
          username: 'furkan',
          password: 'parola-GitHub',
          urls: ['https://github.com/login'],
        ),
      );
      final realApi = FakeBrowserApi();
      final realLink = BrowserLink(realApi, listen: false);
      final realContainer = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(VaultOpen(session)),
          loginRepositoryFactoryProvider.overrideWithValue((_) => repo),
          publicSuffixListProvider.overrideWith((ref) => psl),
          browserLinkProvider.overrideWithValue(realLink),
          desktopBridgeProvider.overrideWithValue(
            DesktopBridge(desktop, listen: false),
          ),
          quickFillChoicesProvider.overrideWithValue(
            QuickFillChoices(store, sodium),
          ),
          lockClockProvider.overrideWithValue(clock),
          lockedSiteIndexFileProvider.overrideWithValue(indexFile),
          neverSaveSitesFileProvider.overrideWithValue(neverFile),
        ],
      );
      addTearDown(realContainer.dispose);
      realContainer
        ..listen(browserBridgeProvider, (_, _) {})
        ..listen(quickFillControllerProvider, (_, _) {})
        ..listen(loginsControllerProvider, (_, _) {});
      realLink.onConnection(1, true);
      for (
        var i = 0;
        i < 100 &&
            realContainer.read(loginsControllerProvider) is! LoginsLoaded;
        i++
      ) {
        await pumpEventQueue();
      }
      realApi.sent.clear();
      realLink.onMessage(1, jsonEncode({'v': 1, ...offer(username: 'furkan')}));
      for (var i = 0; i < 100 && realApi.sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      final token = realApi.sent.last.$2['token']! as String;

      // Şerit açıkken senkron doğrudan veritabanını günceller; liste eski.
      now = now.add(const Duration(minutes: 1));
      await repo.updateMetadata(
        item,
        item.content.copyWith(
          notes: 'senkron-notu',
          favorite: true,
          folder: 'Geliştirme',
        ),
      );

      now = now.add(const Duration(minutes: 1));
      realApi.sent.clear();
      realLink.onMessage(
        1,
        jsonEncode({
          'v': 1,
          'id': 12,
          'type': 'offerAction',
          'token': token,
          'action': 'save',
        }),
      );
      for (var i = 0; i < 100 && realApi.sent.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(realApi.sent.last.$2['result'], 'updated');

      final saved = (await repo.loadAll()).items.single.content;
      expect(saved.password, 'yeni-parola');
      expect(saved.passwordHistory.single.password, 'parola-GitHub');
      expect(saved.notes, 'senkron-notu');
      expect(saved.favorite, isTrue);
      expect(saved.folder, 'Geliştirme');
    });
  });

  // Olay gelmese de süresi dolan şifre bellekten silinir.
  group('kaydetme önerisinin süresi', () {
    /// Zamanlayıcıların sahte zamanda kurulması için kapsayıcı [FakeAsync]
    /// içinde yaratılır; disk işi yapan dosyalar verilmez.
    void timed(
      void Function(
        FakeAsync async,
        BrowserBridge bridge,
        ProviderContainer container,
      )
      body,
    ) {
      FakeAsync().run((async) {
        final timedLink = BrowserLink(api = FakeBrowserApi(), listen: false);
        link = timedLink;
        final container =
            ProviderContainer(
                overrides: [
                  vaultServiceProvider.overrideWithValue(service),
                  initialVaultStatusProvider.overrideWithValue(
                    VaultOpen(service.newSession()),
                  ),
                  loginRepositoryFactoryProvider.overrideWithValue(
                    (_) => FakeLoginRepository(items: []),
                  ),
                  publicSuffixListProvider.overrideWith((ref) => psl),
                  browserLinkProvider.overrideWithValue(timedLink),
                  desktopBridgeProvider.overrideWithValue(
                    DesktopBridge(desktop, listen: false),
                  ),
                  lockClockProvider.overrideWithValue(clock),
                ],
              )
              ..listen(browserBridgeProvider, (_, _) {})
              ..listen(loginsControllerProvider, (_, _) {});
        timedLink.onConnection(1, true);
        async.flushMicrotasks();
        body(async, container.read(browserBridgeProvider.notifier), container);
        container.dispose();
        async.flushMicrotasks();
      });
    }

    void send(FakeAsync async, Map<String, Object?> message) {
      link.onMessage(1, jsonEncode({'v': 1, ...message}));
      async.flushMicrotasks();
    }

    String offered(FakeAsync async) {
      send(async, {
        'id': 11,
        'type': 'offer',
        'origin': 'https://gitlab.com',
        'username': 'yeni',
        'password': 'yeni-parola',
      });
      return api.sent.last.$2['token']! as String;
    }

    void pass(FakeAsync async, Duration duration) {
      clock.advance(duration);
      async.elapse(duration);
    }

    test('olay gelmeden süresi dolan öneri silinir, sonraki kalır', () {
      timed((async, bridge, _) {
        final first = offered(async);
        pass(async, const Duration(minutes: 1));
        final second = offered(async);
        expect(bridge.heldOffers, {first, second});
        pass(async, const Duration(minutes: 1, seconds: 1));
        expect(bridge.heldOffers, {second});
        pass(async, const Duration(minutes: 1));
        expect(bridge.heldOffers, isEmpty);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('olay gelmeden süresi dolan bekleyen düzenleme silinir', () {
      timed((async, bridge, container) {
        container.read(vaultControllerProvider.notifier).lock();
        async.flushMicrotasks();
        final token = offered(async);
        send(async, {
          'id': 12,
          'type': 'offerAction',
          'token': token,
          'action': 'edit',
        });
        expect(bridge.hasPendingEdit, isTrue);
        pass(async, BrowserBridge.editLifetime - const Duration(seconds: 2));
        expect(bridge.hasPendingEdit, isTrue);
        pass(async, const Duration(seconds: 3));
        expect(bridge.hasPendingEdit, isFalse);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('erken dönen zamanlayıcı silmez, geç dönen siler', () {
      timed((async, bridge, _) {
        final token = offered(async);
        // Saat ilerlemeden dönen zamanlayıcılar.
        async.elapse(const Duration(minutes: 10));
        expect(bridge.heldOffers, {token});
        // Uyku: saat ilerlemiş, zamanlayıcı ancak sonradan dönüyor.
        clock.advance(const Duration(hours: 1));
        async.elapse(const Duration(seconds: 15));
        expect(bridge.heldOffers, isEmpty);
      });
    });

    test('Hello beklerken süre dolsa da süren kaydetme tamamlanır', () {
      timed((async, bridge, container) {
        final gate = Completer<void>();
        service
          ..biometricSupportValue = BiometricSupport.available
          ..biometricEnabled = true
          ..nextBiometric = const BiometricSuccess(null)
          ..biometricGate = gate;
        container.read(vaultControllerProvider.notifier).lock();
        async.flushMicrotasks();
        final token = offered(async);
        send(async, {
          'id': 12,
          'type': 'offerAction',
          'token': token,
          'action': 'save',
        });
        pass(async, BrowserBridge.tokenLifetime + const Duration(seconds: 1));
        expect(bridge.heldOffers, isEmpty);
        gate.complete();
        async.elapse(const Duration(seconds: 5));
        expect(api.sent.last.$2['result'], 'saved');
      });
    });

    test('offerDone ile liste boşalınca zamanlayıcı durur', () {
      timed((async, bridge, _) {
        final token = offered(async);
        send(async, {'type': 'offerDone', 'token': token});
        expect(bridge.heldOffers, isEmpty);
        expect(async.pendingTimers, isEmpty);
      });
    });

    test('kapanışta liste temizlenir, bekleyen zamanlayıcı kalmaz', () {
      timed((async, bridge, container) {
        container.read(vaultControllerProvider.notifier).lock();
        async.flushMicrotasks();
        final token = offered(async);
        send(async, {
          'id': 12,
          'type': 'offerAction',
          'token': token,
          'action': 'edit',
        });
        offered(async);
        container.dispose();
        async.flushMicrotasks();
        expect(bridge.heldOffers, isEmpty);
        expect(bridge.hasPendingEdit, isFalse);
        expect(async.pendingTimers, isEmpty);
      });
    });
  });
}
