import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/authenticator/data/base32.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';

void main() {
  final secret = Base32.decodeCanonical('JBSWY3DPEHPK3PXP');
  final loginId = Uint8List.fromList(List.generate(16, (i) => i));

  final full = OtpContent(
    parameters: OtpParameters.totp(
      secret: secret,
      algorithm: OtpAlgorithm.sha512,
      digits: 7,
      period: 45,
    ),
    issuer: 'Örnek Servis',
    account: 'kullanıcı@example.com',
    loginId: loginId,
    notes: 'Bir not',
    favorite: true,
    trashedAt: DateTime.utc(2026, 11, 6, 9),
  );

  Map<String, Object?> json(OtpContent content) =>
      jsonDecode(utf8.decode(content.toJsonBytes())) as Map<String, Object?>;

  Uint8List bytes(Map<String, Object?> map) =>
      Uint8List.fromList(utf8.encode(jsonEncode(map)));

  void expectSame(OtpContent actual, OtpContent expected) {
    expect(actual.parameters, expected.parameters);
    expect(actual.issuer, expected.issuer);
    expect(actual.account, expected.account);
    expect(actual.loginId, expected.loginId);
    expect(actual.notes, expected.notes);
    expect(actual.favorite, expected.favorite);
    expect(actual.trashedAt, expected.trashedAt);
  }

  group('biçim', () {
    test('yazılan aynen okunuyor', () {
      expectSame(OtpContent.fromJsonBytes(full.toJsonBytes()), full);
    });

    test('Steam aynen okunuyor, sabit değerler yazılıyor', () {
      final steam = OtpContent(
        parameters: OtpParameters.steam(secret: secret),
        issuer: 'Steam',
        account: 'oyuncu',
      );
      final read = OtpContent.fromJsonBytes(steam.toJsonBytes());
      expectSame(read, steam);
      expect(json(steam)['kind'], 'steam');
      expect(json(steam)['algorithm'], 'SHA1');
      expect(json(steam)['digits'], 5);
      expect(json(steam)['period'], 30);
      expect(json(steam)['counter'], isNull);
    });

    test('HOTP aynen okunuyor', () {
      final hotp = OtpContent(
        parameters: OtpParameters.hotp(secret: secret, counter: 12),
      );
      final read = OtpContent.fromJsonBytes(hotp.toJsonBytes());
      expectSame(read, hotp);
      expect(json(hotp)['period'], isNull);
      expect(json(hotp)['counter'], 12);
    });

    test('sabit örnek dosya açılıyor', () {
      // Bu dosya değişmez: eski kasalar her sürümde açılmalı.
      final fixture = File('test/fixtures/vault/otp-v1.json').readAsBytesSync();

      final content = OtpContent.fromJsonBytes(fixture);

      expect(
        content.parameters,
        OtpParameters.totp(
          secret: secret,
          algorithm: OtpAlgorithm.sha256,
          digits: 8,
          period: 60,
        ),
      );
      expect(content.issuer, 'Örnek');
      expect(content.account, 'kullanici@example.com');
      expect(content.loginId, loginId);
      expect(content.notes, 'Not');
      expect(content.favorite, isTrue);
      expect(content.trashedAt, isNull);
    });

    test('yazılan JSON belgedeki biçimde', () {
      final map = json(full);
      expect(map.keys.toSet(), {
        'version',
        'kind',
        'issuer',
        'account',
        'secret',
        'algorithm',
        'digits',
        'period',
        'counter',
        'loginId',
        'notes',
        'favorite',
        'trashedAt',
      });
      expect(map['version'], 1);
      expect(map['kind'], 'totp');
      expect(map['secret'], 'JBSWY3DPEHPK3PXP');
      expect(map['algorithm'], 'SHA512');
      expect(map['loginId'], '000102030405060708090a0b0c0d0e0f');
      expect(
        map['trashedAt'],
        DateTime.utc(2026, 11, 6, 9).millisecondsSinceEpoch,
      );
    });
  });

  group('katı okuma', () {
    late Map<String, Object?> valid;

    setUp(() => valid = json(full));

    void rejects(Map<String, Object?> map, String reason) {
      expect(
        () => OtpContent.fromJsonBytes(bytes(map)),
        throwsA(isA<InvalidOtpContentException>()),
        reason: reason,
      );
    }

    test('geçerli örnek okunuyor', () {
      expect(OtpContent.fromJsonBytes(bytes(valid)).issuer, 'Örnek Servis');
    });

    test('JSON olmayan ve nesne olmayan içerik', () {
      for (final text in ['', '{', '[]', '"metin"', 'null']) {
        expect(
          () => OtpContent.fromJsonBytes(Uint8List.fromList(utf8.encode(text))),
          throwsA(isA<InvalidOtpContentException>()),
          reason: text,
        );
      }
      expect(
        () => OtpContent.fromJsonBytes(Uint8List.fromList([0xff, 0xfe])),
        throwsA(isA<InvalidOtpContentException>()),
      );
    });

    test('eksik ve fazla alan', () {
      for (final key in valid.keys) {
        rejects({...valid}..remove(key), 'eksik $key');
      }
      rejects({...valid, 'image': 'https://example.com/logo.png'}, 'fazla');
    });

    test('bilinmeyen sürüm', () {
      rejects({...valid, 'version': 2}, 'sürüm 2');
      rejects({...valid, 'version': '1'}, 'metin sürüm');
    });

    test('yanlış türler', () {
      const wrong = <String, Object?>{
        'kind': 'yandex',
        'issuer': 1,
        'account': null,
        'algorithm': 'MD5',
        'digits': '6',
        'period': 30.5,
        'loginId': 5,
        'notes': false,
        'favorite': 'true',
        'trashedAt': '2026',
      };
      wrong.forEach((key, value) => rejects({...valid, key: value}, key));
    });

    test('anahtar yalnızca bizim yazdığımız Base32 biçiminde', () {
      for (final value in [
        'jbswy3dpehpk3pxp',
        'JBSWY3DPEHPK3PXP====',
        'JBSW Y3DP',
        'JBSWY3DPEHPK3PX1',
        '',
        'MZ',
      ]) {
        rejects({...valid, 'secret': value}, value);
      }
      rejects({...valid, 'secret': Base32.encode(List.filled(257, 1))}, 'uzun');
    });

    test('sınır dışı değerler', () {
      rejects({...valid, 'digits': 5}, 'digits 5');
      rejects({...valid, 'digits': 9}, 'digits 9');
      rejects({...valid, 'period': 0}, 'period 0');
      rejects({...valid, 'period': 3601}, 'period 3601');
      rejects({...valid, 'trashedAt': 8640000000000001}, 'tarih taşması');
    });

    test('türe ait olmayan alan dolu olamaz', () {
      rejects({...valid, 'counter': 0}, 'TOTP sayacı');
      rejects({...valid, 'period': null}, 'TOTP süresiz');
      final hotp = {...valid, 'kind': 'hotp', 'period': null, 'counter': 3};
      expect(OtpContent.fromJsonBytes(bytes(hotp)).parameters.counter, 3);
      rejects({...hotp, 'period': 30}, 'HOTP süresi');
      rejects({...hotp, 'counter': null}, 'HOTP sayaçsız');
      rejects({...hotp, 'counter': -1}, 'eksi sayaç');
    });

    test('Steam yalnızca sabit değerleriyle okunuyor', () {
      final steam = {
        ...valid,
        'kind': 'steam',
        'algorithm': 'SHA1',
        'digits': 5,
        'period': 30,
      };
      expect(
        OtpContent.fromJsonBytes(bytes(steam)).parameters.kind,
        OtpKind.steam,
      );
      rejects({...steam, 'digits': 6}, 'Steam 6 hane');
      rejects({...steam, 'period': 60}, 'Steam 60 saniye');
      rejects({...steam, 'period': null}, 'Steam süresiz');
      rejects({...steam, 'algorithm': 'SHA256'}, 'Steam SHA256');
      rejects({...steam, 'counter': 0}, 'Steam sayacı');
      // Steam dışında 5 hane yine geçersiz.
      rejects({...valid, 'digits': 5}, 'TOTP 5 hane');
    });

    test('parola kaydı kimliği 32 küçük harf onaltılık', () {
      for (final value in [
        '000102030405060708090A0B0C0D0E0F',
        '000102030405060708090a0b0c0d0e',
        '000102030405060708090a0b0c0d0e0f00',
        '000102030405060708090a0b0c0d0e0g',
      ]) {
        rejects({...valid, 'loginId': value}, value);
      }
    });

    test('hata mesajı anahtarı içermiyor', () {
      try {
        OtpContent.fromJsonBytes(bytes({...valid, 'secret': 'GİZLİ1'}));
        fail('Hata bekleniyordu');
      } on InvalidOtpContentException catch (error) {
        expect(error.toString(), isNot(contains('GİZLİ1')));
      }
    });
  });

  group('copyWith', () {
    test('kimlik ve çöp kutusu verilmezse korunuyor, null temizliyor', () {
      final same = full.copyWith(notes: 'yeni');
      expect(same.loginId, loginId);
      expect(same.trashedAt, full.trashedAt);
      expect(same.notes, 'yeni');

      final cleared = full.copyWith(loginId: null, trashedAt: null);
      expect(cleared.loginId, isNull);
      expect(cleared.isTrashed, isFalse);
    });

    test('kimlik kopyalanıyor ve uzunluğu denetleniyor', () {
      final source = Uint8List.fromList(loginId);
      final content = OtpContent(parameters: full.parameters, loginId: source);
      source[0] = 99;
      expect(content.loginId![0], 0);
      expect(
        () => OtpContent(parameters: full.parameters, loginId: Uint8List(15)),
        throwsArgumentError,
      );
    });
  });

  group('rebase', () {
    final otherSecret = Base32.decodeCanonical('MFRGGZDFMZTWQ2LK');
    final thirdSecret = Base32.decodeCanonical('ONXW2ZJAMRQXIYJAO5UXI2BAAA');
    final otherLoginId = Uint8List.fromList(List.generate(16, (i) => 16 + i));

    test('dokunulmayan alanlar, yeni gizli anahtar, favori, çöp ve eşleşme '
        'latestten korunur', () {
      final original = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'GitHub',
        account: 'ali@example.com',
        notes: 'ilk',
      );
      final trashedAt = DateTime.utc(2026, 11, 20);
      final latest = original.copyWith(
        parameters: OtpParameters.totp(
          secret: otherSecret,
          algorithm: OtpAlgorithm.sha256,
          digits: 8,
          period: 60,
        ),
        account: 'yeni@example.com',
        notes: 'senkron-not',
        loginId: loginId,
        favorite: true,
        trashedAt: trashedAt,
      );
      final form = original.copyWith(issuer: 'GitHub İş');

      final rebased = form.rebase(original: original, latest: latest);

      expect(rebased.issuer, 'GitHub İş');
      expect(rebased.account, 'yeni@example.com');
      expect(rebased.notes, 'senkron-not');
      expect(rebased.loginId, loginId);
      expect(rebased.favorite, isTrue);
      expect(rebased.trashedAt, trashedAt);
      expect(rebased.parameters, latest.parameters);
    });

    test('formda değişen gizli anahtar ve parametreler tutarlı kalır', () {
      final original = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'Servis',
      );
      // Senkron Steam'e çevirdi, kullanıcı formda 8 haneli SHA256 TOTP yaptı.
      final latest = original.copyWith(
        parameters: OtpParameters.steam(secret: otherSecret),
        notes: 'senkron-not',
        loginId: otherLoginId,
      );
      final form = original.copyWith(
        parameters: OtpParameters.totp(
          secret: thirdSecret,
          algorithm: OtpAlgorithm.sha256,
          digits: 8,
          period: 45,
        ),
      );

      final rebased = form.rebase(original: original, latest: latest);

      expect(rebased.parameters, form.parameters);
      expect(rebased.notes, 'senkron-not');
      expect(rebased.loginId, otherLoginId);
    });

    test('formda değişen eşleşme kazanır, kaldırılan eşleşme silinir', () {
      final original = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'Servis',
        loginId: loginId,
      );
      final latest = original.copyWith(notes: 'senkron-not');

      expect(
        original
            .copyWith(loginId: otherLoginId)
            .rebase(original: original, latest: latest)
            .loginId,
        otherLoginId,
      );
      expect(
        original
            .copyWith(loginId: null)
            .rebase(original: original, latest: latest)
            .loginId,
        isNull,
      );
    });

    test('HOTP sayacı dokunulmadığında latestten alınır, geri gitmez', () {
      final original = OtpContent(
        parameters: OtpParameters.hotp(secret: secret, counter: 5),
        issuer: 'HOTP',
      );
      final latest = original.copyWith(
        parameters: original.parameters.withCounter(9),
        notes: 'senkron',
      );

      // Sayaca dokunmadan başka alan değişti → sayaç 9.
      final untouched = original
          .copyWith(issuer: 'Yeni')
          .rebase(original: original, latest: latest);
      expect(untouched.issuer, 'Yeni');
      expect(untouched.notes, 'senkron');
      expect(untouched.parameters.counter, 9);

      // Algoritma değişti ama sayaca dokunulmadı → sayaç yine 9.
      final algoChanged = original
          .copyWith(
            parameters: OtpParameters.hotp(
              secret: secret,
              algorithm: OtpAlgorithm.sha256,
              counter: 5,
            ),
          )
          .rebase(original: original, latest: latest);
      expect(algoChanged.parameters.algorithm, OtpAlgorithm.sha256);
      expect(algoChanged.parameters.counter, 9);

      // Kullanıcı 9'dan küçük bir sayaç (7) girdi → geri gitmez, 9 kalır.
      final smaller = original
          .copyWith(parameters: original.parameters.withCounter(7))
          .rebase(original: original, latest: latest);
      expect(smaller.parameters.counter, 9);

      // Kullanıcı 9'dan büyük bir sayaç (12) girdi → 12 olur.
      final larger = original
          .copyWith(parameters: original.parameters.withCounter(12))
          .rebase(original: original, latest: latest);
      expect(larger.parameters.counter, 12);
    });

    test('HOTP sayacı latestte değişmediyse kullanıcının bilerek düşürdüğü '
        'değer korunur', () {
      final original = OtpContent(
        parameters: OtpParameters.hotp(secret: secret, counter: 10),
        issuer: 'HOTP',
      );
      final latest = original.copyWith(notes: 'senkron');

      final rebased = original
          .copyWith(parameters: original.parameters.withCounter(3))
          .rebase(original: original, latest: latest);

      expect(rebased.parameters.counter, 3);
      expect(rebased.notes, 'senkron');
    });

    test('senkron yeni anahtar getirdiyse eski anahtarın sayacı ona '
        'taşınmaz', () {
      final original = OtpContent(
        parameters: OtpParameters.hotp(secret: secret, counter: 50),
        issuer: 'HOTP',
      );
      final latest = original.copyWith(
        parameters: OtpParameters.hotp(secret: otherSecret),
      );

      // Yalnızca ad değişti.
      final renamed = original
          .copyWith(issuer: 'Yeni')
          .rebase(original: original, latest: latest);
      expect(renamed.issuer, 'Yeni');
      expect(renamed.parameters, latest.parameters);

      // Kullanıcının girdiği sayaç da eski anahtarındı.
      final counterChanged = original
          .copyWith(parameters: original.parameters.withCounter(60))
          .rebase(original: original, latest: latest);
      expect(counterChanged.parameters, latest.parameters);
    });

    test('formda yeni anahtar girildiyse sayaç formdaki gibi kalır', () {
      final original = OtpContent(
        parameters: OtpParameters.hotp(secret: secret, counter: 50),
        issuer: 'HOTP',
      );
      final form = original.copyWith(
        parameters: OtpParameters.hotp(secret: otherSecret),
      );

      // Senkron eski anahtarın sayacını ilerletti.
      expect(
        form
            .rebase(
              original: original,
              latest: original.copyWith(
                parameters: original.parameters.withCounter(51),
              ),
            )
            .parameters,
        form.parameters,
      );
      // Senkron da başka bir anahtar getirdi: kaydedilen form kazanır.
      expect(
        form
            .rebase(
              original: original,
              latest: original.copyWith(
                parameters: OtpParameters.hotp(secret: thirdSecret, counter: 7),
              ),
            )
            .parameters,
        form.parameters,
      );
    });

    test('anahtara dokunulmadıysa senkronun yeni anahtarı bütün kümesiyle '
        'korunur', () {
      final original = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'Servis',
      );
      final forms = {
        'basamak': OtpParameters.totp(secret: secret, digits: 8),
        'süre': OtpParameters.totp(secret: secret, period: 60),
        'algoritma': OtpParameters.totp(
          secret: secret,
          algorithm: OtpAlgorithm.sha256,
        ),
        'HOTP': OtpParameters.hotp(secret: secret, counter: 4),
        'Steam': OtpParameters.steam(secret: secret),
      };
      final synced = {
        'TOTP': OtpParameters.totp(secret: otherSecret),
        'HOTP': OtpParameters.hotp(secret: otherSecret, counter: 2),
        'Steam': OtpParameters.steam(secret: otherSecret),
      };
      for (final form in forms.entries) {
        for (final latest in synced.entries) {
          final rebased = original
              .copyWith(parameters: form.value)
              .rebase(
                original: original,
                latest: original.copyWith(parameters: latest.value),
              );
          expect(
            rebased.parameters,
            latest.value,
            reason: 'form ${form.key}, senkron ${latest.key}',
          );
        }
      }
    });

    test('anahtar aynıyken tür değişimi tutarlı kalır', () {
      final totp = OtpContent(
        parameters: OtpParameters.totp(secret: secret),
        issuer: 'Servis',
      );
      final hotp = totp.copyWith(
        parameters: OtpParameters.hotp(secret: secret, counter: 5),
      );
      final steam = totp.copyWith(
        parameters: OtpParameters.steam(secret: secret),
      );

      // Kullanıcı türü HOTP yaptı; en son kayıtta sayaç yok.
      expect(
        hotp.rebase(
          original: totp,
          latest: totp.copyWith(notes: 'x'),
        ),
        isA<OtpContent>().having(
          (content) => content.parameters,
          'parametreler',
          hotp.parameters,
        ),
      );
      // Senkron türü HOTP yaptı; kullanıcı yalnızca adı değiştirdi.
      expect(
        totp
            .copyWith(issuer: 'Yeni')
            .rebase(original: totp, latest: hotp)
            .parameters,
        hotp.parameters,
      );
      // Kullanıcı HOTP'yi bıraktı; senkron eski sayacı ilerletti.
      for (final form in [totp, steam]) {
        expect(
          form
              .rebase(
                original: hotp,
                latest: hotp.copyWith(
                  parameters: hotp.parameters.withCounter(9),
                ),
              )
              .parameters,
          form.parameters,
        );
      }
    });
  });
}
