// Eşzamanlı sürümler yavaş ya da takılan bir sürücüde arayüzü donduruyordu.
// ignore_for_file: avoid_slow_async_io

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:keykey/core/platform/backup_folders.dart';
import 'package:keykey/features/backup/application/auto_backup_files.dart';

/// Bilgisayarda otomatik yedek klasörü: Windows'un klasör seçicisi ve düz
/// dosya işlemleri. Klasör `file:///` adresiyle saklanır; Android'deki gibi
/// kalıcı izin gerekmez. Android'den gelen `content://` adresine erişilemez,
/// kullanıcı klasörü yeniden seçer.
final class DesktopBackupFolders implements BackupFolders {
  new({Future<String?> Function()? chooseDirectory})
    : _chooseDirectory = chooseDirectory ?? getDirectoryPath;

  final Future<String?> Function() _chooseDirectory;

  /// Yazılabilirlik denemesinin geçici dosyası.
  static const _probeName = '.keykey-yazma-denemesi';

  /// Aynı anda süren denemeler birbirinin dosyasını silmesin.
  int _probes = 0;

  @override
  Future<FolderPick> pick() async {
    final String? path;
    try {
      path = await _chooseDirectory();
    } on Exception {
      return const FolderPickFailed();
    }
    if (path == null || path.isEmpty) return const FolderPickCancelled();
    // Ayar kaydı yalnızca `file:///C:/…` biçimini okur (AutoBackupFolder).
    if (!_drivePath.hasMatch(path)) return const FolderPickNetwork();
    final segments = Uri.directory(path).pathSegments
        .where((segment) => segment.isNotEmpty);
    return FolderPicked(
      uri: Uri.directory(path).toString(),
      name: segments.isEmpty ? path : segments.last,
    );
  }

  @override
  Future<bool> hasAccess(String uri) async {
    final directory = _directory(uri);
    if (directory == null || !await directory.exists()) return false;
    final probe = File(_join(directory, '$_probeName-${_probes++}'));
    try {
      await probe.writeAsBytes(const [0], flush: true);
      await probe.delete();
      return true;
    } on FileSystemException {
      return false;
    }
  }

  @override
  Future<List<String>?> list(String uri) async {
    final directory = _directory(uri);
    if (directory == null || !await directory.exists()) return null;
    try {
      return [
        await for (final entity in directory.list(followLinks: false))
          if (entity is File) entity.uri.pathSegments.last,
      ];
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<bool> write(String uri, String name, Uint8List bytes) async {
    try {
      final directory = _directory(uri);
      if (directory == null || !_isPlainName(name)) return false;
      // Android'deki gibi önce ara dosyaya yazılıp doğrulanır: yarım ya da
      // bozuk bir dosya geçerli yedek adıyla kalırsa budama onu yedek sayıp
      // son iyi yedeği silebilirdi.
      final part = File(_join(directory, AutoBackupFiles.partName(name)));
      try {
        await part.writeAsBytes(bytes, flush: true);
        if (!listEquals(await part.readAsBytes(), bytes)) {
          await _deleteQuietly(part);
          return false;
        }
        await part.rename(_join(directory, name));
        return true;
      } on FileSystemException {
        await _deleteQuietly(part);
        return false;
      }
    } finally {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  static Future<void> _deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Kalan ara dosyayı bir sonraki budama siler.
    }
  }

  @override
  Future<int> delete(String uri, List<String> names) async {
    final directory = _directory(uri);
    if (directory == null) return 0;
    var deleted = 0;
    for (final name in names) {
      if (!_isPlainName(name)) continue;
      final file = File(_join(directory, name));
      try {
        if (await file.exists()) {
          await file.delete();
          deleted++;
        }
      } on FileSystemException {
        // Silinemeyen dosya bir sonraki yedekte yeniden denenir.
      }
    }
    return deleted;
  }

  @override
  Future<void> release(String uri) async {}

  static final _windowsFolder = RegExp('^file:///[A-Za-z]:/');
  static final _drivePath = RegExp(r'^[A-Za-z]:[\\/]');

  /// Yalnızca Windows sürücüsündeki bir klasörün `file:///C:/…` adresi.
  static Directory? _directory(String uri) {
    if (!_windowsFolder.hasMatch(uri)) return null;
    final parsed = Uri.tryParse(uri);
    if (parsed == null) return null;
    return Directory(parsed.toFilePath(windows: true));
  }

  static String _join(Directory directory, String name) {
    final path = directory.path;
    return path.endsWith(Platform.pathSeparator)
        ? '$path$name'
        : '$path${Platform.pathSeparator}$name';
  }

  /// Klasörün dışına çıkamayan düz bir dosya adı.
  static bool _isPlainName(String name) =>
      name.isNotEmpty &&
      name != '.' &&
      name != '..' &&
      !name.contains('/') &&
      !name.contains(r'\') &&
      !name.contains(':');
}
