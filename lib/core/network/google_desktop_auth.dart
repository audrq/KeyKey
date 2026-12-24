import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart' as hashes;
import 'package:keykey/core/network/sync_transport.dart';

/// Girişte alınan jetonlar. Yenileme jetonu cihazda şifreli saklanır,
/// erişim jetonu yalnızca bellekte.
final class DesktopGrant {
  const new({
    required this.refreshToken,
    required this.accessToken,
    required this.expiresAt,
  });

  final String refreshToken;
  final String accessToken;
  final DateTime expiresAt;

  /// Jetonlar günlüğe ya da hata mesajına düşmesin.
  @override
  String toString() => 'DesktopGrant';
}

final class DesktopAccessToken {
  const new({required this.accessToken, required this.expiresAt});

  final String accessToken;
  final DateTime expiresAt;

  @override
  String toString() => 'DesktopAccessToken';
}

/// Google yenileme jetonunu reddetti (`invalid_grant`): kullanıcı erişimi
/// kaldırdı ya da jeton süresi doldu. Yeniden giriş gerekir.
final class DesktopAuthRevoked implements Exception {
  const new();

  @override
  String toString() => 'DesktopAuthRevoked';
}

/// Google beklenmeyen bir yanıt verdi.
final class DesktopAuthFailed implements Exception {
  const new();

  @override
  String toString() => 'DesktopAuthFailed';
}

/// Masaüstü Google girişinin arayüzü; testler sahtesini verir.
abstract interface class DesktopGoogleAuth {
  Future<DesktopGrant?> signIn({String? loginHint});
  Future<DesktopAccessToken> refresh(String refreshToken);
  void cancel();
}

/// Masaüstünde Google girişi, OAuth 2.0'ın "yüklü uygulama" yolu: tarayıcıda
/// Google'ın giriş ve izin ekranı, dönüş `http://127.0.0.1:<port>/`, PKCE
/// (S256) ve `state`. Tek kapsam `drive.appdata`.
///
/// Dinleyici yalnızca 127.0.0.1'e bağlanır, `state`'i tutan tek dönüşü alıp
/// kapanır ve [timeout] sonunda vazgeçer. Tasarım: resources/docs/windows.md,
/// "Google Drive (masaüstü)"; ağ kuralları güvenlik tasarımının Ağ
/// bölümünde.
final class GoogleDesktopAuth implements DesktopGoogleAuth {
  new({
    required this.clientId,
    required this.clientSecret,
    required this._openBrowser,
    Uri? authEndpoint,
    Uri? tokenEndpoint,
    this.timeout = const Duration(minutes: 5),
    this.requestTimeout = const Duration(seconds: 30),
  }) : authEndpoint = authEndpoint ?? Uri.parse(_googleAuth),
       tokenEndpoint = tokenEndpoint ?? Uri.parse(_googleToken);

  static const _googleAuth = 'https://accounts.google.com/o/oauth2/v2/auth';
  static const _googleToken = 'https://oauth2.googleapis.com/token';
  static const scope = 'https://www.googleapis.com/auth/drive.appdata';

  /// Yanıtların üst sınırı; jeton yanıtı birkaç yüz bayttır.
  static const int _maxResponse = 64 * 1024;

  final String clientId;
  final String clientSecret;
  final Uri authEndpoint;
  final Uri tokenEndpoint;
  final Duration timeout;
  final Duration requestTimeout;
  final Future<bool> Function(Uri url) _openBrowser;

  final Random _random = Random.secure();

  /// Süren girişi bitirir; yeni giriş ya da [cancel] çağırır.
  void Function()? _abort;

  /// Tarayıcıda giriş. Vazgeçilir, reddedilir, zaman aşımına uğrar ya da
  /// başka bir girişle iptal edilirse `null`. [loginHint] varsa o hesap
  /// önerilir ("Yeniden bağlan"); yoksa her seferinde hesap listesi açılır.
  ///
  /// Jeton alınamazsa [DesktopAuthFailed], ağ hatasında
  /// [SyncTransportException] (`offline`).
  @override
  Future<DesktopGrant?> signIn({String? loginHint}) async {
    cancel();
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final redirect = Uri(
      scheme: 'http',
      host: '127.0.0.1',
      port: server.port,
      path: '/',
    );
    final verifier = _randomText(48);
    final state = _randomText(32);
    final done = Completer<String?>();
    void finish(String? code) {
      if (!done.isCompleted) done.complete(code);
    }

    _abort = () => finish(null);
    final timer = Timer(timeout, () => finish(null));
    server.listen((request) async {
      if (request.uri.path != '/') {
        request.response.statusCode = HttpStatus.notFound;
        await request.response.close();
        return;
      }
      Map<String, String> query;
      try {
        query = request.uri.queryParameters;
      } on FormatException {
        // Bozuk kodlama (ör. `%FF`): aşağıda `state` tutmaz, 400 döner.
        query = const {};
      }
      // `state` tutmayan istek Google'ın dönüşü değil (başka bir sayfa ya da
      // program): giriş iptal edilmez, asıl dönüş beklenir.
      if (query['state'] != state) {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
        return;
      }
      final code = query['code'];
      final accepted =
          query['error'] == null && code != null && code.isNotEmpty;
      request.response
        ..headers.contentType = ContentType.html
        ..write(_returnPage);
      await request.response.close();
      finish(accepted ? code : null);
    });
    try {
      final opened = await _openBrowser(
        authEndpoint.replace(
          queryParameters: {
            'client_id': clientId,
            'redirect_uri': '$redirect',
            'response_type': 'code',
            'scope': scope,
            'code_challenge': _challenge(verifier),
            'code_challenge_method': 'S256',
            'state': state,
            'access_type': 'offline',
            'prompt': loginHint == null ? 'select_account consent' : 'consent',
            'login_hint': ?loginHint,
          },
        ),
      );
      if (!opened) finish(null);
      final code = await done.future;
      if (code == null) return null;
      final json = await _post({
        'grant_type': 'authorization_code',
        'code': code,
        'redirect_uri': '$redirect',
        'code_verifier': verifier,
      });
      return switch (json) {
        {
          'access_token': final String access,
          'refresh_token': final String refresh,
          'expires_in': final int seconds,
        }
            when access.isNotEmpty && refresh.isNotEmpty =>
          DesktopGrant(
            refreshToken: refresh,
            accessToken: access,
            expiresAt: _expiry(seconds),
          ),
        _ => throw const DesktopAuthFailed(),
      };
    } finally {
      timer.cancel();
      _abort = null;
      await server.close(force: true);
    }
  }

  /// Yenileme jetonuyla yeni erişim jetonu. Google jetonu reddederse
  /// [DesktopAuthRevoked], ağ ya da sunucu hatasında
  /// [SyncTransportException] (`offline`).
  @override
  Future<DesktopAccessToken> refresh(String refreshToken) async {
    final json = await _post({
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
    });
    return switch (json) {
      {'access_token': final String access, 'expires_in': final int seconds}
          when access.isNotEmpty =>
        DesktopAccessToken(accessToken: access, expiresAt: _expiry(seconds)),
      _ => throw const DesktopAuthFailed(),
    };
  }

  /// Süren girişi bırakır; [signIn] `null` döner.
  @override
  void cancel() => _abort?.call();

  Future<Object?> _post(Map<String, String> fields) async {
    final client = HttpClient()..connectionTimeout = requestTimeout;
    try {
      final request = await client
          .postUrl(tokenEndpoint)
          .timeout(requestTimeout);
      request.followRedirects = false;
      request.headers.contentType = ContentType(
        'application',
        'x-www-form-urlencoded',
        charset: 'utf-8',
      );
      request.write(
        Uri(
          queryParameters: {
            ...fields,
            'client_id': clientId,
            'client_secret': clientSecret,
          },
        ).query,
      );
      final response = await request.close().timeout(requestTimeout);
      final body = await _read(response).timeout(requestTimeout);
      final status = response.statusCode;
      if (status >= 500) {
        throw const SyncTransportException(SyncFailureKind.offline);
      }
      final Object? json;
      try {
        json = jsonDecode(utf8.decode(body));
      } on FormatException {
        throw const DesktopAuthFailed();
      }
      if (status == HttpStatus.ok) return json;
      if (json case {'error': 'invalid_grant'}) {
        throw const DesktopAuthRevoked();
      }
      throw const DesktopAuthFailed();
    } on TimeoutException {
      throw const SyncTransportException(SyncFailureKind.offline);
    } on IOException {
      throw const SyncTransportException(SyncFailureKind.offline);
    } finally {
      client.close(force: true);
    }
  }

  static Future<List<int>> _read(HttpClientResponse response) async {
    final bytes = <int>[];
    await for (final chunk in response) {
      bytes.addAll(chunk);
      if (bytes.length > _maxResponse) throw const DesktopAuthFailed();
    }
    return bytes;
  }

  /// Süre dolmadan bir dakika önce yenilenecek şekilde.
  static DateTime _expiry(int seconds) =>
      DateTime.now().add(Duration(seconds: max(0, seconds - 60)));

  String _randomText(int bytes) => base64Url
      .encode(List.generate(bytes, (_) => _random.nextInt(256)))
      .replaceAll('=', '');

  static String _challenge(String verifier) => base64Url
      .encode(hashes.sha256.convert(ascii.encode(verifier)).bytes)
      .replaceAll('=', '');

  /// Tarayıcıya dönen sayfa. Dış kaynak yüklemez.
  static const _returnPage = '''
<!doctype html>
<html><head><meta charset="utf-8"><title>KeyKey</title></head>
<body style="font-family:sans-serif;margin:3em">
<p>KeyKey'e dönebilirsin; bu sekmeyi kapatabilirsin.</p>
<p lang="en">You can return to KeyKey and close this tab.</p>
</body></html>
''';
}
