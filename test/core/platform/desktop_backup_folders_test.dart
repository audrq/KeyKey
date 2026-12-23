@TestOn('windows')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/platform/backup_folders.dart';
import 'package:keykey/core/platform/desktop_backup_folders.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('kk_klasor_'));
  tearDown(() => root.deleteSync(recursive: true));

  String uriOf(Directory directory) => Uri.directory(directory.path).toString();

  test('seçilen klasör file:/// adresi ve adıyla döner', () async {
    final folder = Directory('${root.path}${Platform.pathSeparator}Yedekler')
      ..createSync();
    final folders = DesktopBackupFolders(
      chooseDirectory: () async => folder.path,
    );
    final pick = await folders.pick();
    expect(pick, isA<FolderPicked>());
    pick as FolderPicked;
    expect(pick.uri, startsWith('file:///'));
    expect(pick.name, 'Yedekler');
    expect(await folders.hasAccess(pick.uri), isTrue);
  });

  test('ağ klasörü (UNC) seçilemiyor', () async {
    // Ayar kaydı yalnızca sürücü harfli klasörü okur; ağ yolu kaydı bozardı.
    final folders = DesktopBackupFolders(
      chooseDirectory: () async => r'\\NAS\yedek',
    );
    expect(await folders.pick(), isA<FolderPickNetwork>());
  });

  test('seçim penceresi kapatılırsa vazgeçildi', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    expect(await folders.pick(), isA<FolderPickCancelled>());
  });

  test('yazar, listeler ve siler', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final uri = uriOf(root);
    final bytes = Uint8List.fromList([1, 2, 3]);
    expect(await folders.write(uri, 'keykey-1.keykey', bytes), isTrue);
    expect(bytes, everyElement(0), reason: 'yazılan baytlar sıfırlanır');
    expect(
      File('${root.path}${Platform.pathSeparator}keykey-1.keykey')
          .readAsBytesSync(),
      [1, 2, 3],
    );
    Directory('${root.path}${Platform.pathSeparator}alt').createSync();
    expect(await folders.list(uri), ['keykey-1.keykey']);
    expect(await folders.delete(uri, ['keykey-1.keykey', 'yok.keykey']), 1);
    expect(await folders.list(uri), isEmpty);
  });

  // Yarım ya da doğrulanmamış dosya geçerli yedek adıyla kalırsa budama
  // onu yedek sayıp son iyi yedeği silebilir (Android'deki gibi ara dosya).
  test('ara dosyaya yazar; yazılamazsa son adla dosya kalmıyor', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final uri = uriOf(root);
    final sep = Platform.pathSeparator;
    Directory('${root.path}${sep}keykey-2.keykey.part').createSync();

    expect(await folders.write(uri, 'keykey-2.keykey', Uint8List(3)), isFalse);
    expect(File('${root.path}${sep}keykey-2.keykey').existsSync(), isFalse);

    expect(await folders.write(uri, 'keykey-3.keykey', Uint8List(3)), isTrue);
    expect(File('${root.path}${sep}keykey-3.keykey').existsSync(), isTrue);
    expect(
      File('${root.path}${sep}keykey-3.keykey.part').existsSync(),
      isFalse,
    );
  });

  // Yavaş ya da takılan bir sürücü arayüzü dondurmasın.
  test('dosya işlemleri çağıranı bekletmiyor', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final target = File('${root.path}${Platform.pathSeparator}a.keykey');

    final writing = folders.write(uriOf(root), 'a.keykey', Uint8List(3));
    expect(target.existsSync(), isFalse);
    expect(await writing, isTrue);
    expect(target.existsSync(), isTrue);
  });

  test('aynı anda yapılan erişim denemeleri birbirini bozmuyor', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final results = await Future.wait([
      for (var i = 0; i < 20; i++) folders.hasAccess(uriOf(root)),
    ]);
    expect(results, everyElement(isTrue));
    expect(root.listSync(), isEmpty);
  });

  test('ad yol ayıracı içeremez', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final uri = uriOf(root);
    expect(
      await folders.write(uri, r'..\disari.keykey', Uint8List(1)),
      isFalse,
    );
    expect(await folders.write(uri, '../disari.keykey', Uint8List(1)), isFalse);
  });

  test('olmayan klasör ve Android adresi erişilemez', () async {
    final folders = DesktopBackupFolders(chooseDirectory: () async => null);
    final missing = uriOf(
      Directory('${root.path}${Platform.pathSeparator}yok'),
    );
    expect(await folders.hasAccess(missing), isFalse);
    expect(await folders.list(missing), isNull);
    const android = 'content://com.android.externalstorage.documents/tree/x';
    expect(await folders.hasAccess(android), isFalse);
    expect(await folders.list(android), isNull);
    expect(await folders.write(android, 'a.keykey', Uint8List(1)), isFalse);
  });
}
