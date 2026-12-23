import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:sodium/sodium_sumo.dart';

/// Kasanın yedeğini üretir.
///
/// Yedeğe yalnızca kayıtlar girer; parmak izi yuvası ve hatalı deneme sayacı
/// ayrı tablolardadır ve bu cihaza aittir.
class BackupService {
  new({required SodiumSumo sodium, required this._store})
    : _codec = BackupCodec(sodium);

  /// Önerilen dosya adı: `keykey-yedek-2026-11-07.keykey`. [prefix]
  /// arayüz dilinden gelir (`keykey-backup`).
  static String fileNameFor(DateTime time, {String prefix = 'keykey-yedek'}) {
    String two(int value) => value.toString().padLeft(2, '0');
    final local = time.toLocal();
    return '$prefix-${local.year}-${two(local.month)}-'
        '${two(local.day)}.keykey';
  }

  /// Seçicide gösterilen tür. `.keykey` için kayıtlı bir MIME türü yok.
  static const mimeType = 'application/octet-stream';

  final VaultStore _store;
  final BackupCodec _codec;

  /// Parola, 2FA, kart ve not kayıtlarının en son değiştiği ya da silindiği
  /// an; hiç kayıt ve silme yoksa `null`.
  /// Ayar kaydı sayılmaz, çünkü yedek zamanı da orada yazılıyor.
  Future<DateTime?> latestChange() async {
    final updated = await _store.latestUpdate(const {
      'login',
      'otp',
      'card',
      'note',
    });
    // Silme en büyük güncelleme anını artırmaz; silme kayıtları da sayılır.
    final deleted = await _store.latestDeletion();
    if (updated == null || deleted == null) return updated ?? deleted;
    return deleted.isAfter(updated) ? deleted : updated;
  }

  /// Zorunlu otomatik yedeğin (ana parola ya da kurtarma anahtarı değişti,
  /// senkron ya da geri yükleme birleşti) henüz yazılamadığının işareti. Cihaz
  /// sırları tablosunda durur ama sır taşımaz; kasa kilitliyken de yazılabilir.
  /// Yedeğe ve senkrona girmez, kasa değiştirilince silinir.
  static const pendingName = 'yedek-bekliyor';

  Future<bool> isPending() async =>
      await _store.readDeviceSecret(pendingName) != null;

  Future<void> setPending({required bool pending}) => pending
      ? _store.writeDeviceSecret(pendingName, Uint8List.fromList(const [1]))
      : _store.deleteDeviceSecret(pendingName);

  /// Açık kasanın yedeğini üretir. Kasa kilitlenirse `VaultLockedException`.
  Future<Uint8List> create(VaultSession session, DateTime now) async {
    final records = await _store.allRecords();
    final bytes = await _codec.encode(
      header: session.header,
      vaultKey: session.vaultKey,
      records: records,
      createdAt: now,
    );
    // İş sürerken kasa kilitlendiyse yedeği döndürme.
    final _ = session.vaultKey;
    return bytes;
  }
}

/// `main` doldurur, testler kendi servisini verir.
final backupServiceProvider = Provider<BackupService>(
  (ref) => throw UnimplementedError('Yedek servisi sağlanmadı.'),
);

/// Yedek zamanları için saat. Testler sabit bir saat verir.
final backupClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);
