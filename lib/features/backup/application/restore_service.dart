import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/crypto/vault_crypto.dart';
import 'package:keykey/core/crypto/vault_header.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/application/record_validation.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/data/vault_record_repository.dart';
import 'package:sodium/sodium_sumo.dart';

/// Açılmış bir yedek; [records] yalnızca çözülüp doğrulanmış kayıtları taşır.
///
/// Kasa anahtarı korumalı bellektedir; işi bitince [dispose] çağrılmalıdır.
final class OpenedBackup {
  new _({
    required this.header,
    required this._vaultKey,
    required this.createdAt,
    required this.records,
    required this.loginCount,
    required this.otpCount,
    this.cardCount = 0,
    this.noteCount = 0,
    this.skippedCount = 0,
    this.settingsUnreadable = false,
    this.sync,
  });

  /// Ekran testleri için; kayıt içermez.
  @visibleForTesting
  factory forTesting({
    required VaultHeader header,
    required SecureKey vaultKey,
    required DateTime createdAt,
    int loginCount = 0,
    int otpCount = 0,
    int cardCount = 0,
    int noteCount = 0,
    int skippedCount = 0,
  }) => OpenedBackup._(
    header: header,
    vaultKey: vaultKey,
    createdAt: createdAt,
    records: const [],
    loginCount: loginCount,
    otpCount: otpCount,
    cardCount: cardCount,
    noteCount: noteCount,
    skippedCount: skippedCount,
  );

  final VaultHeader header;
  final SecureKey _vaultKey;
  final DateTime createdAt;
  final List<StoredRecord> records;

  /// Çöp kutusundakiler dahil.
  final int loginCount;
  final int otpCount;
  final int cardCount;
  final int noteCount;

  /// Çözülemediği ya da biçimine uymadığı için [records] dışında kalan
  /// kullanıcı kayıtları (ayar kaydı sayılmaz).
  final int skippedCount;

  /// Yedekte ayar kaydı var ama okunamıyor. Yerine yazılan ayarlar
  /// [AppSettings.requireAuth] temellidir.
  final bool settingsUnreadable;

  /// Senkron dosyasıysa silme kayıtları ve yuva zamanları; yedekte `null`.
  final SyncInfo? sync;

  /// Yedekte kart ya da not var mı; özet metni buna göre seçilir.
  bool get hasCardsOrNotes => cardCount > 0 || noteCount > 0;

  bool _disposed = false;

  /// Kasa anahtarının bir kopyası; çağıran sahiplenir.
  SecureKey copyKey() {
    if (_disposed) throw const VaultLockedException();
    return _vaultKey.copy();
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _vaultKey.dispose();
  }
}

/// Yedeği açar, doğrular ve kasaya alır.
///
/// Kurallar güvenlik tasarımı belgesinin "Geri yükleme" bölümünde: önce her
/// kayıt çözülüp biçimi doğrulanır, sonra tek SQLite işleminde yazılır.
class RestoreService {
  new({required this._sodium, required this._store})
    : _codec = BackupCodec(_sodium),
      _crypto = VaultCrypto(_sodium);

  final SodiumSumo _sodium;
  final VaultStore _store;
  final BackupCodec _codec;
  final VaultCrypto _crypto;

  /// Yedek değilse veya yapısı bozuksa [InvalidBackupException].
  BackupFile parse(Uint8List bytes) => _codec.parse(bytes);

  /// Yanlış parolada [WrongSecretException], bozuk dosyada
  /// [CorruptedDataException] veya [InvalidBackupException]. Tek tek
  /// açılmayan kayıtlar atlanır ([OpenedBackup.skippedCount]); hiçbir kayıt
  /// açılmıyorsa aynı hatalar fırlatılır. Argon2id hata
  /// döndürürse (bellek ayrılamazsa) [KeyDerivationFailedException].
  Future<OpenedBackup> openWithPassword(
    BackupFile file,
    String password,
  ) async {
    final key = await _crypto.unlockWithPassword(file.header, password);
    return await _verify(file, key);
  }

  /// Geçersiz metinde [InvalidRecoveryKeyException], başka kasanın
  /// anahtarında [WrongSecretException].
  Future<OpenedBackup> openWithRecoveryKey(BackupFile file, String text) async {
    final key = _crypto.unlockWithRecoveryKey(file.header, text);
    return await _verify(file, key);
  }

  /// Kasayı yedekle değiştirir; kasa yoksa kurar.
  ///
  /// Son yedek zamanı yedeğin içinde değildir, çünkü dosya kaydedildikten
  /// sonra yazılır. Geri yüklenen kasa bu yedeğin kendisi olduğu için ayar
  /// kaydındaki zaman en az yedeğin alındığı an yapılır; yoksa hatırlatıcı
  /// "hiç yedek yok" derdi. Ayarları hiç değiştirilmemiş bir kasanın ayar
  /// kaydı yoktur; o zaman varsayılan ayarlarla yeni bir kayıt eklenir.
  ///
  /// [autoBackupFolder] bu cihazda seçili otomatik yedek klasörüdür. Klasörün
  /// izni cihaza bağlı olduğu için, verilirse yedekteki klasörün yerine geçer;
  /// `null` ise yedekteki değer kalır.
  ///
  /// [sync] bu telefonun senkron bilgisidir ve her zaman yedektekinin yerine
  /// geçer (`null` kapalı): yedek başka bir telefonda, başka bir klasörle
  /// alınmış olabilir. Kasa varken yedeğin kasa kimliği farklıysa senkron
  /// kapanır (klasör başka kasanın); aynıysa açık kalır ve [stampAt]
  /// verilmişse kayıtların `updatedAt` değeri o an yapılır, böylece yedekteki
  /// haller bütün telefonlarda en yeni olur.
  ///
  /// [syncInfo] yalnızca senkrondan kurulumda (yeni telefon) verilir: silme
  /// kayıtları ve yuva zamanları dosyadan yazılır, son yedek zamanı yazılmaz.
  /// Geri yükle'de senkron dosyası yedek gibidir; içindeki bilgi yok sayılır.
  Future<void> replace(
    OpenedBackup backup, {
    AutoBackupFolder? autoBackupFolder,
    SyncSettings? sync,
    SyncInfo? syncInfo,
    DateTime? stampAt,
  }) async {
    final info = syncInfo;
    if (info != null) _requireComplete(backup);
    final previous = await _store.readHeader();
    final sameVault =
        previous == null || listEquals(previous.vaultId, backup.header.vaultId);
    final keptSync = sameVault ? sync : null;
    final stamp = keptSync == null ? null : stampAt;
    final cipher = _cipherFor(backup);
    final List<StoredRecord> records;
    try {
      final settingsId = SettingsRepository.recordId;
      records = [
        for (final record in backup.records)
          if (record.type == SettingsRepository.recordType)
            _withDeviceSettings(
              record,
              cipher,
              backup.createdAt,
              autoBackupFolder,
              keptSync,
            )
          else if (stamp == null)
            record
          else
            StoredRecord(
              id: record.id,
              type: record.type,
              blob: record.blob,
              createdAt: record.createdAt,
              updatedAt: stamp,
            ),
        if (!backup.records.any((record) => listEquals(record.id, settingsId)))
          _settingsRecord(
            cipher,
            _fallbackSettings(unreadable: backup.settingsUnreadable)
                .copyWith(lastBackupAt: info == null ? backup.createdAt : null)
                .withAutoBackupFolder(autoBackupFolder)
                .withSync(keptSync),
            id: settingsId,
            createdAt: backup.createdAt,
            updatedAt: backup.createdAt,
          ),
      ];
    } finally {
      cipher.dispose();
    }
    await _store.replaceVault(
      backup.header,
      records,
      // Aynı kasada senkron açık kalıyorsa senkronun açıldığı an da kalır;
      // yoksa sunucunun geri koyduğu eski bir dur notu bu cihazı durdurup
      // kasasını sildirebilirdi (resources/docs/senkron-durdurma.md).
      keepDeviceSecrets: keptSync != null && previous != null
          ? const {SyncMarks.enabledName}
          : const {},
      tombstones: info?.deleted ?? const [],
      times: HeaderTimes(
        passwordChangedAt: info?.passwordChangedAt,
        recoveryChangedAt: info?.recoveryChangedAt,
      ),
    );
  }

  StoredRecord _withDeviceSettings(
    StoredRecord record,
    RecordCipher cipher,
    DateTime createdAt,
    AutoBackupFolder? autoBackupFolder,
    SyncSettings? sync,
  ) {
    final plain = cipher.decrypt(
      recordId: record.id,
      type: record.type,
      blob: record.blob,
    );
    final AppSettings? settings;
    try {
      settings = AppSettings.tryParse(plain);
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
    // Ayar kaydı açılırken doğrulandı; yine de okunamazsa olduğu gibi kalır.
    if (settings == null) return record;
    final last = settings.lastBackupAt;
    final keepTime = last != null && !last.isBefore(createdAt);
    final keepFolder =
        autoBackupFolder == null ||
        autoBackupFolder.uri == settings.autoBackupFolder?.uri;
    final keepSync = _sameSync(settings.sync, sync);
    if (keepTime && keepFolder && keepSync) return record;
    var patched = keepTime
        ? settings
        : settings.copyWith(lastBackupAt: createdAt);
    if (!keepFolder) patched = patched.withAutoBackupFolder(autoBackupFolder);
    if (!keepSync) patched = patched.withSync(sync);
    return _settingsRecord(
      cipher,
      patched,
      id: record.id,
      createdAt: record.createdAt,
      updatedAt: record.updatedAt,
    );
  }

  static bool _sameSync(SyncSettings? a, SyncSettings? b) =>
      (a == null && b == null) ||
      (a != null &&
          b != null &&
          jsonEncode(a.toJson()) == jsonEncode(b.toJson()));

  StoredRecord _settingsRecord(
    RecordCipher cipher,
    AppSettings settings, {
    required Uint8List id,
    required DateTime createdAt,
    required DateTime updatedAt,
  }) {
    final plain = settings.toJsonBytes();
    try {
      return StoredRecord(
        id: id,
        type: SettingsRepository.recordType,
        blob: cipher.encrypt(
          recordId: id,
          type: SettingsRepository.recordType,
          plainText: plain,
        ),
        createdAt: createdAt,
        updatedAt: updatedAt,
      );
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  /// Yedeğin parola ve 2FA kayıtlarını açık kasaya ekler. Ayar kaydı alınmaz.
  ///
  /// Kayıtlar açık kasanın anahtarıyla yeniden şifrelenir, kimlikleri korunur.
  /// Senkron açıksa çağıran [stampAt] olarak şimdiyi verir; kurallar
  /// [VaultStore.mergeRecords]'ta.
  Future<MergeCounts> merge(
    OpenedBackup backup,
    VaultSession session, {
    DateTime? stampAt,
  }) async {
    final source = _cipherFor(backup);
    final records = <StoredRecord>[];
    try {
      for (final record in backup.records) {
        if (record.type == SettingsRepository.recordType) continue;
        final plain = source.decrypt(
          recordId: record.id,
          type: record.type,
          blob: record.blob,
        );
        try {
          records.add(
            StoredRecord(
              id: record.id,
              type: record.type,
              blob: session.records.encrypt(
                recordId: record.id,
                type: record.type,
                plainText: plain,
              ),
              createdAt: record.createdAt,
              updatedAt: record.updatedAt,
            ),
          );
        } finally {
          plain.fillRange(0, plain.length, 0);
        }
      }
    } finally {
      source.dispose();
    }
    return await _store.mergeRecords(records, stampAt: stampAt);
  }

  /// Bu telefonun kasasını [remote] senkron dosyasının kasasına katar.
  ///
  /// Bu telefonun kayıtları [current]'ın anahtarıyla çözülür, dosyanın
  /// anahtarıyla şifrelenir ve dosyanın kayıtlarına birleştirilir: aynı
  /// kimlikte yeni olan kalır (türü farklıysa dosyanınki); dosyanın silme
  /// kaydı kayıttan yeniyse ya da aynı andaysa kayıt gelmez, değilse silme
  /// kaydı düşer. Ayar kaydı bu telefonunkidir, [sync] eklenir. Tek işlemde
  /// yazılır: kasa dosyanın üst bilgisi, silme kayıtları ve yuva
  /// zamanlarıyla değişir; parmak izi yuvası ve bu telefonun eski silme
  /// kayıtları gider. Bir kayıt açılmazsa hiçbir şey yazılmaz.
  Future<void> join(
    OpenedBackup remote,
    VaultSession current,
    SyncSettings sync,
  ) async {
    _requireComplete(remote);
    final info = remote.sync;
    const settingsType = SettingsRepository.recordType;
    final byId = <String, StoredRecord>{
      for (final record in remote.records)
        if (record.type != settingsType) base64.encode(record.id): record,
    };
    final tombstones = <String, StoredTombstone>{
      for (final tombstone in info?.deleted ?? const <StoredTombstone>[])
        base64.encode(tombstone.id): tombstone,
    };
    final local = await _store.allRecords();
    final target = _cipherFor(remote);
    final List<StoredRecord> records;
    try {
      StoredRecord? settingsRecord;
      AppSettings? settings;
      for (final record in local) {
        final plain = current.records.decrypt(
          recordId: record.id,
          type: record.type,
          blob: record.blob,
        );
        try {
          if (record.type == settingsType) {
            settingsRecord = record;
            settings = AppSettings.tryParse(plain);
            continue;
          }
          final key = base64.encode(record.id);
          final existing = byId[key];
          if (existing != null &&
              (existing.type != record.type ||
                  !record.updatedAt.isAfter(existing.updatedAt))) {
            continue;
          }
          final tombstone = tombstones[key];
          if (tombstone != null &&
              !tombstone.deletedAt.isBefore(record.updatedAt)) {
            continue;
          }
          tombstones.remove(key);
          byId[key] = StoredRecord(
            id: record.id,
            type: record.type,
            blob: target.encrypt(
              recordId: record.id,
              type: record.type,
              plainText: plain,
            ),
            createdAt: record.createdAt,
            updatedAt: record.updatedAt,
          );
        } finally {
          plain.fillRange(0, plain.length, 0);
        }
      }
      records = [
        ...byId.values,
        _settingsRecord(
          target,
          // Eski kasanın yedek zamanı taşınmaz: klasördeki yedekler o kasanın.
          (settings ??
                  _fallbackSettings(
                    unreadable:
                        settingsRecord != null || remote.settingsUnreadable,
                  ))
              .withSync(sync)
              .withoutBackupHistory(),
          id: SettingsRepository.recordId,
          createdAt: settingsRecord?.createdAt ?? remote.createdAt,
          updatedAt: settingsRecord?.updatedAt ?? remote.createdAt,
        ),
      ];
    } finally {
      target.dispose();
    }
    await _store.replaceVault(
      remote.header,
      records,
      tombstones: tombstones.values.toList(),
      times: HeaderTimes(
        passwordChangedAt: info?.passwordChangedAt,
        recoveryChangedAt: info?.recoveryChangedAt,
      ),
    );
  }

  /// Ayar kaydı alınamayınca yazılacak ayarlar. Kayıt hiç yoksa varsayılan;
  /// var ama okunamıyorsa ek onay açık, kod kopyalama kapalı (güvenlik
  /// tasarımı, "Ayar kaydı").
  static AppSettings _fallbackSettings({required bool unreadable}) =>
      unreadable ? AppSettings.requireAuth : AppSettings.defaults;

  /// Senkrondan kurulum ve katılma eksik dosyayla yapılmaz: atlanan kayıt
  /// öteki cihazın dosyasında durur ve o dosya sonraki eşitlemede bütünüyle
  /// "okunamadı" diye düşer.
  static void _requireComplete(OpenedBackup backup) {
    if (backup.skippedCount > 0) {
      throw const InvalidBackupException('Okunamayan kayıt var.');
    }
  }

  RecordCipher _cipherFor(OpenedBackup backup) {
    final key = backup.copyKey();
    final cipher = RecordCipher(_sodium, key, backup.header.vaultId);
    // RecordCipher alt anahtarları türetip kendi tutar, ana anahtar gerekmez.
    key.dispose();
    return cipher;
  }

  /// İçeriği çözer ve her kaydı biçimine göre doğrular. Dosyanın bütünlüğünü
  /// secretstream denetler; tek tek açılmayan ya da biçime uymayan kayıt
  /// atlanır. Atlama varken kullanıcının hiçbir kaydı gelmiyorsa yedek bozuk
  /// sayılır.
  Future<OpenedBackup> _verify(BackupFile file, SecureKey key) async {
    try {
      final contents = await _codec.open(file, key);
      final cipher = RecordCipher(_sodium, key, file.header.vaultId);
      var logins = 0;
      var otps = 0;
      var cards = 0;
      var notes = 0;
      var skipped = 0;
      var settingsUnreadable = false;
      final settingsId = SettingsRepository.recordId;
      CryptoException? failure;
      final records = <StoredRecord>[];
      try {
        for (final record in contents.records) {
          try {
            final plain = cipher.decrypt(
              recordId: record.id,
              type: record.type,
              blob: record.blob,
            );
            try {
              validateRecordContent(record.type, plain);
            } finally {
              plain.fillRange(0, plain.length, 0);
            }
          } on CryptoException catch (error) {
            failure ??= error;
            // Yalnızca `type` sütunu bozulmuş ayar satırı kimliğinden
            // tanınır; yoksa yerine ek onayı kapalı varsayılanlar yazılırdı.
            final isType = record.type == SettingsRepository.recordType;
            final isId = listEquals(record.id, settingsId);
            if (isType || isId) settingsUnreadable = true;
            // Ayar kaydı kullanıcı kaydı sayılmaz. Senkron dosyası ayar kaydı
            // taşımaz; oradaki böyle bir satır atlanan kayıttır ve kurulumla
            // katılmayı durdurur.
            if (!isType && (!isId || contents.sync != null)) skipped++;
            continue;
          }
          records.add(record);
          switch (record.type) {
            case LoginRepository.recordType:
              logins++;
            case RecordCipher.otpType:
              otps++;
            case VaultRecordRepository.cardType:
              cards++;
            case VaultRecordRepository.noteType:
              notes++;
          }
        }
      } finally {
        cipher.dispose();
      }
      if (failure != null && logins + otps + cards + notes == 0) throw failure;
      return OpenedBackup._(
        header: file.header,
        vaultKey: key,
        createdAt: contents.createdAt,
        records: records,
        loginCount: logins,
        otpCount: otps,
        cardCount: cards,
        noteCount: notes,
        skippedCount: skipped,
        settingsUnreadable: settingsUnreadable,
        sync: contents.sync,
      );
    } on Object {
      key.dispose();
      rethrow;
    }
  }
}

/// `main` doldurur, testler kendi servisini verir.
final restoreServiceProvider = Provider<RestoreService>(
  (ref) => throw UnimplementedError('Geri yükleme servisi sağlanmadı.'),
);
