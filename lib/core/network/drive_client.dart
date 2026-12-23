import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/network/secure_url.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/network/webdav_client.dart' show transferTimeout;

/// Drive'a verilecek erişim izni. [renew] iken önceki izin reddedilmiştir;
/// kaynak onu atıp yenisini ister. İzin alınamazsa [SyncTransportException]
/// (`consentRequired`, `googleUnavailable`, `unauthorized`) atar.
typedef DriveTokenSource = Future<String> Function({required bool renew});

/// Google Drive'ın uygulama klasörüyle (`appDataFolder`) konuşan senkron
/// taşıyıcısı.
///
/// Drive ile konuşan kod yalnızca bu dosyadadır; ağ denetim testi
/// (`test/core/network/network_audit_test.dart`) başka yerde ağ kodu
/// olmadığını denetler. Kurallar: `resources/docs/google-drive.md`, "Drive
/// istemcisi".
///
/// Yalnızca Google'ın Drive adresleri (testte bu telefonun kendi adresi);
/// yönlendirme izlenmez, çerez tutulmaz, her istekte `Bearer` izin ve
/// `User-Agent: KeyKey`. İlk işlemden önce iznin `account`'a ait olduğu
/// Drive'dan doğrulanır; değilse hiçbir şey okunmadan ve yazılmadan durur.
final class DriveClient implements SyncTransport {
  /// [apiBase] ve [uploadBase] Google'ın adresi ya da bu telefonun kendi
  /// adresi değilse [ArgumentError].
  new({
    required String account,
    required DriveTokenSource token,
    Uri? apiBase,
    Uri? uploadBase,
    this.connectTimeout = const Duration(seconds: 10),
    this.requestTimeout = const Duration(seconds: 60),
    this.retryDelay = const Duration(seconds: 2),
    this.maxListBytes = defaultMaxListBytes,
    this.maxFileBytes = defaultMaxFileBytes,
  }) : _account = account.trim().toLowerCase(),
       _tokenSource = token,
       _api = _checked(apiBase ?? Uri.parse(_googleApi)),
       _upload = _checked(uploadBase ?? Uri.parse(_googleUpload));

  /// Bir liste sayfası yanıtının sınırı.
  static const int defaultMaxListBytes = 1024 * 1024;

  /// Okunan dosyanın sınırı: yedek kapsayıcısının en büyük boyutu.
  static const int defaultMaxFileBytes = BackupCodec.maxFileSize;

  static const _googleHost = 'www.googleapis.com';
  static const _googleApi = 'https://$_googleHost/drive/v3/';
  static const _googleUpload = 'https://$_googleHost/upload/drive/v3/';
  // Senkron dosyaları ve dur notları (resources/docs/senkron-durdurma.md);
  // hangisinin ne olduğuna SyncService karar verir.
  static const _filePrefix = 'keykey-';
  static const _fileSuffix = '.keykey';
  static const _folder = 'appDataFolder';

  /// En çok bu kadar liste sayfası okunur (sayfada 100 dosya).
  static const _maxPages = 100;

  /// Hata ve küçük JSON yanıtlarının sınırı.
  static const int _smallLimit = 64 * 1024;

  final String _account;
  final DriveTokenSource _tokenSource;
  final Uri _api;
  final Uri _upload;
  final Duration connectTimeout;
  final Duration requestTimeout;
  final Duration retryDelay;
  final int maxListBytes;
  final int maxFileBytes;

  String? _token;
  var _verified = false;

  static Uri _checked(Uri base) {
    final allowed =
        isSecureServiceUrl(base) &&
        (base.host == _googleHost || loopbackHosts.contains(base.host));
    if (!allowed || (base.host == _googleHost && base.scheme != 'https')) {
      throw ArgumentError('Drive adresi kabul edilmedi');
    }
    final path = base.path;
    return path.endsWith('/') ? base : base.replace(path: '$path/');
  }

  /// Uygulama klasörü her zaman vardır; yalnızca hesap denetlenir.
  @override
  Future<void> ensureFolder() => _session((_) async {});

  @override
  Future<List<RemoteFile>> list() => _session((client) async {
    final byName = await _listAll(client);
    return [
      for (final MapEntry(key: name, value: copies) in byName.entries)
        RemoteFile(
          name: name,
          etag: copies.first.md5,
          size: copies.first.size,
          modified: copies.first.modified,
        ),
    ];
  });

  /// Aynı adda birden çok dosya varsa en son değişeni okunur.
  @override
  Future<Uint8List> read(String name) => _session((client) async {
    final copies = (await _listAll(client))[name];
    if (copies == null) {
      throw const SyncTransportException(SyncFailureKind.notFound);
    }
    final response = await _send(
      client,
      'GET',
      _api.resolveUri(
        Uri(
          path: 'files/${copies.first.id}',
          queryParameters: {'alt': 'media'},
        ),
      ),
      limit: maxFileBytes,
    );
    return response.body;
  });

  /// Sürdürülebilir yüklemeyle tek seferde yazar: dosya varsa içeriği
  /// değiştirilir (öteki telefonlar yarım dosya görmez), yoksa oluşturulur.
  /// Drive'ın bildirdiği MD5 yereldekiyle aynı olmalı. Ardından aynı adlı
  /// fazla kopyalar ve dosyanın eski sürümleri silinir; bunlar başarısız
  /// olursa yazma yine başarılıdır.
  @override
  Future<void> write(String name, Uint8List bytes) => _session((client) async {
    final copies = (await _listAll(client))[name] ?? const <_DriveFile>[];
    final existing = copies.firstOrNull;
    final query = {
      'uploadType': 'resumable',
      'fields': 'id,md5Checksum,headRevisionId',
    };
    final start = await _send(
      client,
      existing == null ? 'POST' : 'PATCH',
      _upload.resolveUri(
        Uri(
          path: existing == null ? 'files' : 'files/${existing.id}',
          queryParameters: query,
        ),
      ),
      headers: {
        HttpHeaders.contentTypeHeader: 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'application/octet-stream',
        'X-Upload-Content-Length': '${bytes.length}',
      },
      body: utf8.encode(
        jsonEncode(
          existing == null
              ? {
                  'name': name,
                  'parents': [_folder],
                }
              : <String, Object>{},
        ),
      ),
    );
    final session = Uri.tryParse(start.location ?? '');
    if (session == null || !_sameOrigin(session, _upload)) {
      throw const SyncTransportException(SyncFailureKind.badResponse);
    }
    final put = await _send(
      client,
      'PUT',
      session,
      headers: const {
        HttpHeaders.contentTypeHeader: 'application/octet-stream',
      },
      body: bytes,
      // Google yeni dosyada 201 de dönebilir.
      ok: const {HttpStatus.ok, HttpStatus.created},
      retry: false,
    );
    final result = _json(put.body);
    final id = result['id'];
    final checksum = result['md5Checksum'];
    if (id is! String ||
        id.isEmpty ||
        checksum is! String ||
        checksum != md5.convert(bytes).toString()) {
      throw const SyncTransportException(SyncFailureKind.badResponse);
    }
    for (final extra in copies) {
      if (extra.id != id) await _quietly(() => _deleteFile(client, extra.id));
    }
    if (result['headRevisionId'] case final String head when head.isNotEmpty) {
      await _quietly(() => _pruneRevisions(client, id, head));
    }
  });

  /// Adı taşıyan bütün dosyaları siler; yoksa sorun değildir.
  @override
  Future<void> delete(String name) => _session((client) async {
    final copies = (await _listAll(client))[name] ?? const <_DriveFile>[];
    for (final copy in copies) {
      await _deleteFile(client, copy.id);
    }
  });

  Future<void> _deleteFile(HttpClient client, String id) => _send(
    client,
    'DELETE',
    _api.resolveUri(Uri(path: 'files/$id')),
    ok: const {HttpStatus.ok, HttpStatus.noContent},
    allowNotFound: true,
  );

  /// Eski sürüm eski üst bilgiyi, yani eski parolayla açılan kopyayı taşır;
  /// az önce yazılan [head] dışındakiler silinir. Drive listenin sırasını
  /// belgelemediği için sıraya değil, yüklemenin bildirdiği sürüme bakılır.
  Future<void> _pruneRevisions(
    HttpClient client,
    String id,
    String head,
  ) async {
    final response = await _send(
      client,
      'GET',
      _api.resolveUri(
        Uri(
          path: 'files/$id/revisions',
          queryParameters: {'fields': 'revisions(id)', 'pageSize': '200'},
        ),
      ),
    );
    final revisions = _json(response.body)['revisions'];
    if (revisions is! List<Object?>) return;
    final ids = [
      for (final revision in revisions)
        if (revision case {'id': final String revisionId}) revisionId,
    ];
    for (final revisionId in ids.where((revisionId) => revisionId != head)) {
      await _quietly(
        () => _send(
          client,
          'DELETE',
          _api.resolveUri(Uri(path: 'files/$id/revisions/$revisionId')),
          ok: const {HttpStatus.ok, HttpStatus.noContent},
          allowNotFound: true,
        ),
      );
    }
  }

  /// Senkron dosyaları ada göre, her adın kopyaları en son değişen başta.
  Future<Map<String, List<_DriveFile>>> _listAll(HttpClient client) async {
    final byName = <String, List<_DriveFile>>{};
    String? pageToken;
    for (var page = 0; ; page++) {
      if (page == _maxPages) {
        throw const SyncTransportException(SyncFailureKind.tooLarge);
      }
      final response = await _send(
        client,
        'GET',
        _api.resolveUri(
          Uri(
            path: 'files',
            queryParameters: {
              'spaces': _folder,
              'q': "name contains '$_filePrefix' and trashed=false",
              'fields':
                  'nextPageToken,files(id,name,size,modifiedTime,md5Checksum)',
              'pageSize': '100',
              'pageToken': ?pageToken,
            },
          ),
        ),
        limit: maxListBytes,
      );
      final json = _json(response.body);
      final files = json['files'];
      if (files is! List<Object?>) {
        throw const SyncTransportException(SyncFailureKind.badResponse);
      }
      for (final item in files) {
        final file = _DriveFile.tryParse(item);
        if (file == null) {
          throw const SyncTransportException(SyncFailureKind.badResponse);
        }
        final name = file.name;
        if (name.contains('/') ||
            !name.startsWith(_filePrefix) ||
            !name.endsWith(_fileSuffix)) {
          continue;
        }
        (byName[name] ??= []).add(file);
      }
      final next = json['nextPageToken'];
      if (next is! String || next.isEmpty) break;
      pageToken = next;
    }
    for (final copies in byName.values) {
      copies.sort(_DriveFile.newestFirst);
    }
    return byName;
  }

  /// Bir işlem için istemci açar, ilk işlemden önce hesabı denetler, sonunda
  /// istemciyi kapatır ve G/Ç hatalarını [SyncTransportException]'a çevirir.
  Future<T> _session<T>(Future<T> Function(HttpClient client) body) async {
    // Sıkıştırma istenmez: açılmış veri sınırı aşsa da tek bir parçanın
    // tamamı bellekte açılırdı.
    final client = HttpClient()
      ..connectionTimeout = connectTimeout
      ..userAgent = 'KeyKey'
      ..autoUncompress = false;
    try {
      if (!_verified) {
        await _verifyAccount(client);
        _verified = true;
      }
      return await body(client);
    } on SyncTransportException {
      rethrow;
    } on TimeoutException {
      throw const SyncTransportException(SyncFailureKind.offline);
    } on TlsException {
      throw const SyncTransportException(SyncFailureKind.certificate);
    } on IOException {
      throw const SyncTransportException(SyncFailureKind.offline);
    } on FormatException {
      throw const SyncTransportException(SyncFailureKind.badResponse);
    } finally {
      client.close(force: true);
    }
  }

  /// [accessToken]'ın ait olduğu hesabın e-postası, küçük harfle. Masaüstü
  /// girişi seçilen hesabı bundan öğrenir; hiçbir dosya isteği yapılmaz.
  /// Olmazsa [SyncTransportException].
  static Future<String> accountEmail(String accessToken, {Uri? apiBase}) {
    final drive = DriveClient(
      account: '',
      token: ({required renew}) async => accessToken,
      apiBase: apiBase,
    ).._verified = true;
    return drive._session(drive._fetchEmail);
  }

  /// İzin seçilen hesaba mı ait: Drive'ın bildirdiği e-posta, büyük-küçük
  /// harf farkı gözetmeden.
  Future<void> _verifyAccount(HttpClient client) async {
    if (await _fetchEmail(client) != _account) {
      throw const SyncTransportException(SyncFailureKind.accountMismatch);
    }
  }

  Future<String> _fetchEmail(HttpClient client) async {
    final response = await _send(
      client,
      'GET',
      _api.resolveUri(
        Uri(path: 'about', queryParameters: {'fields': 'user(emailAddress)'}),
      ),
    );
    final email = switch (_json(response.body)) {
      {'user': {'emailAddress': final String value}} => value,
      _ => throw const SyncTransportException(SyncFailureKind.badResponse),
    };
    return email.trim().toLowerCase();
  }

  /// Bir istek gönderir. 401'de izin bir kez yenilenir; geçici hatada
  /// ([retry] iken) bir kez [retryDelay] beklenip yeniden denenir. Durum
  /// [ok] içinde değilse (ya da [allowNotFound] iken 404 değilse)
  /// [SyncTransportException].
  Future<({int status, Uint8List body, String? location})> _send(
    HttpClient client,
    String method,
    Uri uri, {
    Set<int> ok = const {HttpStatus.ok},
    Map<String, String> headers = const {},
    List<int>? body,
    int limit = _smallLimit,
    bool allowNotFound = false,
    bool retry = true,
  }) async {
    var renewed = false;
    var retried = false;
    while (true) {
      final token = _token ??= await _tokenSource(renew: false);
      final response = await _once(
        client,
        method,
        uri,
        token,
        headers,
        body,
        limit,
      );
      final status = response.status;
      if (ok.contains(status) ||
          (allowNotFound && status == HttpStatus.notFound)) {
        return response;
      }
      if (status == HttpStatus.unauthorized && !renewed) {
        renewed = true;
        _token = null;
        _token = await _tokenSource(renew: true);
        continue;
      }
      final kind = _kindOf(status, _reason(response.body));
      if (kind == null && retry && !retried) {
        retried = true;
        await Future<void>.delayed(retryDelay);
        continue;
      }
      throw SyncTransportException(kind ?? SyncFailureKind.server);
    }
  }

  Future<({int status, Uint8List body, String? location})> _once(
    HttpClient client,
    String method,
    Uri uri,
    String token,
    Map<String, String> headers,
    List<int>? body,
    int limit,
  ) async {
    Future<HttpClientResponse> send() async {
      final request = await client.openUrl(method, uri);
      request
        ..followRedirects = false
        ..maxRedirects = 0
        ..headers.set(HttpHeaders.authorizationHeader, 'Bearer $token')
        ..headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
      headers.forEach(request.headers.set);
      if (body != null) {
        request
          ..contentLength = body.length
          ..add(body);
      }
      return await request.close();
    }

    // Gönderim (istek gövdesiyle) ve alım (yanıt gövdesiyle) ayrı süreli.
    final response = await send().timeout(
      transferTimeout(requestTimeout, body?.length ?? 0),
    );
    final status = response.statusCode;
    final success = status >= 200 && status < 300;
    final readLimit = success ? limit : _smallLimit;
    final length = response.contentLength;
    return (
      status: status,
      // Hata gövdesi yalnızca nedeni için, küçük bir sınırla okunur.
      // Sıkıştırılmış hata gövdesi boş sayılır; durum kodu izni yenilemeyi
      // ve yeniden denemeyi yönetir.
      // Boyut bildirilmediyse sınır kadar sayılır; duran aktarımı parça
      // arası bekleme sınırı keser.
      body:
          await _read(
            response,
            readLimit,
            idle: requestTimeout,
            encodedIsEmpty: !success,
          ).timeout(
            transferTimeout(requestTimeout, length < 0 ? readLimit : length),
          ),
      location: response.headers.value(HttpHeaders.locationHeader),
    );
  }

  /// Hata türü; `null` geçici bir hata demektir (bir kez yeniden denenir).
  static SyncFailureKind? _kindOf(int status, String? reason) =>
      switch (status) {
        HttpStatus.unauthorized => SyncFailureKind.unauthorized,
        HttpStatus.forbidden => switch (reason) {
          'storageQuotaExceeded' => SyncFailureKind.insufficientStorage,
          'rateLimitExceeded' || 'userRateLimitExceeded' => null,
          _ => SyncFailureKind.unauthorized,
        },
        HttpStatus.notFound => SyncFailureKind.notFound,
        HttpStatus.requestEntityTooLarge => SyncFailureKind.tooLarge,
        HttpStatus.tooManyRequests => null,
        >= 300 && < 400 => SyncFailureKind.redirect,
        >= 500 => null,
        _ => SyncFailureKind.badResponse,
      };

  /// Drive'ın hata gövdesindeki ilk neden (`error.errors[0].reason`).
  static String? _reason(Uint8List body) {
    try {
      return switch (jsonDecode(utf8.decode(body))) {
        {'error': {'errors': [{'reason': final String reason}, ...]}} => reason,
        _ => null,
      };
    } on FormatException {
      return null;
    }
  }

  static Map<String, Object?> _json(Uint8List body) {
    final decoded = jsonDecode(utf8.decode(body));
    if (decoded is! Map<String, Object?>) {
      throw const SyncTransportException(SyncFailureKind.badResponse);
    }
    return decoded;
  }

  static bool _sameOrigin(Uri a, Uri b) =>
      a.scheme == b.scheme && a.host == b.host && a.port == b.port;

  /// Başarısız olması eşitlemeyi bozmayan bir iş.
  static Future<void> _quietly(Future<void> Function() work) async {
    try {
      await work();
    } on SyncTransportException {
      // Bir sonraki yazmada yeniden denenir.
    } on TimeoutException {
      // Aynı.
    } on IOException {
      // Aynı.
    } on FormatException {
      // Aynı.
    }
  }

  static Future<Uint8List> _read(
    HttpClientResponse response,
    int limit, {
    required Duration idle,
    bool encodedIsEmpty = false,
  }) async {
    if (response.contentLength > limit) {
      await response.listen(null).cancel();
      throw const SyncTransportException(SyncFailureKind.tooLarge);
    }
    final encoding = response.headers.value(HttpHeaders.contentEncodingHeader);
    if (encoding != null && encoding.toLowerCase() != 'identity') {
      await response.listen(null).cancel();
      if (encodedIsEmpty) return Uint8List(0);
      throw const SyncTransportException(SyncFailureKind.badResponse);
    }
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.timeout(idle)) {
      if (bytes.length + chunk.length > limit) {
        throw const SyncTransportException(SyncFailureKind.tooLarge);
      }
      bytes.add(chunk);
    }
    return bytes.takeBytes();
  }
}

/// Drive'daki bir senkron dosyası.
final class _DriveFile {
  const new({
    required this.id,
    required this.name,
    this.size,
    this.modified,
    this.md5,
  });

  final String id;
  final String name;
  final int? size;
  final DateTime? modified;
  final String? md5;

  static _DriveFile? tryParse(Object? value) {
    if (value case {'id': final String id, 'name': final String name}
        when id.isNotEmpty) {
      final map = value as Map<String, Object?>;
      final size = map['size'];
      final modified = map['modifiedTime'];
      final md5 = map['md5Checksum'];
      return _DriveFile(
        id: id,
        name: name,
        size: size is String ? int.tryParse(size) : null,
        modified: modified is String ? DateTime.tryParse(modified) : null,
        md5: md5 is String ? md5 : null,
      );
    }
    return null;
  }

  /// En son değişen başta; zamanı bilinmeyen sonda.
  static int newestFirst(_DriveFile a, _DriveFile b) {
    final x = a.modified;
    final y = b.modified;
    if (x == null) return y == null ? 0 : 1;
    if (y == null) return -1;
    return y.compareTo(x);
  }
}
