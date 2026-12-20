import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

/// Kurulum dosyasıyla kurulan Windows KeyKey'in güncelleme denetimi:
/// GitHub'ın "son yayın" yanıtı ve kurucunun indirilip doğrulanması.
/// Tasarım: `resources/docs/masaustu-doldurma.md`, "Güncelleme"; ağ
/// kuralları: `resources/docs/guvenlik-tasarimi.md`, "Ağ".
///
/// Giden tek bilgi `User-Agent: KeyKey/<sürüm>`dür; kasa ya da cihaz
/// bilgisi gitmez.
@immutable
final class ReleaseInfo {
  const new({
    required this.version,
    required this.page,
    required this.installerUrl,
    required this.sha256,
    required this.size,
  });

  final String version;

  /// Yayın sayfası ("Yenilikler").
  final Uri page;
  final Uri installerUrl;

  /// Küçük harfli onaltılık SHA-256 (GitHub'ın `digest` alanı).
  final String sha256;
  final int size;
}

/// Ağ ya da yanıt hatası.
class UpdateException implements Exception {
  const new(this.message);

  final String message;

  @override
  String toString() => 'UpdateException: $message';
}

/// İndirilen dosya doğrulanamadı; dosya silindi.
final class UpdateVerificationException extends UpdateException {
  const new(super.message);
}

const int maxInstallerBytes = 100 * 1024 * 1024;

const _repository = 'https://github.com/audrq/KeyKey';
final _tag = RegExp(r'^v(\d+)\.(\d+)\.(\d+)$');
final _version = RegExp(r'^(\d+)\.(\d+)\.(\d+)(\+\d+)?$');
final _digest = RegExp(r'^sha256:([0-9a-f]{64})$');

List<int>? _parts(RegExpMatch? match) => match == null
    ? null
    : [for (var i = 1; i <= 3; i++) int.parse(match.group(i)!)];

/// [version], [than]'dan eski mi (`1.9.0 < 1.10.0`; derleme numarası
/// sayılmaz). İkisinden biri sürüm değilse `false`. Zen eklentisi
/// uygulamadan eskiyse Ayarlar uyarır (Faz 9).
bool isOlderVersion(String version, String than) {
  final a = _parts(_version.firstMatch(version));
  final b = _parts(_version.firstMatch(than));
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return false;
}

/// GitHub'ın `releases/latest` yanıtından, [currentVersion]'dan yeniyse
/// kurucunun bilgisi; yoksa ya da yanıtta bir şey tutmazsa `null`.
ReleaseInfo? parseLatestRelease(
  Object? json, {
  required String currentVersion,
}) {
  if (json is! Map<String, Object?>) return null;
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  if (tag is! String) return null;
  final latest = _parts(_tag.firstMatch(tag));
  final current = _parts(_version.firstMatch(currentVersion));
  if (latest == null || current == null) return null;
  var newer = false;
  for (var i = 0; i < 3; i++) {
    if (latest[i] != current[i]) {
      newer = latest[i] > current[i];
      break;
    }
  }
  if (!newer) return null;
  final version = latest.join('.');
  final page = json['html_url'];
  if (page is! String || page != '$_repository/releases/tag/$tag') return null;
  final assets = json['assets'];
  if (assets is! List) return null;
  final name = 'KeyKey-$version-windows-x64-kurulum.exe';
  for (final asset in assets) {
    if (asset is! Map<String, Object?> || asset['name'] != name) continue;
    final url = asset['browser_download_url'];
    final size = asset['size'];
    final digest = asset['digest'];
    if (url != '$_repository/releases/download/$tag/$name') return null;
    if (size is! int || size <= 0 || size > maxInstallerBytes) return null;
    final sha = digest is String ? _digest.firstMatch(digest)?.group(1) : null;
    if (sha == null) return null;
    return ReleaseInfo(
      version: version,
      page: Uri.parse(page),
      installerUrl: Uri.parse(url! as String),
      sha256: sha,
      size: size,
    );
  }
  return null;
}

/// Kurucu yalnızca bu alanlardan, https ile indirilir (GitHub yayın
/// varlıkları bu alanlara yönlendirir).
bool isTrustedDownloadUrl(Uri uri) =>
    uri.scheme == 'https' &&
    const {
      'github.com',
      'objects.githubusercontent.com',
      'release-assets.githubusercontent.com',
    }.contains(uri.host);

/// Güncelleme kaynağı; testler sahtesini verir.
abstract interface class UpdateSource {
  /// Yeni sürüm varsa bilgisi.
  Future<ReleaseInfo?> latest();

  /// Kurucuyu [dir] içine indirir ve doğrular.
  Future<File> download(
    ReleaseInfo release,
    Directory dir, {
    void Function(double)? progress,
  });
}

final class ReleaseClient implements UpdateSource {
  /// [latestUri] ve [isAllowedUrl] yalnızca testlerde değişir (yerel
  /// sunucu).
  new({
    required this.currentVersion,
    Uri? latestUri,
    this.isAllowedUrl = isTrustedDownloadUrl,
    this.timeout = const Duration(seconds: 15),
  }) : latestUri =
           latestUri ??
           Uri.parse(
             'https://api.github.com/repos/audrq/KeyKey/releases/latest',
           );

  final String currentVersion;
  final Uri latestUri;
  final bool Function(Uri) isAllowedUrl;
  final Duration timeout;

  static const _maxRedirects = 5;
  static const int _maxJsonBytes = 1024 * 1024;

  HttpClient _client() => HttpClient()
    ..connectionTimeout = timeout
    ..userAgent = 'KeyKey/$currentVersion';

  @override
  Future<ReleaseInfo?> latest() async {
    final client = _client();
    try {
      final request = await client.getUrl(latestUri).timeout(timeout);
      request
        ..followRedirects = false
        ..headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      final response = await request.close().timeout(timeout);
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateException('yanıt ${response.statusCode}');
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.timeout(timeout)) {
        bytes.add(chunk);
        if (bytes.length > _maxJsonBytes) {
          throw const UpdateException('yanıt çok büyük');
        }
      }
      final Object? json;
      try {
        json = jsonDecode(utf8.decode(bytes.takeBytes()));
      } on FormatException {
        throw const UpdateException('yanıt JSON değil');
      }
      return parseLatestRelease(json, currentVersion: currentVersion);
    } on TimeoutException {
      throw const UpdateException('zaman aşımı');
    } on IOException catch (error) {
      throw UpdateException('bağlantı: ${error.runtimeType}');
    } finally {
      client.close(force: true);
    }
  }

  /// Boyut, SHA-256 ve `MZ` denetlenir; doğrulanamazsa dosya silinir.
  @override
  Future<File> download(
    ReleaseInfo release,
    Directory dir, {
    void Function(double)? progress,
  }) async {
    final file = File(
      '${dir.path}${Platform.pathSeparator}'
      'KeyKey-${release.version}-windows-x64-kurulum.exe',
    );
    final client = _client();
    IOSink? sink;
    try {
      var uri = release.installerUrl;
      HttpClientResponse? response;
      for (var hop = 0; ; hop++) {
        if (!isAllowedUrl(uri)) throw const UpdateException('izinsiz adres');
        final request = await client.getUrl(uri).timeout(timeout);
        request.followRedirects = false;
        response = await request.close().timeout(timeout);
        if (!response.isRedirect) break;
        final location = response.headers.value(HttpHeaders.locationHeader);
        await response.drain<void>();
        if (location == null || hop >= _maxRedirects) {
          throw const UpdateException('yönlendirme');
        }
        uri = uri.resolve(location);
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateException('yanıt ${response.statusCode}');
      }
      sink = file.openWrite();
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      final head = <int>[];
      var received = 0;
      await for (final chunk in response.timeout(timeout)) {
        received += chunk.length;
        if (received > release.size) {
          throw const UpdateVerificationException('boyut');
        }
        if (head.length < 2) head.addAll(chunk.take(2 - head.length));
        hasher.add(chunk);
        sink.add(chunk);
        progress?.call(received / release.size);
      }
      hasher.close();
      await sink.close();
      sink = null;
      if (received != release.size) {
        throw const UpdateVerificationException('boyut');
      }
      if (digest.value.toString() != release.sha256) {
        throw const UpdateVerificationException('özet');
      }
      if (head.length < 2 || head[0] != 0x4D || head[1] != 0x5A) {
        throw const UpdateVerificationException('çalıştırılabilir değil');
      }
      return file;
    } on Object catch (error) {
      await sink?.close();
      if (file.existsSync()) file.deleteSync();
      if (error is UpdateException) rethrow;
      if (error is TimeoutException) {
        throw const UpdateException('zaman aşımı');
      }
      if (error is IOException) {
        throw UpdateException('bağlantı: ${error.runtimeType}');
      }
      rethrow;
    } finally {
      client.close(force: true);
    }
  }
}

final class _DigestSink implements Sink<Digest> {
  late Digest value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}
