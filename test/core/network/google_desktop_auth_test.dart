import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hashes;
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/google_desktop_auth.dart';
import 'package:keykey/core/network/sync_transport.dart';

/// Masaüstünde Google girişi: tarayıcı, 127.0.0.1'e dönüş, PKCE. Google'ın
/// jeton ucunu yerel bir sunucu taklit eder; tarayıcıyı da test oynar.
/// Tasarım: resources/docs/windows.md, "Google Drive (masaüstü)".
void main() {
  late HttpServer google;
  late List<Map<String, String>> tokenRequests;
  late Future<void> Function(HttpRequest request) onToken;

  setUp(() async {
    tokenRequests = [];
    onToken = (request) async {
      request.response
        ..headers.contentType = ContentType.json
        ..write(
          jsonEncode({
            'access_token': 'erisim-jetonu',
            'expires_in': 3599,
            'refresh_token': 'yenileme-jetonu',
            'token_type': 'Bearer',
          }),
        );
      await request.response.close();
    };
    google = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen((request) async {
        tokenRequests.add(
          Uri.splitQueryString(await utf8.decodeStream(request)),
        );
        await onToken(request);
      });
  });

  tearDown(() => google.close(force: true));

  Uri tokenEndpoint() => Uri.parse('http://127.0.0.1:${google.port}/token');

  /// Tarayıcının yerine: açılan adresi kaydeder ve [respond] ile dönüş
  /// adresine istek yapar.
  ({GoogleDesktopAuth auth, List<Uri> opened}) build({
    FutureOr<Map<String, String>?> Function(Uri url)? respond,
    Duration timeout = const Duration(minutes: 5),
    bool browserOpens = true,
  }) {
    final opened = <Uri>[];
    final auth = GoogleDesktopAuth(
      clientId: 'istemci.apps.googleusercontent.com',
      clientSecret: 'istemci-sirri',
      tokenEndpoint: tokenEndpoint(),
      timeout: timeout,
      openBrowser: (url) async {
        opened.add(url);
        if (!browserOpens) return false;
        final query = await respond?.call(url);
        if (query != null) {
          unawaited(() async {
            final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
            final client = HttpClient();
            try {
              final request = await client.getUrl(
                redirect.replace(queryParameters: query),
              );
              final response = await request.close();
              await response.drain<void>();
            } on IOException {
              // Dinleyici kapanmış olabilir.
            } finally {
              client.close(force: true);
            }
          }());
        }
        return true;
      },
    );
    return (auth: auth, opened: opened);
  }

  Map<String, String> approve(Uri url) => {
    'code': 'yetki-kodu',
    'state': url.queryParameters['state']!,
  };

  test('giriş adresi PKCE, state, kapsam ve hesap listesiyle', () async {
    final (:auth, :opened) = build(respond: approve);
    final grant = await auth.signIn();

    final url = opened.single;
    expect(url.origin, 'https://accounts.google.com');
    expect(url.path, '/o/oauth2/v2/auth');
    final query = url.queryParameters;
    expect(query['client_id'], 'istemci.apps.googleusercontent.com');
    expect(query['response_type'], 'code');
    expect(query['scope'], 'https://www.googleapis.com/auth/drive.appdata');
    expect(query['access_type'], 'offline');
    expect(query['code_challenge_method'], 'S256');
    expect(query['prompt'], 'select_account consent');
    expect(query.containsKey('login_hint'), isFalse);
    expect(query['state'], hasLength(greaterThanOrEqualTo(32)));
    final redirect = Uri.parse(query['redirect_uri']!);
    expect(redirect.scheme, 'http');
    expect(redirect.host, '127.0.0.1');
    expect(redirect.path, '/');

    expect(grant!.refreshToken, 'yenileme-jetonu');
    expect(grant.accessToken, 'erisim-jetonu');

    // Jeton isteği PKCE doğrulayıcısını taşıyor ve meydan okumayla uyuşuyor.
    final request = tokenRequests.single;
    expect(request['grant_type'], 'authorization_code');
    expect(request['code'], 'yetki-kodu');
    expect(request['client_secret'], 'istemci-sirri');
    expect(request['redirect_uri'], query['redirect_uri']);
    final verifier = request['code_verifier']!;
    final challenge = base64Url
        .encode(hashes.sha256.convert(ascii.encode(verifier)).bytes)
        .replaceAll('=', '');
    expect(query['code_challenge'], challenge);
  });

  test('yeniden bağlanırken kayıtlı hesap önerilir', () async {
    final (:auth, :opened) = build(respond: approve);
    await auth.signIn(loginHint: 'furkan@example.com');
    final query = opened.single.queryParameters;
    expect(query['login_hint'], 'furkan@example.com');
    expect(query['prompt'], 'consent');
  });

  /// Dönüş adresine [query] ile istek; durum kodu ve sayfa.
  Future<(int, String)> visit(Uri url, Map<String, String> query) async {
    final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
    final client = HttpClient();
    try {
      final request = await client.getUrl(
        redirect.replace(queryParameters: query),
      );
      final response = await request.close();
      return (response.statusCode, await utf8.decodeStream(response));
    } finally {
      client.close(force: true);
    }
  }

  for (final (name, forged) in [
    ('yanlış state', {'code': 'sahte-kod', 'state': 'baskasi'}),
    ('yanlış state ile hata', {'error': 'access_denied', 'state': 'baskasi'}),
    ('state yok', {'code': 'sahte-kod'}),
  ]) {
    test('$name: 400, giriş iptal olmaz, asıl dönüş beklenir', () async {
      final url = Completer<Uri>();
      final (:auth, opened: _) = build(
        respond: (opened) {
          url.complete(opened);
          return null;
        },
      );
      final pending = auth.signIn();
      final (status, page) = await visit(await url.future, forged);
      expect(status, HttpStatus.badRequest);
      expect(page, isNot(contains('KeyKey')));
      expect(tokenRequests, isEmpty);

      final (ok, _) = await visit(await url.future, approve(await url.future));
      expect(ok, HttpStatus.ok);
      expect(await pending, isNotNull);
      expect(tokenRequests.single['code'], 'yetki-kodu');
    });
  }

  // `HttpClient` bozuk kodlamayı düzelterek gönderir: istek ham soketle.
  for (final bad in ['state=%', 'state=%zz', 'state=%FF', '%=1']) {
    test('bozuk yüzde kodu ($bad): 400, dinleme sürer', () async {
      final url = Completer<Uri>();
      final (:auth, opened: _) = build(
        respond: (opened) {
          url.complete(opened);
          return null;
        },
      );
      final pending = auth.signIn();
      final redirect = Uri.parse(
        (await url.future).queryParameters['redirect_uri']!,
      );
      final socket = await Socket.connect(
        InternetAddress.loopbackIPv4,
        redirect.port,
      );
      addTearDown(socket.destroy);
      socket.write(
        'GET /?$bad HTTP/1.1\r\n'
        'Host: 127.0.0.1\r\n'
        'Connection: close\r\n\r\n',
      );
      final reply = await utf8
          .decodeStream(socket)
          .timeout(const Duration(seconds: 5));
      expect(reply, startsWith('HTTP/1.1 400'));
      expect(tokenRequests, isEmpty);

      final (ok, _) = await visit(await url.future, approve(await url.future));
      expect(ok, HttpStatus.ok);
      expect(await pending, isNotNull);
    });
  }

  test('yanlış state sonrasında da zaman aşımı çalışır', () async {
    final url = Completer<Uri>();
    final (:auth, opened: _) = build(
      timeout: const Duration(seconds: 1),
      respond: (opened) {
        url.complete(opened);
        return null;
      },
    );
    final pending = auth.signIn();
    await visit(await url.future, {'code': 'sahte-kod', 'state': 'baskasi'});
    expect(await pending, isNull);
    expect(tokenRequests, isEmpty);
  });

  test('yanlış state sonrasında da vazgeçilebilir', () async {
    final url = Completer<Uri>();
    final (:auth, opened: _) = build(
      respond: (opened) {
        url.complete(opened);
        return null;
      },
    );
    final pending = auth.signIn();
    await visit(await url.future, {'code': 'sahte-kod', 'state': 'baskasi'});
    auth.cancel();
    expect(await pending, isNull);
    expect(tokenRequests, isEmpty);
  });

  test('kullanıcı izin vermezse null', () async {
    final (:auth, opened: _) = build(
      respond: (url) => {
        'error': 'access_denied',
        'state': url.queryParameters['state']!,
      },
    );
    expect(await auth.signIn(), isNull);
    expect(tokenRequests, isEmpty);
  });

  test('tarayıcı açılamazsa null', () async {
    final (:auth, opened: _) = build(browserOpens: false);
    expect(await auth.signIn(), isNull);
  });

  test('zaman aşımında null ve dinleyici kapanır', () async {
    late Uri redirect;
    final (:auth, opened: _) = build(
      timeout: const Duration(milliseconds: 300),
      respond: (url) {
        redirect = Uri.parse(url.queryParameters['redirect_uri']!);
        return null;
      },
    );
    expect(await auth.signIn(), isNull);
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, redirect.port),
      throwsA(isA<SocketException>()),
    );
  });

  test('ikinci giriş birinciyi iptal eder', () async {
    final first = Completer<Uri>();
    late GoogleDesktopAuth auth;
    var calls = 0;
    auth = GoogleDesktopAuth(
      clientId: 'istemci',
      clientSecret: 'sir',
      tokenEndpoint: tokenEndpoint(),
      openBrowser: (url) async {
        calls++;
        if (calls == 1) {
          first.complete(url);
          return true;
        }
        final redirect = Uri.parse(url.queryParameters['redirect_uri']!);
        final client = HttpClient();
        unawaited(() async {
          try {
            final request = await client.getUrl(
              redirect.replace(queryParameters: approve(url)),
            );
            await (await request.close()).drain<void>();
          } finally {
            client.close(force: true);
          }
        }());
        return true;
      },
    );
    final pending = auth.signIn();
    final firstUrl = await first.future;
    final second = await auth.signIn();

    expect(await pending, isNull);
    expect(second, isNotNull);
    final oldPort = Uri.parse(firstUrl.queryParameters['redirect_uri']!).port;
    await expectLater(
      Socket.connect(InternetAddress.loopbackIPv4, oldPort),
      throwsA(isA<SocketException>()),
    );
  });

  test('yenileme jetonu gelmezse hata', () async {
    onToken = (request) async {
      request.response
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'access_token': 'a', 'expires_in': 3599}));
      await request.response.close();
    };
    final (:auth, opened: _) = build(respond: approve);
    await expectLater(auth.signIn(), throwsA(isA<DesktopAuthFailed>()));
  });

  test('yenileme erişim jetonu veriyor', () async {
    final (:auth, opened: _) = build();
    final token = await auth.refresh('yenileme-jetonu');
    expect(token.accessToken, 'erisim-jetonu');
    expect(token.expiresAt.isAfter(DateTime.now()), isTrue);
    expect(tokenRequests.single['grant_type'], 'refresh_token');
    expect(tokenRequests.single['refresh_token'], 'yenileme-jetonu');
  });

  test('Google yenileme jetonunu reddederse DesktopAuthRevoked', () async {
    onToken = (request) async {
      request.response
        ..statusCode = HttpStatus.badRequest
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'error': 'invalid_grant'}));
      await request.response.close();
    };
    final (:auth, opened: _) = build();
    await expectLater(
      auth.refresh('yenileme-jetonu'),
      throwsA(isA<DesktopAuthRevoked>()),
    );
  });

  test('sunucu hatası ve bağlantı hatası çevrimdışı sayılır', () async {
    onToken = (request) async {
      request.response.statusCode = HttpStatus.serviceUnavailable;
      await request.response.close();
    };
    final (:auth, opened: _) = build();
    await expectLater(
      auth.refresh('yenileme-jetonu'),
      throwsA(
        isA<SyncTransportException>().having(
          (error) => error.kind,
          'kind',
          SyncFailureKind.offline,
        ),
      ),
    );

    await google.close(force: true);
    await expectLater(
      auth.refresh('yenileme-jetonu'),
      throwsA(
        isA<SyncTransportException>().having(
          (error) => error.kind,
          'kind',
          SyncFailureKind.offline,
        ),
      ),
    );
  });

  test('jetonlar ve hatalar yazdırılınca gizli bilgi görünmez', () async {
    final (:auth, opened: _) = build(respond: approve);
    final grant = (await auth.signIn())!;
    final token = await auth.refresh(grant.refreshToken);
    for (final text in [
      '$grant',
      '$token',
      '${const DesktopAuthRevoked()}',
      '${const DesktopAuthFailed()}',
    ]) {
      for (final secret in [
        'erisim-jetonu',
        'yenileme-jetonu',
        'yetki-kodu',
        'istemci-sirri',
      ]) {
        expect(text, isNot(contains(secret)), reason: text);
      }
    }
  });
}
