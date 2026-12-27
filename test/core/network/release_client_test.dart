import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/release_client.dart';

/// KeyKey'in sitesinden güncelleme denetimi ve kurucunun indirilmesi
/// (resources/docs/masaustu-doldurma.md, "Güncelleme").
void main() {
  final fixture = File('test/fixtures/release_latest.json').readAsStringSync();
  Map<String, Object?> json() => jsonDecode(fixture) as Map<String, Object?>;

  group('parseLatestRelease', () {
    ReleaseInfo? parse(Object? value) =>
        parseLatestRelease(value, currentVersion: '1.26.0+43');

    test('adresleri yanıttan bağımsız kurar', () {
      final info = parse(json()..['url'] = 'https://example.org/x.exe')!;
      expect(info.version, '1.26.1');
      expect(info.page, Uri.parse('https://audrqq.com/keykey/yenilikler/'));
      expect(
        info.installerUrl,
        Uri.parse(
          'https://audrqq.com/keykey/indir/'
          'KeyKey-1.26.1-windows-x64-kurulum.exe',
        ),
      );
      expect(
        info.sha256,
        '1b55322255535f2fe1c44a34b5c810377803efaac4b2d023ee4f8a2bd7f0f7d1',
      );
      expect(info.size, 14537444);
    });

    test('eski ve eşit sürümleri sayısal olarak eler', () {
      for (final current in ['1.26.1', '1.26.1+44', '1.27.0', '?']) {
        expect(parseLatestRelease(json(), currentVersion: current), isNull);
      }
      expect(parseLatestRelease(json(), currentVersion: '1.9.0'), isNotNull);
    });

    test('dosya adı uysa bile sürüm tam üç sayı olmalı', () {
      for (final version in [
        'v1.26.1',
        '1.27',
        '1.26.1-beta',
        '1.26.1+44',
        '1.26.1.0',
        '1.26.1\n',
        '1.26.9999999999999999999999999999999999999999',
      ]) {
        final value = json()
          ..['surum'] = version
          ..['dosya'] = 'KeyKey-$version-windows-x64-kurulum.exe';
        expect(parse(value), isNull, reason: version);
      }
    });

    test('yanıltıcı dosya adı reddedilir', () {
      const name = 'KeyKey-1.26.1-windows-x64-kurulum.exe';
      for (final file in [
        '../$name',
        'https://example.org/$name',
        '$name.exe',
        name.toLowerCase(),
        name.replaceFirst('1.26.1', '1.26.2'),
      ]) {
        expect(parse(json()..['dosya'] = file), isNull, reason: file);
      }
    });

    test('özet tam 64 küçük harfli onaltılık basamak olmalı', () {
      final valid = 'a' * 64;
      for (final sha in [
        valid.toUpperCase(),
        'a' * 63,
        'a' * 65,
        'g' * 64,
        '$valid\n',
      ]) {
        expect(parse(json()..['sha256'] = sha), isNull, reason: sha);
      }
    });

    test('boyut pozitif tam sayı ve en çok 100 MiB olmalı', () {
      for (final size in <Object>[-1, 0, 1.0, '1', maxInstallerBytes + 1]) {
        expect(parse(json()..['boyut'] = size), isNull);
      }
      expect(parse(json()..['boyut'] = maxInstallerBytes), isNotNull);
    });

    test('bozuk yanıt ve eksik alanlar reddedilir', () {
      expect(parse(null), isNull);
      expect(parse('x'), isNull);
      for (final field in json().keys) {
        expect(parse(json()..remove(field)), isNull, reason: field);
      }
    });
  });

  test('yalnızca KeyKey sitesinin indirme klasörüne izin verir', () {
    for (final url in [
      'https://audrqq.com/keykey/indir/surum.json',
      'https://audrqq.com:443/keykey/indir/a.exe',
    ]) {
      expect(isTrustedDownloadUrl(Uri.parse(url)), isTrue, reason: url);
    }
    for (final url in [
      'http://audrqq.com/keykey/indir/a',
      'https://example.org/keykey/indir/a',
      'https://audrqq.com.example.org/keykey/indir/a',
      'https://alt.audrqq.com/keykey/indir/a',
      'https://audrqq.com:444/keykey/indir/a',
      'https://user:pass@audrqq.com/keykey/indir/a',
      'https://audrqq.com/a',
      'https://audrqq.com/baska/indir/a',
      'https://audrqq.com/keykey/indirme/a',
      'https://audrqq.com/keykey/indir/../../baska/a',
      'https://audrqq.com/keykey/indir/%2e%2e/%2e%2e/baska/a',
    ]) {
      expect(isTrustedDownloadUrl(Uri.parse(url)), isFalse, reason: url);
    }
  });

  group('yerel sunucuyla', () {
    late HttpServer server;
    late Directory dir;
    final routes = <String, void Function(HttpResponse)>{};
    final agents = <String?>[];
    final accepts = <String?>[];

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        ..listen((request) async {
          accepts.add(request.headers.value(HttpHeaders.acceptHeader));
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
      accepts.clear();
      await server.close(force: true);
      await dir.delete(recursive: true);
    });

    Uri local(String path) => Uri.parse('http://127.0.0.1:${server.port}$path');

    ReleaseClient client() => ReleaseClient(
      currentVersion: '1.26.0',
      latestUri: local('/indir/surum.json'),
      isAllowedUrl: (uri) => uri.origin == local('/').origin,
    );

    ReleaseInfo info(List<int> bytes, {String path = '/kurulum.exe'}) =>
        ReleaseInfo(
          version: '1.26.1',
          page: local('/sayfa'),
          installerUrl: local(path),
          sha256: sha256.convert(bytes).toString(),
          size: bytes.length,
        );

    test('latest yanıtı okur, User-Agent sürümü taşır', () async {
      routes['/indir/surum.json'] = (r) => r.write(fixture);
      final latest = await client().latest();
      expect(latest?.version, '1.26.1');
      expect(agents.single, 'KeyKey/1.26.0');
      expect(accepts.single, 'application/json');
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

    test('ikinci yönlendirme yabancı alan adına gidemez', () async {
      final bytes = [0x4D, 0x5A, 7];
      routes['/yonlen'] = (r) => r
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, local('/kurulum.exe').path);
      routes['/kurulum.exe'] = (r) => r.add(bytes);
      final file = await client().download(info(bytes, path: '/yonlen'), dir);
      expect(await file.readAsBytes(), bytes);

      routes['/kurulum.exe'] = (r) => r
        ..statusCode = HttpStatus.found
        ..headers.set(HttpHeaders.locationHeader, 'https://example.org/x');
      await expectLater(
        client().download(info(bytes, path: '/yonlen'), dir),
        throwsA(
          isA<UpdateException>().having(
            (error) => error.message,
            'message',
            'izinsiz adres',
          ),
        ),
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
