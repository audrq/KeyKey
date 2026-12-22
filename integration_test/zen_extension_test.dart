import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:keykey/core/platform/browser_link.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/features/autofill/application/browser_bridge.dart';
import 'package:keykey/features/autofill/application/quick_fill_controller.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:sodium/sodium_sumo.dart';

import '../test/support/fake_desktop_api.dart';
import '../test/support/fake_vault_service.dart';

/// Uçtan uca: gerçek tarayıcı (Zen ya da Firefox), gerçek eklenti, gerçek
/// köprü ve boru. Tarayıcı `web-ext run` ile **tek kullanımlık bir
/// profille** açılır; kullanıcının profiline dokunulmaz. Sayfa bu testin
/// sunduğu bir giriş sayfasıdır (`http://localhost`), kutulara yazılan
/// değeri teste geri bildirir.
///
/// Yalnızca elle: `KEYKEY_ZEN_E2E` tarayıcının yolunu verir, araç önceden
/// kurulur (`npm ci --ignore-scripts`, resources/scripts/eklenti).
/// `KEYKEY_TEST_INSTANCE=1` ile boru adına `-deneme` eklenir ve kurulu
/// KeyKey açıkken de çalışır:
/// `KEYKEY_ZEN_E2E="C:\Program Files\Mozilla Firefox\firefox.exe"
/// KEYKEY_TEST_INSTANCE=1 flutter test -d windows
/// integration_test/zen_extension_test.dart`.
/// Tasarım: resources/docs/tarayici-eklentisi.md, "Denemeler".
const _key =
    r'HKCU\Software\Mozilla\NativeMessagingHosts\io.github.aaudraa.keykey';

final _safeExeName = RegExp(r'^[A-Za-z0-9._-]+\.exe$', caseSensitive: false);

/// Yalnızca web-ext'in açtığı tarayıcı: verilen exe adı, hata ayıklama
/// sunucusu ve %TEMP% altındaki profille. Kullanıcının kendi Zen/Firefox
/// oturumuna dokunmaz.
const _killTestBrowser = r'''
$exe = $env:KEYKEY_E2E_EXE
if ([string]::IsNullOrWhiteSpace($exe)) { exit 0 }
$escaped = $exe.Replace("'", "''")
Get-CimInstance Win32_Process -Filter "Name='$escaped'" |
  Where-Object { $_.CommandLine -like '*-start-debugger-server*' -and
                 $_.CommandLine -like '*\AppData\Local\Temp\*' } |
  ForEach-Object { taskkill /T /F /PID $_.ProcessId }
''';

const _page = '''
<!doctype html>
<meta charset="utf-8">
<title>KeyKey deneme girişi</title>
<form>
  <input id="u" type="email" autocomplete="username">
  <input id="p" type="password">
</form>
<!-- Faz 9: kayıt formu; sayfa doldurmadan sonra kendisi gönderir
     (requestSubmit tarayıcının gerçek submit olayını üretir). -->
<form id="kayit">
  <input id="ku" type="email" autocomplete="username">
  <input id="kp" type="password" autocomplete="new-password">
  <input id="kp2" type="password" autocomplete="new-password">
</form>
<script>
  // İçerik betiği sayfa yüklendikten sonra gelir; odak ondan sonra.
  setTimeout(() => document.getElementById('p').focus(), 2000);
  for (const id of ['u', 'p']) {
    document.getElementById(id).addEventListener('change', (e) =>
      fetch('/report?' + id + '=' + encodeURIComponent(e.target.value)));
  }
  document.getElementById('kayit').addEventListener('submit', (e) => {
    e.preventDefault();
    fetch('/report?submitted=1');
  });
  fetch('/kaydet-bekle').then(() => {
    document.getElementById('ku').value = 'yeni@example.com';
    document.getElementById('kp').value = 'yeni-parola';
    document.getElementById('kp2').value = 'yeni-parola';
    document.getElementById('kayit').requestSubmit();
  });
</script>
''';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final browserPath = Platform.environment['KEYKEY_ZEN_E2E'];
  final browserExe = browserPath?.split(RegExp(r'[/\\]')).last.trim();
  final testInstance = Platform.environment['KEYKEY_TEST_INSTANCE'] == '1';

  late SodiumSumo sodium;
  HttpServer? server;
  final reports = StreamController<Map<String, String>>.broadcast();
  // Sayfa kayıt formunu doldurmadan önce bunu bekler (Faz 9).
  final submitNow = Completer<void>();
  Process? webExt;
  String? previous;
  String? previousManifest;
  var registryCaptured = false;
  var cleaned = false;

  Future<void> restoreHostRegistration() async {
    if (!registryCaptured) return;
    if (previous == null) {
      await Process.run('reg', ['delete', _key, '/f']);
    } else {
      await Process.run('reg', ['add', _key, '/ve', '/d', previous!, '/f']);
      if (previousManifest != null) {
        File(previous!).writeAsStringSync(previousManifest!);
      }
    }
  }

  /// Temizlik testin içinde: integration_test sonucu son testten hemen
  /// sonra bildirir, süren bir tearDownAll yarıda kesilir. Köprü kaydı
  /// her çıkış yolunda (test düşse ya da başka bir adım hata verse de)
  /// aynen geri yazılır.
  Future<void> cleanUp() async {
    if (cleaned) return;
    cleaned = true;
    try {
      if (webExt != null) {
        // Yalnızca bu testin açtığı web-ext ve onun tarayıcısı.
        try {
          await Process.run('taskkill', ['/T', '/F', '/PID', '${webExt!.pid}']);
        } on Exception catch (_) {}
        webExt = null;
      }
      // web-ext tarayıcıyı ayrık başlatır; geçici profilli süreç verilen exe
      // adı, hata ayıklama sunucusu ve %TEMP% altındaki profilden tanınır.
      if (browserExe != null && _safeExeName.hasMatch(browserExe)) {
        try {
          await Process.run(
            'powershell',
            ['-NoProfile', '-Command', _killTestBrowser],
            environment: {'KEYKEY_E2E_EXE': browserExe},
          );
        } on Exception catch (_) {}
      }
      try {
        await server?.close(force: true);
      } on Exception catch (_) {}
      server = null;
    } finally {
      await restoreHostRegistration();
    }
  }

  setUpAll(() async {
    if (browserPath == null) return;
    sodium = await SodiumSumoInit.init();
    final query = await Process.run('reg', ['query', _key, '/ve']);
    previous = RegExp(r'REG_SZ\s+(.+)')
        .firstMatch('${query.stdout}')
        ?.group(1)
        ?.trim();
    // Test kopyası köprü kaydını (JSON) kendi derlemesine yönlendirir; kurulu
    // KeyKey'in kaydı test bitince aynen geri yazılır.
    final manifest = previous == null ? null : File(previous!);
    if (manifest != null && manifest.existsSync()) {
      previousManifest = manifest.readAsStringSync();
    }
    registryCaptured = true;
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) async {
        if (request.uri.path == '/kaydet-bekle') await submitNow.future;
        if (request.uri.path == '/report') {
          reports.add(request.uri.queryParameters);
        }
        request.response.headers.contentType = ContentType.html;
        unawaited(
          (request.response..write(request.uri.path == '/' ? _page : ''))
              .close(),
        );
      });
  });

  tearDownAll(() async {
    await cleanUp();
  });

  testWidgets(
    'eklenti bağlanır, öneri ister ve kayıt sayfaya dolar',
    skip: browserPath == null,
    (tester) async {
      final service = FakeVaultService(sodium);
      final link = BrowserLink(BrowserApi());
      final origin = 'http://localhost:${server!.port}';
      final container = ProviderContainer(
        overrides: [
          vaultServiceProvider.overrideWithValue(service),
          initialVaultStatusProvider.overrideWithValue(
            VaultOpen(service.newSession()),
          ),
          loginRepositoryFactoryProvider.overrideWithValue(
            (_) => FakeLoginRepository(
              items: [
                LoginItem(
                  id: Uint8List.fromList([1]),
                  content: const LoginContent(
                    name: 'Deneme',
                    username: 'furkan@example.com',
                    password: 'deneme-parolasi',
                    urls: ['http://localhost'],
                  ),
                  createdAt: DateTime(2026),
                  updatedAt: DateTime(2026),
                ),
              ],
            ),
          ),
          browserLinkProvider.overrideWithValue(link),
          desktopBridgeProvider.overrideWithValue(
            DesktopBridge(FakeDesktopApi(), listen: false),
          ),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(() => tester.runAsync(cleanUp));
      container
        ..listen(browserBridgeProvider, (_, _) {})
        ..listen(quickFillControllerProvider, (_, _) {})
        ..listen(loginsControllerProvider, (_, _) {});

      final suggest = link.messages
          .map((m) => (m.$1, jsonDecode(m.$2) as Map<String, Object?>))
          .firstWhere((m) => m.$2['type'] == 'suggest');
      final hello = link.messages
          .map((m) => jsonDecode(m.$2) as Map<String, Object?>)
          .firstWhere((m) => m['type'] == 'hello');
      await tester.runAsync(() async {
        try {
          // KEYKEY_TEST_INSTANCE=1 ise hata ayıklama derlemesi -deneme borusunu
          // kullanır ve kurulu KeyKey açıkken de çalışır; değilse boru adı
          // kurulu KeyKey'de kalır.
          if (!testInstance) {
            final others = await Process.run('powershell', [
              '-NoProfile',
              '-Command',
              [
                '(Get-Process keykey -ErrorAction SilentlyContinue |',
                'Where-Object { \$_.Id -ne $pid }).Count',
              ].join(' '),
            ]);
            expect(
              '${others.stdout}'.trim(),
              anyOf('', '0'),
              reason:
                  'Başka bir KeyKey açık: bildirim alanından Çık ile kapat '
                  'ya da KEYKEY_TEST_INSTANCE=1 ile çalıştır.',
            );
          }
          // Gerçek uygulama gibi bildirim alanı simgesi açık: simgenin
          // iletileri köprünün iletileriyle çakışmamalı (1.21.1'e kadar aynı
          // numaradaydılar ve simge köprünün olaylarını yutuyordu).
          await DesktopApi().setTrayTexts('Aç', 'Kilitle', 'Çık');
          // Boru sunucusu ve köprü kaydı.
          for (var i = 0; i < 50; i++) {
            if (container.read(browserBridgeProvider).available) break;
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          expect(container.read(browserBridgeProvider).available, isTrue);

          final webExtCmd = File(
            r'resources\scripts\eklenti\node_modules\.bin\web-ext.cmd',
          ).absolute.path;
          webExt = await Process.start(webExtCmd, [
            'run',
            '--source-dir',
            File('extension/manifest.json').absolute.parent.path,
            '--firefox',
            browserPath!,
            '--start-url',
            '$origin/',
            '--no-reload',
            '--no-input',
          ], runInShell: true);
          unawaited(webExt!.stdout.drain<void>());
          unawaited(webExt!.stderr.drain<void>());

          final helloMessage = await hello.timeout(const Duration(minutes: 2));
          expect(helloMessage['version'], isA<String>());
          debugPrint(
            'Tarayıcı eklentisi bağlandı: $browserExe '
            '(sürüm ${helloMessage['version']})',
          );

          // Sayfa parola kutusuna odaklanır: liste öneri ister.
          final (connection, ask) = await suggest.timeout(
            const Duration(seconds: 30),
          );
          expect(ask['origin'], origin);
          expect(ask['field'], 'password');

          final frame = BrowserFrame.fromMessage(connection, ask)!;
          final bridge = container.read(browserBridgeProvider.notifier);

          // Köken tutmazsa hiçbir şey yazılmaz.
          final wrong = BrowserFrame(
            connection: frame.connection,
            tabId: frame.tabId,
            frameId: frame.frameId,
            origin: WebOrigin.parse('http://localhost:1')!,
          );
          final refused = await bridge.fill(
            wrong,
            const LoginContent(name: 'x', username: 'kotu', password: 'kotu'),
            [QuickFillStep.username, QuickFillStep.password],
          );
          expect(refused, TypeResult.windowChanged);

          final values = <String, String>{};
          final both = reports.stream.listen(values.addAll);
          final result = await bridge.fill(
            frame,
            const LoginContent(
              name: 'Deneme',
              username: 'furkan@example.com',
              password: 'deneme-parolasi',
            ),
            [QuickFillStep.username, QuickFillStep.password],
          );
          expect(result, TypeResult.ok);
          for (var i = 0; i < 50 && values.length < 2; i++) {
            await Future<void>.delayed(const Duration(milliseconds: 100));
          }
          await both.cancel();
          expect(values, {'u': 'furkan@example.com', 'p': 'deneme-parolasi'});

          // Faz 9: sayfa kayıt formunu gönderir; eklenti KeyKey'e kaydetmeyi
          // sorar, KeyKey token verir ve şerit açılır (şeride tıklama gerçek
          // kullanıcı ister; o adım proje sahibinin denemesinde).
          final offer = link.messages
              .map((m) => jsonDecode(m.$2) as Map<String, Object?>)
              .firstWhere((m) => m['type'] == 'offer');
          submitNow.complete();
          final asked = await offer.timeout(const Duration(seconds: 30));
          expect(asked['origin'], origin);
          expect(asked['username'], 'yeni@example.com');
          expect(asked['password'], 'yeni-parola');
        } finally {
          await cleanUp();
        }
      });
    },
    timeout: const Timeout(Duration(minutes: 5)),
  );
}
