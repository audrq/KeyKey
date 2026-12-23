// Yanıt yardımcıları Future döner; istek dalları onları beklemeden döndürür.
// ignore_for_file: async_return_with_no_await

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Sahte sunucuda bir dosya.
final class FakeDriveFile {
  new({
    required this.id,
    required this.name,
    required this.bytes,
    required this.modified,
  });

  final String id;
  final String name;
  Uint8List bytes;
  DateTime modified;
  bool trashed = false;

  /// Sürüm kimlikleri, eskiden yeniye.
  final revisions = <String>[];
}

/// Bir isteğin kaydı.
typedef FakeDriveRequest = ({
  String method,
  String path,
  Map<String, String> query,
  HttpHeaders headers,
  Uint8List body,
});

/// Bir sonraki eşleşen isteğe verilecek hata.
final class FakeDriveFault {
  new(this.match, this.status, {this.reason, this.times = 1});

  final bool Function(FakeDriveRequest request) match;
  final int status;

  /// Drive'ın hata gövdesindeki `errors[0].reason`.
  final String? reason;
  int times;
}

/// Bellekte dosya tutan, Drive REST v3'ün KeyKey'in kullandığı kısmını
/// taklit eden yerel sunucu. Yalnızca `127.0.0.1`'de dinler; istemci gerçek
/// Google adresi yerine bunu alır.
///
/// Yollar: `/drive/v3/…` ve `/upload/drive/v3/…`; uygulama klasörü
/// (`appDataFolder`) tek klasördür.
final class FakeDriveServer {
  new({this.email = 'furkan@gmail.com', this.validTokens = const {'izin-1'}});

  /// `about` yanıtındaki hesap.
  String email;

  /// Kabul edilen erişim izinleri; başkası 401 alır.
  Set<String> validTokens;

  final files = <String, FakeDriveFile>{};
  final requests = <FakeDriveRequest>[];
  final faults = <FakeDriveFault>[];

  /// Liste sayfasındaki en çok dosya.
  int pageSize = 100;

  /// Verilirse yükleme oturumunun `Location` başlığı bu olur.
  String? uploadLocation;

  /// Yüklemenin yanıtındaki `md5Checksum`: `null` gerçeği, `''` alanı atar.
  String? md5Override;

  /// `true` ise içerik yüklemesinde (`PUT`) bağlantı koparılır.
  bool dropUpload = false;

  /// Yeni dosya oluşturan yüklemenin durum kodu; Google 200 ya da 201 döner.
  int createdStatus = HttpStatus.ok;

  /// `true` ise sürüm listesi yeniden eskiye sıralanır (Drive sırayı
  /// belgelemez).
  bool revisionsNewestFirst = false;

  /// `false` ise yüklemenin yanıtında `headRevisionId` olmaz.
  bool reportHeadRevision = true;

  /// `true` ise liste yanıtları gzip'lenip `Content-Encoding: gzip` ile gider.
  bool gzipLists = false;

  /// `true` ise dosya içeriği yanıtları gzip'lenip `Content-Encoding: gzip`
  /// ile gider.
  bool gzipFileReads = false;

  /// `true` ise hata gövdeleri gzip'lenip `Content-Encoding: gzip` ile gider.
  bool gzipErrors = false;

  /// `true` ise gövde taşıyan yanıtlar `Content-Length` olmadan parçalı gider.
  bool chunked = false;

  /// Her yanıttan önce beklenir.
  Duration delay = Duration.zero;

  late HttpServer _server;
  var _ids = 0;
  var _clock = DateTime.utc(2026, 11, 30, 12);
  final _sessions = <String, ({String? id, String? name})>{};

  Uri get apiBase => Uri.parse('http://127.0.0.1:${_server.port}/drive/v3/');
  Uri get uploadBase =>
      Uri.parse('http://127.0.0.1:${_server.port}/upload/drive/v3/');

  Future<void> start() async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
      ..listen(_handle);
  }

  Future<void> stop() => _server.close(force: true);

  /// Klasöre doğrudan bir dosya koyar (başka bir telefonun yazdığı gibi).
  FakeDriveFile put(String name, List<int> bytes, {DateTime? modified}) {
    final file = FakeDriveFile(
      id: 'dosya-${++_ids}',
      name: name,
      bytes: Uint8List.fromList(bytes),
      modified: modified ?? _tick(),
    );
    file.revisions.add('surum-${++_ids}');
    files[file.id] = file;
    return file;
  }

  /// Adı [name] olan, çöpte olmayan dosyalar.
  List<FakeDriveFile> named(String name) => [
    for (final file in files.values)
      if (file.name == name && !file.trashed) file,
  ];

  DateTime _tick() => _clock = _clock.add(const Duration(seconds: 1));

  Future<void> _handle(HttpRequest request) async {
    final body = BytesBuilder(copy: false);
    await request.forEach(body.add);
    final record = (
      method: request.method,
      path: request.uri.path,
      query: request.uri.queryParameters,
      headers: request.headers,
      body: body.takeBytes(),
    );
    requests.add(record);
    final response = request.response;
    if (delay > Duration.zero) await Future<void>.delayed(delay);

    final auth = request.headers.value(HttpHeaders.authorizationHeader);
    final token = auth != null && auth.startsWith('Bearer ')
        ? auth.substring(7)
        : null;
    if (!validTokens.contains(token)) {
      return _error(response, HttpStatus.unauthorized, 'authError');
    }
    for (final fault in faults) {
      if (fault.times > 0 && fault.match(record)) {
        fault.times--;
        if (fault.status >= 300 && fault.status < 400) {
          response.headers.set(HttpHeaders.locationHeader, '/baska/');
        }
        return _error(response, fault.status, fault.reason ?? 'fault');
      }
    }
    final path = request.uri.path;
    if (path.startsWith('/upload/drive/v3/files')) {
      return _upload(request, record);
    }
    final parts = path.replaceFirst('/drive/v3/', '').split('/');
    switch ((request.method, parts)) {
      case ('GET', ['about']):
        return _json(response, {
          'user': {'emailAddress': email},
        });
      case ('GET', ['files']):
        return _list(response, record.query);
      case ('GET', ['files', final id]):
        final file = files[id];
        if (file == null || file.trashed) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        response.headers.contentType = ContentType.binary;
        return _writeBody(response, file.bytes, encoded: gzipFileReads);
      case ('DELETE', ['files', final id]):
        if (files.remove(id) == null) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        response.statusCode = HttpStatus.noContent;
        return response.close();
      case ('GET', ['files', final id, 'revisions']):
        final file = files[id];
        if (file == null) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        return _json(response, {
          'revisions': [
            for (final revision
                in revisionsNewestFirst
                    ? file.revisions.reversed
                    : file.revisions)
              {'id': revision, 'modifiedTime': file.modified.toIso8601String()},
          ],
        });
      case ('DELETE', ['files', final id, 'revisions', final revision]):
        final file = files[id];
        if (file == null || !file.revisions.remove(revision)) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        response.statusCode = HttpStatus.noContent;
        return response.close();
    }
    return _error(response, HttpStatus.badRequest, 'badRequest');
  }

  Future<void> _list(HttpResponse response, Map<String, String> query) {
    // Gerçek Drive gibi sorgudaki `name contains '...'` süzgecine uyar.
    final contains = RegExp("name contains '([^']*)'")
        .firstMatch(query['q'] ?? '')
        ?.group(1);
    final all = [
      for (final file in files.values)
        if (!file.trashed && (contains == null || file.name.contains(contains)))
          file,
    ];
    final start = int.tryParse(query['pageToken'] ?? '') ?? 0;
    final end = (start + pageSize).clamp(0, all.length);
    return _json(response, {
      if (end < all.length) 'nextPageToken': '$end',
      'files': [
        for (final file in all.sublist(start, end))
          {
            'id': file.id,
            'name': file.name,
            'size': '${file.bytes.length}',
            'modifiedTime': file.modified.toIso8601String(),
            'md5Checksum': md5.convert(file.bytes).toString(),
          },
      ],
    }, encoded: gzipLists);
  }

  Future<void> _upload(HttpRequest request, FakeDriveRequest record) async {
    final response = request.response;
    final sessionId = record.query['upload_id'];
    if (request.method == 'PUT' && sessionId != null) {
      final session = _sessions.remove(sessionId);
      if (session == null) {
        return _error(response, HttpStatus.notFound, 'notFound');
      }
      if (dropUpload) {
        final socket = await response.detachSocket(writeHeaders: false);
        socket.destroy();
        return;
      }
      final FakeDriveFile file;
      final created = session.id == null;
      if (session.id case final id?) {
        final existing = files[id];
        if (existing == null) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        file = existing
          ..bytes = record.body
          ..modified = _tick();
        file.revisions.add('surum-${++_ids}');
      } else {
        file = put(session.name!, record.body);
      }
      final checksum = md5Override ?? md5.convert(file.bytes).toString();
      if (created) response.statusCode = createdStatus;
      return _json(response, {
        'id': file.id,
        if (checksum.isNotEmpty) 'md5Checksum': checksum,
        if (reportHeadRevision) 'headRevisionId': file.revisions.last,
      });
    }
    if (record.query['uploadType'] != 'resumable') {
      return _error(response, HttpStatus.badRequest, 'badRequest');
    }
    final parts = request.uri.path
        .replaceFirst('/upload/drive/v3/', '')
        .split('/');
    final String? id;
    final String? name;
    switch ((request.method, parts)) {
      case ('POST', ['files']):
        final meta = jsonDecode(utf8.decode(record.body)) as Map;
        id = null;
        name = meta['name'] as String;
        if ((meta['parents'] as List).single != 'appDataFolder') {
          return _error(response, HttpStatus.badRequest, 'badParent');
        }
      case ('PATCH', ['files', final existing]):
        if (!files.containsKey(existing)) {
          return _error(response, HttpStatus.notFound, 'notFound');
        }
        id = existing;
        name = null;
      default:
        return _error(response, HttpStatus.badRequest, 'badRequest');
    }
    final session = 'oturum-${++_ids}';
    _sessions[session] = (id: id, name: name);
    final location =
        uploadLocation ??
        request.requestedUri
            .replace(queryParameters: {...record.query, 'upload_id': session})
            .toString();
    response.headers.set(HttpHeaders.locationHeader, location);
    return response.close();
  }

  Future<void> _json(
    HttpResponse response,
    Object value, {
    bool encoded = false,
  }) {
    response.headers.contentType = ContentType.json;
    return _writeBody(
      response,
      utf8.encode(jsonEncode(value)),
      encoded: encoded,
    );
  }

  Future<void> _error(HttpResponse response, int status, String reason) {
    response
      ..statusCode = status
      ..headers.contentType = ContentType.json;
    return _writeBody(
      response,
      utf8.encode(
        jsonEncode({
          'error': {
            'code': status,
            'message': reason,
            'errors': [
              {'reason': reason},
            ],
          },
        }),
      ),
      encoded: gzipErrors,
    );
  }

  Future<void> _writeBody(
    HttpResponse response,
    List<int> data, {
    bool encoded = false,
  }) async {
    var body = data;
    if (encoded) {
      response.headers.set(HttpHeaders.contentEncodingHeader, 'gzip');
      body = gzip.encode(data);
    }
    if (chunked) {
      for (var i = 0; i < body.length; i += 16) {
        final end = i + 16 < body.length ? i + 16 : body.length;
        response.add(body.sublist(i, end));
        await response.flush();
      }
    } else {
      response.add(body);
    }
    await response.close();
  }
}
