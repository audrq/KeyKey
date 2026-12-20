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

ReleaseInfo releaseOf(String version) => ReleaseInfo(
  version: version,
  page: Uri.parse('https://github.com/audrq/KeyKey/releases/tag/v$version'),
  installerUrl: Uri.parse(
    'https://github.com/audrq/KeyKey/releases/download/v$version/'
    'KeyKey-$version-windows-x64-kurulum.exe',
  ),
  sha256: '0' * 64,
  size: 10,
);
