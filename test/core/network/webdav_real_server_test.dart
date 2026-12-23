import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/network/webdav_client.dart';

/// Elle çalıştırılan gerçek WebDAV denemesi:
/// `KEYKEY_WEBDAV_URL` (isteğe bağlı `KEYKEY_WEBDAV_USER`,
/// `KEYKEY_WEBDAV_PASSWORD`) tanımlı değilse atlanır. Adres istemcinin
/// güvenlik kuralına uymalı: https ya da bu telefonun kendi adresi.
void main() {
  final raw = Platform.environment['KEYKEY_WEBDAV_URL']?.trim();
  final username = Platform.environment['KEYKEY_WEBDAV_USER'] ?? '';
  final password = Platform.environment['KEYKEY_WEBDAV_PASSWORD'] ?? '';

  test(
    'gerçek WebDAV sunucusunda listeleme, yazma, okuma, üzerine yazma, silme',
    () async {
      final client = WebDavClient(
        folder: Uri.parse(raw!),
        username: username,
        password: password,
      );
      final name =
          'keykey-real-${DateTime.now().microsecondsSinceEpoch}.keykey';
      final small = Uint8List.fromList(List.generate(1024, (i) => i % 256));
      final large = Uint8List(1024 * 1024);
      final overwritten = Uint8List.fromList(
        List.generate(4096, (i) => (i * 7) % 256),
      );
      try {
        await client.ensureFolder();
        await client.list();
        await client.write(name, small);
        expect(await client.read(name), small);
        expect([for (final f in await client.list()) f.name], contains(name));
        await client.write(name, large);
        expect(await client.read(name), large);
        await client.write(name, overwritten);
        expect(await client.read(name), overwritten);
        await client.delete(name);
        expect([
          for (final f in await client.list()) f.name,
        ], isNot(contains(name)));
      } finally {
        try {
          await client.delete(name);
        } on SyncTransportException {
          // Temizlik hatası asıl sonucu gizlemesin.
        }
      }
    },
    skip: raw == null || raw.isEmpty
        ? 'Yalnızca KEYKEY_WEBDAV_URL tanımlıysa çalışır.'
        : false,
  );
}
