import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/release_client.dart';

/// GitHub'dan güncelleme denetimi ve kurucunun indirilmesi
/// (resources/docs/masaustu-doldurma.md, "Güncelleme").
void main() {
  final fixture = File('test/fixtures/release_latest.json').readAsStringSync();
  Map<String, Object?> json() => jsonDecode(fixture) as Map<String, Object?>;
  Map<String, Object?> installerOf(Map<String, Object?> release) =>
      (release['assets']! as List).cast<Map<String, Object?>>().firstWhere(
        (a) => (a['name']! as String).endsWith('-kurulum.exe'),
      );

  group('parseLatestRelease', () {
    test('1.18.0 yanıtı 1.17.0 için güncellemedir', () {
      final info = parseLatestRelease(json(), currentVersion: '1.17.0')!;
      expect(info.version, '1.18.0');
      expect(
        info.page,
        Uri.parse('https://github.com/audrq/KeyKey/releases/tag/v1.18.0'),
      );
      expect(
        info.installerUrl,
        Uri.parse(
          'https://github.com/audrq/KeyKey/releases/download/v1.18.0/'
          'KeyKey-1.18.0-windows-x64-kurulum.exe',
        ),
      );
      expect(
        info.sha256,
        '1b55322255535f2fe1c44a34b5c810377803efaac4b2d023ee4f8a2bd7f0f7d1',
      );
      expect(info.size, 14376225);
    });

    test('aynı ya da yeni sürümde null; sürümler sayıyla karşılaştırılır', () {
      expect(parseLatestRelease(json(), currentVersion: '1.18.0'), isNull);
      expect(parseLatestRelease(json(), currentVersion: '1.19.0'), isNull);
      expect(parseLatestRelease(json(), currentVersion: '1.9.0'), isNotNull);
      expect(parseLatestRelease(json(), currentVersion: '1.18.0+26'), isNull);
    });

    test('ön sürüm etiketi, taslak ve ön yayın reddedilir', () {
      expect(
        parseLatestRelease(
          json()..['tag_name'] = 'v1.19.0-beta',
          currentVersion: '1.17.0',
        ),
        isNull,
      );
      expect(
        parseLatestRelease(json()..['prerelease'] = true, currentVersion: '1'),
        isNull,
      );
      expect(
        parseLatestRelease(json()..['draft'] = true, currentVersion: '1.17.0'),
        isNull,
      );
    });

    test('eksik ya da bozuk özet reddedilir', () {
      final missing = json();
      installerOf(missing).remove('digest');
      expect(parseLatestRelease(missing, currentVersion: '1.17.0'), isNull);
      final wrong = json();
      installerOf(wrong)['digest'] = 'sha1:abc';
      expect(parseLatestRelease(wrong, currentVersion: '1.17.0'), isNull);
    });

    test('yabancı adres reddedilir', () {
      final foreign = json();
      installerOf(foreign)['browser_download_url'] =
          'https://example.com/KeyKey-1.18.0-windows-x64-kurulum.exe';
      expect(parseLatestRelease(foreign, currentVersion: '1.17.0'), isNull);
    });

    test("100 MB'tan büyük kurucu reddedilir", () {
      final big = json();
      installerOf(big)['size'] = 101 * 1024 * 1024;
      expect(parseLatestRelease(big, currentVersion: '1.17.0'), isNull);
    });

    test('bozuk yanıt null', () {
      expect(parseLatestRelease(null, currentVersion: '1.17.0'), isNull);
      expect(parseLatestRelease('x', currentVersion: '1.17.0'), isNull);
      expect(
        parseLatestRelease({'tag_name': 'v2.0.0'}, currentVersion: '1.17.0'),
        isNull,
      );
    });
  });

  test('indirme yalnızca GitHub alanlarında ve https ile', () {
    expect(
      isTrustedDownloadUrl(
        Uri.parse('https://github.com/audrq/KeyKey/releases/download/x'),
      ),
      isTrue,
    );
    expect(
      isTrustedDownloadUrl(
        Uri.parse('https://objects.githubusercontent.com/a'),
      ),
      isTrue,
    );
    expect(
      isTrustedDownloadUrl(
        Uri.parse('https://release-assets.githubusercontent.com/a'),
      ),
      isTrue,
    );
    expect(isTrustedDownloadUrl(Uri.parse('http://github.com/a')), isFalse);
    expect(isTrustedDownloadUrl(Uri.parse('https://evil.com/a')), isFalse);
    expect(
      isTrustedDownloadUrl(Uri.parse('https://github.com.evil.com/a')),
      isFalse,
    );
  });

  group('yerel sunucuyla', () {
    late HttpServer server;
    late Directory dir;
    final routes = <String, void Function(HttpResponse)>{};
    final agents = <String?>[];

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((request) async {
          agents.add(request.headers.value(HttpHeaders.userAgentHeader));
          final route = routes[request.uri.path];
          if (route == null) {
            request.response.statusCode = 404;
          } else {
            route(request.response);
          }
          await request.response.close();
        });
      dir = await Directory.systemTemp.createTemp('kk_guncelleme');
    });

    tearDown(() async {
      routes.clear();
      agents.clear();
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    Uri local(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

    ReleaseClient client() => ReleaseClient(
      currentVersion: '1.17.0',
      latestUri: local('/latest'),
      isAllowedUrl: (uri) => !uri.path.contains('kotu'),
    );

    ReleaseInfo info(List<int> bytes, {String path = '/kurulum.exe'}) =>
        ReleaseInfo(
          version: '1.18.0',
          page: local('/sayfa'),
          installerUrl: local(path),
          sha256: sha256.convert(bytes).toString(),
          size: bytes.length,
        );

    test('latest yanıtı okur, User-Agent sürümü taşır', () async {
      routes['/latest'] = (r) => r.write(fixture);
      final latest = await client().latest();
      expect(latest?.version, '1.18.0');
      expect(agents.single, 'KeyKey/1.17.0');
    });

    test('özet ve MZ tutarsa dosya kalır', () async {
      final bytes = [0x4D, 0x5A, 1, 2, 3];
      routes['/kurulum.exe'] = (r) => r.add(bytes);
      final file = await client().download(info(bytes), dir);
      expect(await file.readAsBytes(), bytes);
    });

    test('özet tutmazsa dosya silinir', () async {
      final bytes = [0x4D, 0x5A, 1, 2, 3];
      routes['/kurulum.exe'] = (r) => r.add([0x4D, 0x5A, 9, 9, 9]);
      await expectLater(
        client().download(info(bytes), dir),
        throwsA(isA<UpdateVerificationException>()),
      );
      expect(dir.listSync(), isEmpty);
    });

    test('MZ ile başlamayan dosya reddedilir', () async {
      final bytes = [0x50, 0x4B, 1, 2, 3];
      routes['/kurulum.exe'] = (r) => r.add(bytes);
      await expectLater(
        client().download(info(bytes), dir),
        throwsA(isA<UpdateVerificationException>()),
      );
      expect(dir.listSync(), isEmpty);
    });

    test('bildirilen boyuttan büyük yanıt kesilir', () async {
      final bytes = [0x4D, 0x5A, 1, 2, 3];
      routes['/kurulum.exe'] = (r) => r.add([...bytes, ...bytes]);
      await expectLater(
        client().download(info(bytes), dir),
        throwsA(isA<UpdateVerificationException>()),
      );
      expect(dir.listSync(), isEmpty);
    });

    test('yönlendirme izlenir, izinsiz alana gitmez', () async {
      final bytes = [0x4D, 0x5A, 7];
      routes['/yonlen'] = (r) => r
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, local('/kurulum.exe').path);
      routes['/kurulum.exe'] = (r) => r.add(bytes);
      final file = await client().download(info(bytes, path: '/yonlen'), dir);
      expect(await file.readAsBytes(), bytes);

      routes['/yonlen'] = (r) => r
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, '/kotu');
      await expectLater(
        client().download(info(bytes, path: '/yonlen'), dir),
        throwsA(isA<UpdateException>()),
      );
    });
  });

  test(
    'isOlderVersion: sayısal karşılaştırma, bilinmeyen sürüm eski sayılmaz',
    () {
      expect(isOlderVersion('1.22.0', '1.23.0'), isTrue);
      expect(isOlderVersion('1.9.0', '1.10.0'), isTrue);
      expect(isOlderVersion('1.23.0', '1.23.0+34'), isFalse);
      expect(isOlderVersion('1.24.0', '1.23.0'), isFalse);
      expect(isOlderVersion('?', '1.23.0'), isFalse);
      expect(isOlderVersion('1.22.0', 'bozuk'), isFalse);
    },
  );
}
