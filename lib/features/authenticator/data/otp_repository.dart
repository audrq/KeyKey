import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/data/otp_content.dart';
import 'package:sodium/sodium_sumo.dart';

/// Çözülmüş bir 2FA kaydı. Yalnızca kasa açıkken bellekte durur.
final class OtpItem {
  const new({
    required this.id,
    required this.content,
    required this.createdAt,
    required this.updatedAt,
  });

  final Uint8List id;
  final OtpContent content;
  final DateTime createdAt;
  final DateTime updatedAt;
}

/// Kayıtları yükleme sonucu.
final class LoadedOtps {
  const new({required this.items, required this.unreadableCount});

  final List<OtpItem> items;

  /// Açılamayan kayıt sayısı. Bunlara dokunulmaz, kullanıcıya bildirilir.
  final int unreadableCount;
}

/// 2FA kayıtlarını 2FA alt anahtarıyla şifreleyip saklar ve çözer.
///
/// Kasa kilitlenince [VaultSession] kullanılamaz hale gelir, bu yüzden her
/// işlem anahtarlara o anda ulaşır.
class OtpRepository {
  new({
    required this._store,
    required this._session,
    required this._sodium,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String recordType = RecordCipher.otpType;

  /// Çöp kutusundaki kaydın kalıcı silinmeden önce bekleyeceği süre.
  static const trashRetention = Duration(days: 30);

  final VaultStore _store;
  final VaultSession _session;
  final SodiumSumo _sodium;
  final DateTime Function() _clock;

  /// Bütün 2FA kayıtlarını çözer. Açılamayan kayıt listeyi düşürmez.
  Future<LoadedOtps> loadAll() async {
    final stored = await _store.recordsOfType(recordType);
    final cipher = _session.records;
    final records = [
      for (final record in stored) (id: record.id, blob: record.blob),
    ];
    final contents = await cipher.decryptAll<OtpContent>(
      recordType,
      records,
      _parseOtpContent,
    );
    // İş sürerken kasa kilitlendiyse çözülen kayıtları döndürme.
    final _ = _session.records;
    final items = <OtpItem>[];
    var unreadable = 0;
    for (final (index, content) in contents.indexed) {
      if (content == null) {
        unreadable++;
        continue;
      }
      final record = stored[index];
      items.add(
        OtpItem(
          id: record.id,
          content: content,
          createdAt: record.createdAt,
          updatedAt: record.updatedAt,
        ),
      );
    }
    return LoadedOtps(items: items, unreadableCount: unreadable);
  }

  Future<OtpItem> add(OtpContent content) async {
    final now = _clock();
    final item = OtpItem(
      id: _sodium.randombytes.buf(RecordCipher.recordIdLength),
      content: content,
      createdAt: now,
      updatedAt: now,
    );
    await _write(item);
    return item;
  }

  /// İçeriği kaydın veritabanındaki en son haline tek işlem içinde uygular ve
  /// yazar. [item] düzenlemenin dayandığı kopyadır; senkron bu arada başka
  /// cihazın değişikliğini yazdıysa dokunulmayan alanlar ve HOTP sayacı son
  /// halden korunur. Satır yoksa ya da açılamıyorsa [item] kullanılır.
  Future<OtpItem> update(OtpItem item, OtpContent content) => changeLatest(
    item,
    (latest) => _sameContent(item.content, latest)
        ? content
        : content.rebase(original: item.content, latest: latest),
  );

  /// [change]'i kaydın veritabanındaki en son haline uygular ve yazar.
  /// [item] bellekteki kopyadır; senkron bu arada başka cihazın düzenlemesini
  /// yazdıysa değişiklik onun üstüne gelir, eski kopya yeni içeriği ezmez.
  /// Satır yoksa ya da açılamıyorsa [item] kullanılır.
  Future<OtpItem> changeLatest(
    OtpItem item,
    OtpContent Function(OtpContent) change,
  ) async {
    return await _store.transaction(() async {
      final stored = await _store.getRecord(item.id);
      final base = switch (stored) {
        final stored? => _decrypt(_session.records, stored) ?? item,
        null => item,
      };
      final updated = OtpItem(
        id: base.id,
        content: change(base.content),
        createdAt: base.createdAt,
        updatedAt: _clock(),
      );
      await _write(updated);
      return updated;
    });
  }

  static bool _sameContent(OtpContent a, OtpContent b) {
    if (identical(a, b)) return true;
    final aBytes = a.toJsonBytes();
    final bBytes = b.toJsonBytes();
    try {
      return listEquals(aBytes, bBytes);
    } finally {
      aBytes.fillRange(0, aBytes.length, 0);
      bBytes.fillRange(0, bBytes.length, 0);
    }
  }

  Future<void> deletePermanently(OtpItem item) =>
      _store.deleteRecord(item.id, deletedAt: _clock());

  /// Süresi dolmuş çöp kutusu kayıtlarını siler, kalanları döndürür.
  Future<List<OtpItem>> purgeExpiredTrash(List<OtpItem> items) async {
    final now = _clock();
    final kept = <OtpItem>[];
    for (final item in items) {
      final trashedAt = item.content.trashedAt;
      if (trashedAt != null && now.difference(trashedAt) >= trashRetention) {
        // Silme kaydı çöpe atılan sürümün zamanını taşır, şimdiyi değil:
        // uzun süre eşitlenmemiş bir telefonun süresi dolan çöpü, başka
        // telefonda sonradan çöpten çıkarılan ya da değişen kaydı silmesin.
        await _store.deleteRecord(item.id, deletedAt: item.updatedAt);
      } else {
        kept.add(item);
      }
    }
    return kept;
  }

  Future<void> _write(OtpItem item) async {
    final plain = item.content.toJsonBytes();
    try {
      final blob = _session.records.encrypt(
        recordId: item.id,
        type: recordType,
        plainText: plain,
      );
      await _store.putRecord(
        StoredRecord(
          id: item.id,
          type: recordType,
          blob: blob,
          createdAt: item.createdAt,
          updatedAt: item.updatedAt,
        ),
      );
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  static OtpItem? _decrypt(RecordCipher cipher, StoredRecord record) {
    final Uint8List plain;
    try {
      plain = cipher.decrypt(
        recordId: record.id,
        type: record.type,
        blob: record.blob,
      );
    } on CorruptedDataException {
      return null;
    }
    try {
      return OtpItem(
        id: record.id,
        content: OtpContent.fromJsonBytes(plain),
        createdAt: record.createdAt,
        updatedAt: record.updatedAt,
      );
    } on InvalidOtpContentException {
      return null;
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
}

OtpContent? _parseOtpContent(int _, Uint8List plain) {
  try {
    return OtpContent.fromJsonBytes(plain);
  } on InvalidOtpContentException {
    return null;
  }
}
