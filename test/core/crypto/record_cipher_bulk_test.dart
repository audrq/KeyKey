import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:keykey/features/authenticator/data/otp_parameters.dart';
import 'package:keykey/features/vault/data/card_content.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/note_content.dart';
import 'package:keykey/features/vault/data/record_content.dart';
import 'package:sodium/sodium_sumo.dart';

LoginContent? _parseLogin(int _, Uint8List plain) {
  try {
    return LoginContent.fromJsonBytes(plain);
  } on InvalidLoginContentException {
    return null;
  }
}

OtpContent? _parseOtp(int _, Uint8List plain) {
  try {
    return OtpContent.fromJsonBytes(plain);
  } on InvalidOtpContentException {
    return null;
  }
}

CardContent? _parseCard(int _, Uint8List plain) {
  try {
    return CardContent.fromJsonBytes(plain);
  } on InvalidRecordContentException {
    return null;
  }
}

NoteContent? _parseNote(int _, Uint8List plain) {
  try {
    return NoteContent.fromJsonBytes(plain);
  } on InvalidRecordContentException {
    return null;
  }
}

LoginContent? _parseThrowing(int index, Uint8List plain) {
  if (index == 0) throw const FormatException('deneme');
  return _parseLogin(index, plain);
}

Uint8List _recordId(int value) {
  final id = Uint8List(RecordCipher.recordIdLength);
  id.buffer.asByteData().setUint32(0, value);
  return id;
}

List<({Uint8List id, Uint8List blob})> _loginRecords(
  RecordCipher cipher,
  int count,
) {
  final records = <({Uint8List id, Uint8List blob})>[];
  for (var i = 0; i < count; i++) {
    final id = _recordId(i);
    final plain = LoginContent(
      name: 'site-$i',
      password: 'parola-$i',
    ).toJsonBytes();
    try {
      records.add((
        id: id,
        blob: cipher.encrypt(recordId: id, type: 'login', plainText: plain),
      ));
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
  return records;
}

void main() {
  late SodiumSumo sodium;
  late SecureKey vaultKey;
  late Uint8List vaultId;
  late RecordCipher cipher;

  setUpAll(() async {
    sodium = await SodiumSumoInit.init();
    vaultKey = sodium.secureRandom(32);
    vaultId = sodium.randombytes.buf(16);
    cipher = RecordCipher(sodium, vaultKey, vaultId);
  });

  tearDownAll(() {
    cipher.dispose();
    vaultKey.dispose();
  });

  Future<void> checkType<T>({
    required String type,
    required String wrongType,
    required T Function(int index) contentAt,
    required Uint8List Function(T value) toBytes,
    required T? Function(int index, Uint8List plain) parse,
  }) async {
    final records = <StoredRecord>[];
    for (var i = 0; i < 500; i++) {
      final id = _recordId(i);
      final plain = toBytes(contentAt(i < 4 ? 0 : i));
      Uint8List blob;
      try {
        if (i == 1) {
          blob = cipher.encrypt(
            recordId: id,
            type: wrongType,
            plainText: plain,
          );
        } else if (i == 2) {
          blob = cipher.encrypt(
            recordId: _recordId(i + 10000),
            type: type,
            plainText: plain,
          );
        } else if (i == 3) {
          final bad = Uint8List.fromList(utf8.encode('{"version":99}'));
          try {
            blob = cipher.encrypt(recordId: id, type: type, plainText: bad);
          } finally {
            bad.fillRange(0, bad.length, 0);
          }
        } else {
          blob = cipher.encrypt(recordId: id, type: type, plainText: plain);
        }
      } finally {
        plain.fillRange(0, plain.length, 0);
      }
      if (i == 0) {
        blob = Uint8List.fromList(blob);
        blob[blob.length - 1] ^= 1;
      }
      records.add(
        StoredRecord(
          id: id,
          type: type,
          blob: blob,
          createdAt: DateTime.utc(2026, 1, 1, 0, 0, i % 60),
          updatedAt: DateTime.utc(2026, 2, 1, 0, 0, i % 60),
        ),
      );
    }

    List<T?> expectedFor(List<StoredRecord> input) {
      final result = <T?>[];
      for (final (index, record) in input.indexed) {
        final Uint8List plain;
        try {
          plain = cipher.decrypt(
            recordId: record.id,
            type: type,
            blob: record.blob,
          );
        } on CorruptedDataException {
          result.add(null);
          continue;
        }
        try {
          result.add(parse(index, plain));
        } finally {
          plain.fillRange(0, plain.length, 0);
        }
      }
      return result;
    }

    final expected = expectedFor(records);
    expect(expected.where((value) => value == null), hasLength(4));

    final inputs = [
      for (final record in records) (id: record.id, blob: record.blob),
    ];
    final actual = await cipher.decryptAll<T>(type, inputs, parse);
    expect(actual, hasLength(expected.length));
    var unreadable = 0;
    for (var i = 0; i < expected.length; i++) {
      final want = expected[i];
      final got = actual[i];
      if (want == null) {
        unreadable++;
        expect(got, isNull, reason: '$type index $i');
      } else {
        expect(got, isNotNull, reason: '$type index $i');
        expect(toBytes(got as T), toBytes(want), reason: '$type index $i');
      }
    }
    expect(unreadable, 4, reason: type);

    // Küçük liste eşiğin altında bu isolate'te çözülür; aynı sonucu vermeli.
    final small = records.sublist(0, 20);
    final smallExpected = expectedFor(small);
    final smallInputs = [
      for (final record in small) (id: record.id, blob: record.blob),
    ];
    final smallActual = await cipher.decryptAll<T>(type, smallInputs, parse);
    expect(smallActual, hasLength(smallExpected.length));
    for (var i = 0; i < smallExpected.length; i++) {
      final want = smallExpected[i];
      final got = smallActual[i];
      if (want == null) {
        expect(got, isNull, reason: '$type small index $i');
      } else {
        expect(got, isNotNull, reason: '$type small index $i');
        expect(
          toBytes(got as T),
          toBytes(want),
          reason: '$type small index $i',
        );
      }
    }
  }

  group('decryptAll', () {
    test('500 parola kaydı isolate ile aynı sonucu veriyor', () async {
      await checkType<LoginContent>(
        type: 'login',
        wrongType: RecordCipher.otpType,
        contentAt: (i) => LoginContent(
          name: 'site-$i',
          username: 'kullanici-$i',
          password: 'parola-$i',
        ),
        toBytes: (content) => content.toJsonBytes(),
        parse: _parseLogin,
      );
    });

    test('500 2FA kaydı isolate ile aynı sonucu veriyor', () async {
      final secret = ascii.encode('12345678901234567890');
      await checkType<OtpContent>(
        type: RecordCipher.otpType,
        wrongType: 'login',
        contentAt: (i) => OtpContent(
          parameters: OtpParameters.totp(secret: secret),
          issuer: 'servis-$i',
          account: 'hesap-$i',
        ),
        toBytes: (content) => content.toJsonBytes(),
        parse: _parseOtp,
      );
    });

    test('500 kart kaydı isolate ile aynı sonucu veriyor', () async {
      await checkType<CardContent>(
        type: 'card',
        wrongType: 'login',
        contentAt: (i) =>
            CardContent(name: 'kart-$i', number: '4111111111111111'),
        toBytes: (content) => content.toJsonBytes(),
        parse: _parseCard,
      );
    });

    test('500 not kaydı isolate ile aynı sonucu veriyor', () async {
      await checkType<NoteContent>(
        type: 'note',
        wrongType: 'login',
        contentAt: (i) => NoteContent(name: 'not-$i', text: 'metin-$i'),
        toBytes: (content) => content.toJsonBytes(),
        parse: _parseNote,
      );
    });

    test('isolate sonrası çağıranın anahtarı çalışmaya devam ediyor', () async {
      final records = _loginRecords(cipher, 200);

      final result = await cipher.decryptAll<LoginContent>(
        'login',
        records,
        _parseLogin,
      );
      expect(result.whereType<LoginContent>(), hasLength(200));

      final id = _recordId(999);
      final plain = Uint8List.fromList(utf8.encode('deneme'));
      try {
        final blob = cipher.encrypt(
          recordId: id,
          type: 'login',
          plainText: plain,
        );
        expect(cipher.decrypt(recordId: id, type: 'login', blob: blob), plain);
      } finally {
        plain.fillRange(0, plain.length, 0);
      }
      expect(vaultKey.extractBytes(), hasLength(32));
    });

    test(
      "anahtar kopyası ilk await'ten önce alınıyor, dispose çökertmiyor",
      () async {
        final key = sodium.secureRandom(32);
        final localCipher = RecordCipher(sodium, key, vaultId);
        final records = _loginRecords(localCipher, 200);

        final future = localCipher.decryptAll<LoginContent>(
          'login',
          records,
          _parseLogin,
        );
        // Kasa kilitlenir gibi anahtarlar iş sürerken serbest bırakılıyor.
        localCipher.dispose();
        key.dispose();

        final result = await future;
        expect(result.whereType<LoginContent>(), hasLength(200));
      },
    );

    test('parse hatası isolate olsa da aynı türle fırlatılıyor', () async {
      final records = _loginRecords(cipher, 200);

      await expectLater(
        cipher.decryptAll<LoginContent>('login', records, _parseThrowing),
        throwsA(isA<FormatException>()),
      );
    });
  });
}
