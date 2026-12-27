import 'dart:io';

import 'package:keykey/core/network/release_client.dart';

/// Güncelleme kaynağının sahtesi: istekleri sayar, indirmeyi kaydeder.
final class FakeUpdateSource implements UpdateSource {
  ReleaseInfo? next;
  Exception? error;
  int latestCalls = 0;
  final downloads = <ReleaseInfo>[];

  @override
  Future<ReleaseInfo?> latest() async {
    latestCalls++;
    if (error case final e?) throw e;
    return next;
  }

  @override
  Future<File> download(
    ReleaseInfo release,
    Directory dir, {
    void Function(double)? progress,
  }) async {
    downloads.add(release);
    progress?.call(1);
    return File('${dir.path}/kurulum.exe');
  }
}

ReleaseInfo releaseOf(String version) => parseLatestRelease({
  'surum': version,
  'dosya': 'KeyKey-$version-windows-x64-kurulum.exe',
  'sha256': '0' * 64,
  'boyut': 10,
}, currentVersion: '0.0.0')!;
