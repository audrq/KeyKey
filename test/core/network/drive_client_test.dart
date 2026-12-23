import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/network/drive_client.dart';
import 'package:keykey/core/network/sync_transport.dart';

import 'fake_drive_server.dart';

const _own = 'keykey-sync-a1b2c3.keykey';
const _other = 'keykey-sync-d4e5f6.keykey';

void main() {
  late FakeDriveServer server;
  late List<bool> tokenCalls;
  late List<String> tokens;

  setUp(() async {
    server = FakeDriveServer();
    await server.start();
    tokenCalls = [];
    tokens = ['izin-1'];
  });

  tearDown(() => server.stop());

  DriveClient client({
    String account = 'furkan@gmail.com',
    int? maxListBytes,
    int? maxFileBytes,
    Duration requestTimeout = const Duration(seconds: 5),
  }) => DriveClient(
    account: account,
    token: ({required renew}) async {
      tokenCalls.add(renew);
      return tokens.isEmpty ? 'izin-1' : tokens.removeAt(0);
    },
    apiBase: server.apiBase,
    uploadBase: server.uploadBase,
    requestTimeout: requestTimeout,
    retryDelay: Duration.zero,
    maxListBytes: maxListBytes ?? 1024 * 1024,
    maxFileBytes: maxFileBytes ?? 64 * 1024 * 1024,
  );

  Matcher fails(SyncFailureKind kind) => throwsA(
    isA<SyncTransportException>().having((e) => e.kind, 'kind', kind),
  );

  Iterable<FakeDriveRequest> filesRequests() =>
      server.requests.where((r) => r.path != '/drive/v3/about');

  group('hesap denetimi', () {
    test('ilk işlemden önce bir kez about soruluyor', () async {
      final drive = client(account: 'Furkan@Gmail.com');
      server.email = 'FURKAN@gmail.com';
      await drive.ensureFolder();
      await drive.list();
      await drive.list();
      final about = server.requests.where((r) => r.path == '/drive/v3/about');
      expect(about, hasLength(1));
      expect(about.single.query['fields'], 'user(emailAddress)');
      expect(server.requests.first.path, '/drive/v3/about');
    });

    test('başka hesapsa hiçbir dosya isteği yapılmıyor', () async {
      server.email = 'baska@gmail.com';
      final drive = client();
      await expectLater(drive.list(), fails(SyncFailureKind.accountMismatch));
      await expectLater(
        drive.write(_own, Uint8List.fromList([1])),
        fails(SyncFailureKind.accountMismatch),
      );
      expect(filesRequests(), isEmpty);
    });

    test('masaüstü girişi için iznin hesabı soruluyor', () async {
      server.email = 'Furkan@Gmail.com';
      expect(
        await DriveClient.accountEmail('izin-1', apiBase: server.apiBase),
        'furkan@gmail.com',
      );
      expect(filesRequests(), isEmpty);
      await expectLater(
        DriveClient.accountEmail('gecersiz', apiBase: server.apiBase),
        fails(SyncFailureKind.unauthorized),
      );
    });

    test('e-postasız about yanıtı anlaşılmıyor', () async {
      server.faults.add(
        FakeDriveFault((r) => r.path.endsWith('/about'), HttpStatus.ok),
      );
      await expectLater(client().list(), fails(SyncFailureKind.badResponse));
    });
  });

  group('list', () {
    test('uygulama klasörünü süzgeçle, sayfa sayfa listeler', () async {
      server.pageSize = 1;
      final a = server.put(_own, [1, 2, 3]);
      server
        ..put(_other, [4])
        ..put('keykey-sync-notlar.txt', [5])
        ..put('keykey-sync-x/y.keykey', [6]);
      final files = await client().list();
      expect(files.map((f) => f.name), unorderedEquals([_own, _other]));
      final own = files.firstWhere((f) => f.name == _own);
      expect(own.etag, md5.convert([1, 2, 3]).toString());
      expect(own.size, 3);
      expect(own.modified, a.modified);
      final lists = server.requests.where((r) => r.path == '/drive/v3/files');
      expect(lists, hasLength(4));
      final query = lists.first.query;
      expect(query['spaces'], 'appDataFolder');
      expect(query['q'], contains("name contains 'keykey-'"));
      expect(query['q'], contains('trashed=false'));
      expect(query['fields'], contains('nextPageToken'));
      expect(query['fields'], contains('md5Checksum'));
      expect(lists.elementAt(1).query['pageToken'], '1');
    });

    test(
      'dur notları da listeleniyor, ilgisiz dosyalar listelenmiyor',
      () async {
        // Senkronu öteki cihazlarda durdurmak (resources/docs/senkron-durdurma.md).
        server
          ..put(_own, [1])
          ..put('keykey-dur-hepsi.keykey', [2])
          ..put('keykey-dur-0f0f0f.keykey', [3])
          ..put('notlar.txt', [4])
          ..put('keykey-dur-hepsi.txt', [5]);
        final files = await client().list();
        expect(
          files.map((f) => f.name),
          unorderedEquals([
            _own,
            'keykey-dur-hepsi.keykey',
            'keykey-dur-0f0f0f.keykey',
          ]),
        );
      },
    );

    test('aynı adda iki dosyadan en son değişeni bildirir', () async {
      server
        ..put(_other, [1])
        ..put(_other, [2]);
      final files = await client().list();
      expect(files.single.etag, md5.convert([2]).toString());
    });

    test('sınırı aşan liste yanıtı', () async {
      for (var i = 0; i < 20; i++) {
        server.put('keykey-sync-${'$i'.padLeft(6, '0')}.keykey', [i]);
      }
      await expectLater(
        client(maxListBytes: 512).list(),
        fails(SyncFailureKind.tooLarge),
      );
    });

    test('bozuk JSON', () async {
      server.faults.add(
        FakeDriveFault(
          (r) => r.path == '/drive/v3/files',
          HttpStatus.ok,
          reason: 'x',
        ),
      );
      // Sahte hata gövdesi 200 ile gelir ama `files` alanı yoktur.
      await expectLater(client().list(), fails(SyncFailureKind.badResponse));
    });
  });

  group('read', () {
    test('dosyanın içeriği', () async {
      server.put(_other, [7, 8, 9]);
      expect(await client().read(_other), [7, 8, 9]);
    });

    test('aynı adda iki dosyadan en son değişeni okur', () async {
      server
        ..put(_other, [1], modified: DateTime.utc(2026, 12, 2))
        ..put(_other, [2], modified: DateTime.utc(2026, 12));
      expect(await client().read(_other), [1]);
    });

    test('olmayan dosya notFound', () async {
      await expectLater(client().read(_other), fails(SyncFailureKind.notFound));
    });

    test('sınırı aşan dosya tooLarge', () async {
      server.put(_other, List.filled(100, 1));
      await expectLater(
        client(maxFileBytes: 50).read(_other),
        fails(SyncFailureKind.tooLarge),
      );
    });
  });

  group('write', () {
    test('yeni dosya sürdürülebilir yüklemeyle oluşturuluyor', () async {
      await client().write(_own, Uint8List.fromList([1, 2]));
      final file = server.named(_own).single;
      expect(file.bytes, [1, 2]);
      final start = server.requests.firstWhere((r) => r.method == 'POST');
      expect(start.path, '/upload/drive/v3/files');
      expect(start.query['uploadType'], 'resumable');
      expect(start.query['fields'], 'id,md5Checksum,headRevisionId');
      expect(jsonDecode(utf8.decode(start.body)), {
        'name': _own,
        'parents': ['appDataFolder'],
      });
      final puts = server.requests.where((r) => r.method == 'PUT');
      expect(puts, hasLength(1));
      expect(puts.single.body, [1, 2]);
    });

    test('var olan dosya PATCH ile güncelleniyor', () async {
      final existing = server.put(_own, [1]);
      await client().write(_own, Uint8List.fromList([3]));
      expect(server.named(_own).single.id, existing.id);
      expect(existing.bytes, [3]);
      final start = server.requests.firstWhere((r) => r.method == 'PATCH');
      expect(start.path, '/upload/drive/v3/files/${existing.id}');
      expect(start.query['uploadType'], 'resumable');
      expect(server.requests.where((r) => r.method == 'POST'), isEmpty);
    });

    test('dur notu iki kez yazılınca tek dosya kalıyor', () async {
      const note = 'keykey-dur-a1b2c3.keykey';
      await client().write(note, Uint8List.fromList([1]));
      await client().write(note, Uint8List.fromList([2]));
      expect(server.named(note).single.bytes, [2]);
      expect(await client().read(note), [2]);
      await client().delete(note);
      expect(server.named(note), isEmpty);
    });

    test('kendi adındaki fazlayı siler, başkasınınkine dokunmaz', () async {
      server
        ..put(_own, [1])
        ..put(_own, [2])
        ..put(_other, [3])
        ..put(_other, [4]);
      await client().write(_own, Uint8List.fromList([5]));
      expect(server.named(_own).single.bytes, [5]);
      expect(server.named(_other), hasLength(2));
    });

    test('yazmadan sonra eski sürümler siliniyor', () async {
      final file = server.put(_own, [1]);
      final drive = client();
      await drive.write(_own, Uint8List.fromList([2]));
      await drive.write(_own, Uint8List.fromList([3]));
      expect(file.revisions, hasLength(1));
      final deletes = server.requests.where(
        (r) => r.method == 'DELETE' && r.path.contains('/revisions/'),
      );
      expect(deletes, hasLength(2));
    });

    test('sürüm listesi yeniden eskiye sıralansa da en yenisi kalır', () async {
      final file = server.put(_own, [1]);
      server.revisionsNewestFirst = true;
      await client().write(_own, Uint8List.fromList([2]));
      expect(file.revisions, hasLength(1));
      expect(file.revisions.single, isNot('surum-2'));
      expect(file.bytes, [2]);
    });

    test('yükleme en yeni sürümü bildirmezse sürüm silinmez', () async {
      final file = server.put(_own, [1]);
      server.reportHeadRevision = false;
      await client().write(_own, Uint8List.fromList([2]));
      expect(file.revisions, hasLength(2));
      expect(
        server.requests.where((r) => r.path.contains('/revisions')),
        isEmpty,
      );
    });

    test('yeni dosya 201 ile oluşturulunca yazma başarılı', () async {
      server.createdStatus = HttpStatus.created;
      await client().write(_own, Uint8List.fromList([7]));
      expect(server.named(_own).single.bytes, [7]);
    });

    test('sürüm silme başarısız olsa da yazma başarılı', () async {
      server
        ..put(_own, [1])
        ..faults.add(
          FakeDriveFault(
            (r) => r.path.contains('/revisions'),
            HttpStatus.internalServerError,
            times: 10,
          ),
        );
      await client().write(_own, Uint8List.fromList([2]));
      expect(server.named(_own).single.bytes, [2]);
    });

    test('özet tutmazsa ya da yoksa badResponse', () async {
      for (final checksum in ['0' * 32, '']) {
        server.md5Override = checksum;
        await expectLater(
          client().write(_own, Uint8List.fromList([1])),
          fails(SyncFailureKind.badResponse),
          reason: checksum,
        );
      }
    });

    test('başka sunucuya giden oturum adresine istek yapılmıyor', () async {
      final elsewhere = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var hits = 0;
      elsewhere.listen((request) async {
        hits++;
        await request.response.close();
      });
      addTearDown(() => elsewhere.close(force: true));
      server.uploadLocation =
          'http://127.0.0.1:${elsewhere.port}/upload/drive/v3/files?upload_id=x';
      await expectLater(
        client().write(_own, Uint8List.fromList([1])),
        fails(SyncFailureKind.badResponse),
      );
      expect(hits, 0);
    });

    test('yükleme yarıda kalırsa offline, eski içerik yerinde', () async {
      final file = server.put(_own, [1]);
      server.dropUpload = true;
      await expectLater(
        client().write(_own, Uint8List.fromList([2])),
        fails(SyncFailureKind.offline),
      );
      expect(file.bytes, [1]);
    });
  });

  group('delete', () {
    test('adı taşıyan bütün dosyalar siliniyor', () async {
      server
        ..put(_own, [1])
        ..put(_own, [2])
        ..put(_other, [3]);
      await client().delete(_own);
      expect(server.named(_own), isEmpty);
      expect(server.named(_other), hasLength(1));
    });

    test('olmayan dosya ve arada silinen dosya sorun değil', () async {
      await client().delete(_own);
      server
        ..put(_own, [1])
        ..faults.add(
          FakeDriveFault((r) => r.method == 'DELETE', HttpStatus.notFound),
        );
      await client().delete(_own);
    });
  });

  group('hatalar', () {
    test('401 bir kez yeni izinle yeniden deneniyor', () async {
      tokens = ['eski', 'izin-1'];
      server.put(_other, [1]);
      expect(await client().read(_other), [1]);
      expect(tokenCalls, [false, true]);
    });

    test('yeni izin de reddedilirse unauthorized', () async {
      tokens = ['eski', 'daha-eski'];
      await expectLater(client().list(), fails(SyncFailureKind.unauthorized));
      expect(tokenCalls, [false, true]);
    });

    test('izin kaynağının hatası olduğu gibi geçiyor', () async {
      for (final kind in [
        SyncFailureKind.consentRequired,
        SyncFailureKind.googleUnavailable,
      ]) {
        final drive = DriveClient(
          account: 'furkan@gmail.com',
          token: ({required renew}) async => throw SyncTransportException(kind),
          apiBase: server.apiBase,
          uploadBase: server.uploadBase,
        );
        await expectLater(drive.list(), fails(kind));
      }
      expect(server.requests, isEmpty);
    });

    test('durum kodları', () async {
      final cases = <(int, String?, SyncFailureKind)>[
        (
          HttpStatus.forbidden,
          'storageQuotaExceeded',
          SyncFailureKind.insufficientStorage,
        ),
        (
          HttpStatus.forbidden,
          'insufficientPermissions',
          SyncFailureKind.unauthorized,
        ),
        (HttpStatus.forbidden, 'rateLimitExceeded', SyncFailureKind.server),
        (HttpStatus.forbidden, 'userRateLimitExceeded', SyncFailureKind.server),
        (HttpStatus.tooManyRequests, null, SyncFailureKind.server),
        (HttpStatus.serviceUnavailable, null, SyncFailureKind.server),
        (HttpStatus.found, null, SyncFailureKind.redirect),
        (HttpStatus.badRequest, null, SyncFailureKind.badResponse),
      ];
      for (final (status, reason, kind) in cases) {
        server.faults
          ..clear()
          ..add(
            FakeDriveFault(
              (r) => r.path == '/drive/v3/files',
              status,
              reason: reason,
              times: 2,
            ),
          );
        await expectLater(
          client().list(),
          fails(kind),
          reason: '$status $reason',
        );
      }
    });

    test('geçici hata bir kez yeniden denenince geçiyor', () async {
      for (final (status, reason) in [
        (HttpStatus.serviceUnavailable, null),
        (HttpStatus.tooManyRequests, null),
        (HttpStatus.forbidden, 'rateLimitExceeded'),
      ]) {
        server.faults
          ..clear()
          ..add(
            FakeDriveFault(
              (r) => r.path == '/drive/v3/files',
              status,
              reason: reason,
            ),
          );
        expect(await client().list(), isEmpty, reason: '$status');
      }
    });

    test('zaman aşımı offline', () async {
      server.delay = const Duration(milliseconds: 500);
      await expectLater(
        client(requestTimeout: const Duration(milliseconds: 100)).list(),
        fails(SyncFailureKind.offline),
      );
    });

    test('sunucu kapalıysa offline', () async {
      final drive = client();
      await server.stop();
      await expectLater(drive.list(), fails(SyncFailureKind.offline));
    });

    test('hata metinleri izin, e-posta ve kimlik taşımıyor', () async {
      server.email = 'baska@gmail.com';
      final errors = <Object>[];
      for (final run in [() => client().list(), () => client().read(_other)]) {
        try {
          await run();
        } on Object catch (e) {
          errors.add(e);
        }
      }
      for (final error in errors) {
        expect('$error', isNot(contains('izin-1')));
        expect('$error', isNot(contains('@')));
        expect('$error', isNot(contains('dosya-')));
      }
    });
  });

  group('sıkıştırma', () {
    test('sıkıştırılmış dosya yanıtı açılmadan reddediliyor', () async {
      server
        ..gzipFileReads = true
        ..put(_other, List.filled(200000, 0));
      await expectLater(
        client(maxFileBytes: 1000).read(_other),
        fails(SyncFailureKind.badResponse),
      );
    });

    test('sıkıştırılmış liste yanıtı açılmadan reddediliyor', () async {
      server
        ..gzipLists = true
        ..put(_other, [1]);
      await expectLater(
        client(maxListBytes: 50).list(),
        fails(SyncFailureKind.badResponse),
      );
    });

    test('sıkıştırılmış hata gövdesi boş sayılıyor, durum kodu yeniden '
        'denemeyi yönetiyor', () async {
      server
        ..gzipErrors = true
        ..faults.add(
          FakeDriveFault(
            (r) => r.path == '/drive/v3/files',
            HttpStatus.serviceUnavailable,
          ),
        );
      expect(await client().list(), isEmpty);
      expect(
        server.requests.where((r) => r.path == '/drive/v3/files'),
        hasLength(2),
      );
    });

    test('sıkıştırılmış 401 gövdesi izin yenilemeyi tetikliyor', () async {
      tokens = ['eski', 'izin-1'];
      server.gzipErrors = true;
      expect(await client().list(), isEmpty);
      expect(tokenCalls, [false, true]);
    });

    test('Content-Length olmayan parçalı yanıtlar çalışıyor', () async {
      server
        ..chunked = true
        ..put(_other, [7, 8, 9]);
      expect(await client().list(), hasLength(1));
      expect(await client().read(_other), [7, 8, 9]);
      await client().write(_own, Uint8List.fromList([4, 5]));
      expect(server.named(_own).single.bytes, [4, 5]);
    });
  });

  group('istekler', () {
    test('User-Agent KeyKey, Bearer izin, çerez yok', () async {
      await client().write(_own, Uint8List.fromList([1]));
      for (final request in server.requests) {
        expect(request.headers.value(HttpHeaders.userAgentHeader), 'KeyKey');
        expect(request.headers.value(HttpHeaders.cookieHeader), isNull);
        expect(
          request.headers.value(HttpHeaders.authorizationHeader),
          'Bearer izin-1',
        );
        expect(
          request.headers.value(HttpHeaders.acceptEncodingHeader),
          'identity',
        );
      }
    });

    test('yerel olmayan şifresiz ya da başka sunucu adresi reddediliyor', () {
      for (final base in [
        'http://www.googleapis.com/drive/v3/',
        'https://example.com/drive/v3/',
        'http://192.168.1.2/drive/v3/',
      ]) {
        expect(
          () => DriveClient(
            account: 'a@b.c',
            token: ({required renew}) async => 'x',
            apiBase: Uri.parse(base),
          ),
          throwsArgumentError,
          reason: base,
        );
      }
      DriveClient(account: 'a@b.c', token: ({required renew}) async => 'x');
    });
  });
}
