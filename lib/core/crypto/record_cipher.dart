import 'dart:async';
import 'dart:typed_data';

import 'package:keykey/core/crypto/associated_data.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:sodium/sodium_sumo.dart';

/// Kayıtları kasa anahtarından türetilen alt anahtarlarla şifreler.
///
/// Şifreli veri kasa kimliğine, kayıt kimliğine ve türe bağlıdır, yani başka
/// bir kaydın yerine konamaz. Alt anahtarlar korumalı bellekte tutulur, işi
/// bitince [dispose] çağrılmalıdır.
final class RecordCipher {
  factory(SodiumSumo sodium, SecureKey vaultKey, Uint8List vaultId) {
    SecureKey derive(String context) => sodium.crypto.kdfHkdfSha256.expand(
      masterKey: vaultKey,
      context: context,
      outLen: _keyLength,
    );
    return RecordCipher._(
      sodium,
      vaultId,
      derive(recordsContext),
      derive(otpContext),
    );
  }

  new _(this._sodium, this._vaultId, this._recordsKey, this._otpKey);

  static const recordIdLength = 16;
  static const otpType = 'otp';
  static const recordsContext = 'keykey/v1/records';
  static const otpContext = 'keykey/v1/otp';
  static const blockSize = 256;
  static const formatVersion = 1;

  static const _keyLength = 32;
  static const _label = 'keykey/v1/record';

  /// Bu sayının altındaki listelerde toplu çözme bu isolate'te yapılır.
  static const isolateThreshold = 200;

  final SodiumSumo _sodium;
  final Uint8List _vaultId;
  final SecureKey _recordsKey;
  final SecureKey _otpKey;

  Aead get _aead => _sodium.crypto.aeadXChaCha20Poly1305IETF;

  Uint8List encrypt({
    required Uint8List recordId,
    required String type,
    required Uint8List plainText,
  }) {
    final padded = _sodium.pad(plainText, blockSize);
    try {
      final nonce = _sodium.randombytes.buf(_aead.nonceBytes);
      final cipherText = _aead.encrypt(
        message: padded,
        nonce: nonce,
        key: _keyFor(type),
        additionalData: _associatedData(recordId, type),
      );
      return Uint8List(1 + nonce.length + cipherText.length)
        ..[0] = formatVersion
        ..setAll(1, nonce)
        ..setAll(1 + nonce.length, cipherText);
    } finally {
      padded.fillRange(0, padded.length, 0);
    }
  }

  /// Veri bozulmuş, değiştirilmiş veya başka bir bağlama aitse
  /// [CorruptedDataException] fırlatır.
  Uint8List decrypt({
    required Uint8List recordId,
    required String type,
    required Uint8List blob,
  }) => _decryptRecord(
    sodium: _sodium,
    key: _keyFor(type),
    vaultId: _vaultId,
    recordId: recordId,
    type: type,
    blob: blob,
  );

  /// Kayıtların hepsini çözer; bozulmuş ya da [parse] işlevinin `null`
  /// döndürdüğü kayıtlar sonuçta `null` olur, başka hatalar fırlatılır.
  ///
  /// Liste [isolateThreshold] sayısına ulaşırsa iş ayrı bir isolate'e taşınır.
  /// [parse] orada çalıştığı için üst düzey/statik bir işlev olmalı ya da
  /// yalnızca taşınabilir düz veri yakalamalıdır.
  Future<List<T?>> decryptAll<T>(
    String type,
    List<({Uint8List id, Uint8List blob})> records,
    T? Function(int index, Uint8List plain) parse,
  ) async {
    final sodium = _sodium;
    final vaultId = _vaultId;
    if (records.length < isolateThreshold) {
      return _decryptAllWithKey(
        sodium: sodium,
        key: _keyFor(type),
        vaultId: vaultId,
        type: type,
        records: records,
        parse: parse,
      );
    }
    // Anahtarın kopyası runIsolated çağrılırken, ilk await'ten önce alınır:
    // kasa bu arada kilitlenip anahtarı serbest bıraksa da iş sürer. Sodium
    // isolate'teki kopyayı iş bitince kendisi dispose eder.
    return await sodium.runIsolated(
      (secureKeys, _) => _decryptAllWithKey(
        sodium: sodium,
        key: secureKeys.single,
        vaultId: vaultId,
        type: type,
        records: records,
        parse: parse,
      ),
      secureKeys: [_keyFor(type)],
    );
  }

  void dispose() {
    _recordsKey.dispose();
    _otpKey.dispose();
  }

  SecureKey _keyFor(String type) => type == otpType ? _otpKey : _recordsKey;

  Uint8List _associatedData(Uint8List recordId, String type) =>
      _buildAssociatedData(_vaultId, recordId, type);
}

Uint8List _decryptRecord({
  required SodiumSumo sodium,
  required SecureKey key,
  required Uint8List vaultId,
  required Uint8List recordId,
  required String type,
  required Uint8List blob,
}) {
  final aead = sodium.crypto.aeadXChaCha20Poly1305IETF;
  final nonceEnd = 1 + aead.nonceBytes;
  if (blob.length < nonceEnd + aead.aBytes ||
      blob[0] != RecordCipher.formatVersion) {
    throw const CorruptedDataException();
  }
  final Uint8List padded;
  try {
    padded = aead.decrypt(
      cipherText: Uint8List.sublistView(blob, nonceEnd),
      nonce: Uint8List.sublistView(blob, 1, nonceEnd),
      key: key,
      additionalData: _buildAssociatedData(vaultId, recordId, type),
    );
  } on SodiumException {
    throw const CorruptedDataException();
  }
  try {
    return Uint8List.fromList(sodium.unpad(padded, RecordCipher.blockSize));
  } on SodiumException {
    throw const CorruptedDataException();
  } finally {
    padded.fillRange(0, padded.length, 0);
  }
}

Uint8List _buildAssociatedData(
  Uint8List vaultId,
  Uint8List recordId,
  String type,
) {
  if (recordId.length != RecordCipher.recordIdLength) {
    throw ArgumentError.value(recordId.length, 'recordId', 'Geçersiz uzunluk');
  }
  if (type.isEmpty) {
    throw ArgumentError.value(type, 'type', 'Boş olamaz');
  }
  return buildAssociatedData([RecordCipher._label, vaultId, recordId, type]);
}

List<T?> _decryptAllWithKey<T>({
  required SodiumSumo sodium,
  required SecureKey key,
  required Uint8List vaultId,
  required String type,
  required List<({Uint8List id, Uint8List blob})> records,
  required T? Function(int index, Uint8List plain) parse,
}) {
  final result = <T?>[];
  for (var index = 0; index < records.length; index++) {
    final record = records[index];
    final Uint8List plain;
    try {
      plain = _decryptRecord(
        sodium: sodium,
        key: key,
        vaultId: vaultId,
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
