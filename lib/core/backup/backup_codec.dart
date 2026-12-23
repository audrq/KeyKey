import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:keykey/core/crypto/associated_data.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/vault_header.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:sodium/sodium_sumo.dart';

/// Senkron dosyasının şifreli katmandaki bilgileri (içerik sürümü 4).
/// Tasarım: `resources/docs/senkron.md`.
final class SyncInfo {
  const new({
    required this.device,
    this.deviceName,
    this.passwordChangedAt,
    this.recoveryChangedAt,
    this.deleted = const [],
  });

  /// Dosyayı yazan kurulumun altı küçük onaltılık karakterlik kimliği.
  final String device;

  /// Telefonun modeli; yalnızca cihaz listesinde gösterilir.
  final String? deviceName;

  /// Yazan telefonun bildiği yuva zamanları.
  final DateTime? passwordChangedAt;
  final DateTime? recoveryChangedAt;

  /// Silme kayıtları.
  final List<StoredTombstone> deleted;

  static final devicePattern = RegExp(r'^[0-9a-f]{6}$');
  static const maxDeviceNameLength = 64;
}

/// Açılmış bir yedeğin içeriği.
///
/// Kayıtlar hâlâ kayıt biçiminde şifrelidir; yedeğin kasa anahtarıyla
/// çözülürler.
final class BackupContents {
  const new({
    required this.createdAt,
    required this.records,
    this.version = BackupCodec.legacyPayloadVersion,
    this.sync,
  });

  final DateTime createdAt;
  final List<StoredRecord> records;

  /// İçerik sürümü: yalnızca eski türler varsa 1, kart ya da not varsa 2.
  final int version;

  /// Senkron dosyasıysa bilgileri; yedekte `null`.
  final SyncInfo? sync;
}

/// Yapısı denetlenmiş ama henüz açılmamış bir yedek dosyası.
///
/// Üst bilgi kasanın üst bilgisidir; yuvalarından biri açılınca elde edilen
/// kasa anahtarıyla [BackupCodec.open] içeriği çözer.
final class BackupFile {
  const new _(this.header, this._prefix, this._streamHeader, this._chunks);

  final VaultHeader header;

  /// Dosyanın başından üst bilginin sonuna kadarki baytlar. Her parçanın ek
  /// doğrulama verisine girer.
  final Uint8List _prefix;
  final Uint8List _streamHeader;
  final List<Uint8List> _chunks;
}

/// `.keykey` yedek biçimini yazar ve okur.
///
/// Biçim güvenlik tasarımı belgesinin "Yedek biçimi" bölümündedir. Bu sınıf
/// kayıtların içini bilmez, onları veritabanındaki şifreli halleriyle taşır.
final class BackupCodec {
  const new(
    this._sodium, {
    this._isolateRecordThreshold = defaultIsolateRecordThreshold,
    this._isolateChunkThreshold = defaultIsolateChunkThreshold,
  });

  static const magic = 'KEYKEYBK';
  static const formatVersion = 1;

  /// Yedeğin yazılan içerik sürümü; okunabilen en yüksek sürüm de budur.
  /// Sürüm 2 kart ve notu, sürüm 3 ayar kaydının sürüm 6'sını ve Steam
  /// hesaplarını, sürüm 4 ayar kaydının sürüm 7'sini ve senkron dosyasının
  /// `sync` nesnesini, sürüm 5 ayar kaydının sürüm 8'ini, sürüm 6 parola
  /// kaydının sürüm 3'ünü (passkey), sürüm 7 ayar kaydının sürüm 9'unu (Drive
  /// senkronu), sürüm 8 parola kaydının sürüm 4'ünü (uygulama simgesi)
  /// getirdi. Kayıtlar şifreli olduğundan içleri burada görünmez;
  /// her yedek bu sürümle yazılır ve eski uygulamalar onu "daha yeni" diye
  /// reddeder.
  static const backupPayloadVersion = 8;

  /// Senkron dosyasının yazılan içerik sürümü. Senkron dosyası ayar kaydı
  /// taşımadığı için ayar kaydının sürümüyle artmaz; böylece güncelleme
  /// yayılırken eski telefonlar yeni telefonların dosyasını okumaya devam eder.
  /// Kayıt içeriğinin sürümü artınca artar: sürüm 6 passkey'i, sürüm 7 parola
  /// kaydının sürüm 4'ünü (uygulama simgesi) getirdi. Eski uygulama dosyanın
  /// tamamını "okunamadı" saymak yerine "KeyKey'i güncelle" der.
  static const syncPayloadVersion = 7;

  /// `sync` nesnesinin taşınabildiği ilk içerik sürümü. 1.8.0-1.10.x
  /// telefonların sürüm 4 senkron dosyaları okunmaya devam eder.
  static const _firstSyncPayloadVersion = 4;

  /// Ayar kaydının türü; senkron dosyasına girmez.
  static const _settingsType = 'settings';

  /// Kart ve not öncesi içerik sürümü; yalnızca [legacyRecordTypes] taşır.
  /// Eski yedekler okunmaya devam eder.
  static const legacyPayloadVersion = 1;
  static const backupContext = 'keykey/v1/backup';

  static const int maxFileSize = 64 * 1024 * 1024;
  static const maxHeaderLength = 4096;
  static const maxRecords = 100000;
  static const int chunkSize = 64 * 1024;

  /// İçerik sürümü 1'deki kayıt türleri: parola, 2FA ve ayar.
  static const Set<String> legacyRecordTypes = {'login', 'otp', 'settings'};

  /// Yedeğe girebilen kayıt türleri; sürüm 2 ve sonrası kart ve notu da
  /// taşır.
  static const Set<String> recordTypes = {...legacyRecordTypes, 'card', 'note'};

  static const _keyLength = 32;
  static const _recordIdLength = 16;
  static const _lengthBytes = 4;

  /// Bu sayıdan az kayıtlı yedekler bu isolate'te kodlanır.
  static const defaultIsolateRecordThreshold = 200;

  /// Tek parçalık yedekler bu isolate'te açılır; kayıt sayısı şifre
  /// açılmadan bilinmediği için içerik boyunun aynası olan parçalara
  /// bakılır.
  static const defaultIsolateChunkThreshold = 2;

  final SodiumSumo _sodium;
  final int _isolateRecordThreshold;
  final int _isolateChunkThreshold;

  SecretStream get _stream => _secretStream(_sodium);

  static SecretStream _secretStream(SodiumSumo sodium) =>
      sodium.crypto.secretStream;

  /// Kasanın yedeğini üretir. [sync] verilirse senkron dosyasıdır: ayar
  /// kaydı taşıyamaz, silme kayıtları kayıtlarla birlikte sınıra sayılır.
  Future<Uint8List> encode({
    required VaultHeader header,
    required SecureKey vaultKey,
    required List<StoredRecord> records,
    required DateTime createdAt,
    SyncInfo? sync,
  }) async {
    final sodium = _sodium;
    // Yedek alt anahtarı ilk await'ten önce türetilir; isolate'e yalnızca bu
    // alt anahtarın kopyası gider. Kasa bu arada kilitlense de iş sürer.
    final key = _deriveKey(sodium, vaultKey);
    try {
      final count = records.length + (sync?.deleted.length ?? 0);
      if (count < _isolateRecordThreshold) {
        return await _encodeAll(
          sodium: sodium,
          key: key,
          header: header,
          records: records,
          createdAt: createdAt,
          sync: sync,
        );
      }
      return await sodium.runIsolated(
        (secureKeys, _) => _encodeAll(
          sodium: sodium,
          key: secureKeys.single,
          header: header,
          records: records,
          createdAt: createdAt,
          sync: sync,
        ),
        secureKeys: [key],
      );
    } finally {
      key.dispose();
    }
  }

  static Future<Uint8List> _encodeAll({
    required SodiumSumo sodium,
    required SecureKey key,
    required VaultHeader header,
    required List<StoredRecord> records,
    required DateTime createdAt,
    SyncInfo? sync,
  }) async {
    final count = records.length + (sync?.deleted.length ?? 0);
    if (count > maxRecords) {
      throw ArgumentError.value(count, 'records', 'Çok fazla kayıt');
    }
    final headerBytes = utf8.encode(header.toJsonString());
    if (headerBytes.length > maxHeaderLength) {
      throw ArgumentError.value(headerBytes.length, 'header', 'Çok uzun');
    }
    final prefix = BytesBuilder(copy: false)
      ..add(ascii.encode(magic))
      ..addByte(formatVersion)
      ..add(_uint32(headerBytes.length))
      ..add(headerBytes);
    final prefixBytes = prefix.takeBytes();

    final payload = utf8.encode(_payloadJson(records, createdAt, sync));
    try {
      final stream = _secretStream(sodium);
      // Boyut şifrelemeden önce kesin olarak bilinir: her parça uzunluk
      // alanı ve doğrulama etiketiyle büyür.
      final chunks = (payload.length + chunkSize - 1) ~/ chunkSize;
      final size =
          prefixBytes.length +
          stream.headerBytes +
          payload.length +
          chunks * (_lengthBytes + stream.aBytes);
      if (size > maxFileSize) throw const BackupTooLargeException();
      final ad = _associatedData(prefixBytes);
      final messages = <SecretStreamPlainMessage>[];
      for (var start = 0; start < payload.length; start += chunkSize) {
        final end = start + chunkSize < payload.length
            ? start + chunkSize
            : payload.length;
        messages.add(
          SecretStreamPlainMessage(
            Uint8List.sublistView(payload, start, end),
            additionalData: ad,
            tag: end == payload.length
                ? SecretStreamMessageTag.finalPush
                : SecretStreamMessageTag.message,
          ),
        );
      }
      final List<SecretStreamCipherMessage> cipher;
      cipher = await stream
          .pushEx(messageStream: Stream.fromIterable(messages), key: key)
          .toList();
      // İlk mesaj akış başlığıdır, gerisi parçalar.
      final out = BytesBuilder(copy: false)
        ..add(prefixBytes)
        ..add(cipher.first.message);
      for (final chunk in cipher.skip(1)) {
        out
          ..add(_uint32(chunk.message.length))
          ..add(chunk.message);
      }
      return out.takeBytes();
    } finally {
      payload.fillRange(0, payload.length, 0);
    }
  }

  /// Dosyanın yapısını denetler, şifreli kısma dokunmaz.
  ///
  /// Yedek değilse, sürümü desteklenmiyorsa veya yapısı bozuksa
  /// [InvalidBackupException] fırlatır.
  BackupFile parse(Uint8List bytes) {
    if (bytes.length > maxFileSize) {
      throw const InvalidBackupException('Dosya çok büyük.');
    }
    final reader = _Reader(bytes);
    final fileMagic = reader.take(magic.length);
    if (fileMagic == null ||
        ascii.decode(fileMagic, allowInvalid: true) != magic) {
      throw const InvalidBackupException('KeyKey yedeği değil.');
    }
    final version = reader.take(1);
    if (version != null && version[0] > formatVersion) {
      throw const NewerBackupException('Daha yeni yedek sürümü.');
    }
    if (version == null || version[0] != formatVersion) {
      throw const InvalidBackupException('Desteklenmeyen yedek sürümü.');
    }
    final headerLength = reader.uint32();
    if (headerLength == null ||
        headerLength == 0 ||
        headerLength > maxHeaderLength) {
      throw const InvalidBackupException('Geçersiz üst bilgi uzunluğu.');
    }
    final headerBytes = reader.take(headerLength);
    if (headerBytes == null) {
      throw const InvalidBackupException('Dosya eksik.');
    }
    final VaultHeader header;
    try {
      header = VaultHeader.fromJsonString(utf8.decode(headerBytes));
    } on FormatException {
      throw const InvalidBackupException('Üst bilgi okunamadı.');
    } on InvalidVaultHeaderException {
      throw const InvalidBackupException('Üst bilgi okunamadı.');
    }
    final prefix = Uint8List.sublistView(bytes, 0, reader.offset);

    final streamHeader = reader.take(_stream.headerBytes);
    if (streamHeader == null) {
      throw const InvalidBackupException('Dosya eksik.');
    }
    final maxCipherLength = chunkSize + _stream.aBytes;
    final chunks = <Uint8List>[];
    while (!reader.isDone) {
      final length = reader.uint32();
      if (length == null ||
          length < _stream.aBytes ||
          length > maxCipherLength) {
        throw const InvalidBackupException('Geçersiz parça uzunluğu.');
      }
      final chunk = reader.take(length);
      if (chunk == null) throw const InvalidBackupException('Dosya eksik.');
      chunks.add(chunk);
    }
    if (chunks.isEmpty) throw const InvalidBackupException('Dosya eksik.');
    return BackupFile._(header, prefix, streamHeader, chunks);
  }

  /// Yedeğin içeriğini [vaultKey] ile çözer.
  ///
  /// [vaultKey], [BackupFile.header] yuvalarından biri açılarak elde edilir.
  /// Dosya kesilmiş, değiştirilmiş veya sonuna veri eklenmişse
  /// [CorruptedDataException]; içerik biçime uymuyorsa
  /// [InvalidBackupException] fırlatır.
  Future<BackupContents> open(BackupFile file, SecureKey vaultKey) async {
    final sodium = _sodium;
    // Yedek alt anahtarı ilk await'ten önce türetilir; isolate'e yalnızca bu
    // alt anahtarın kopyası gider.
    final key = _deriveKey(sodium, vaultKey);
    try {
      if (file._chunks.length < _isolateChunkThreshold) {
        return await _openAll(sodium: sodium, key: key, file: file);
      }
      return await sodium.runIsolated(
        (secureKeys, _) =>
            _openAll(sodium: sodium, key: secureKeys.single, file: file),
        secureKeys: [key],
      );
    } finally {
      key.dispose();
    }
  }

  static Future<BackupContents> _openAll({
    required SodiumSumo sodium,
    required SecureKey key,
    required BackupFile file,
  }) async {
    final plain = await _decryptChunks(sodium, file, key);
    final payload = BytesBuilder(copy: false);
    for (final message in plain) {
      payload.add(message.message);
    }
    final bytes = payload.takeBytes();
    try {
      return _parsePayload(bytes);
    } finally {
      bytes.fillRange(0, bytes.length, 0);
      for (final message in plain) {
        message.message.fillRange(0, message.message.length, 0);
      }
    }
  }

  /// Parçaları sırayla çözer. Yalnızca son parça FINAL olabilir; FINAL'den
  /// sonra parça kalırsa veya son parça FINAL değilse dosya bozuk sayılır.
  ///
  /// Parçalar akışa tek tek verilir, böylece FINAL'den sonraki parça
  /// kütüphaneye hiç ulaşmadan reddedilir.
  static Future<List<SecretStreamPlainMessage>> _decryptChunks(
    SodiumSumo sodium,
    BackupFile file,
    SecureKey key,
  ) async {
    final stream = _secretStream(sodium);
    final ad = _associatedData(file._prefix);
    final input = StreamController<SecretStreamCipherMessage>();
    final output = StreamIterator(
      stream.pullEx(cipherStream: input.stream, key: key),
    );
    final plain = <SecretStreamPlainMessage>[];
    try {
      input.add(SecretStreamCipherMessage(file._streamHeader));
      for (final (index, chunk) in file._chunks.indexed) {
        input.add(SecretStreamCipherMessage(chunk, additionalData: ad));
        if (!await output.moveNext()) throw const CorruptedDataException();
        final message = output.current;
        final isLast = index == file._chunks.length - 1;
        final expected = isLast
            ? SecretStreamMessageTag.finalPush
            : SecretStreamMessageTag.message;
        if (message.tag != expected) throw const CorruptedDataException();
        plain.add(message);
      }
      // Kapanışı beklemek kilitlenir: yineleyici akışı duraklatıyor.
      unawaited(input.close());
      if (await output.moveNext()) throw const CorruptedDataException();
      return plain;
    } on Object catch (error) {
      for (final message in plain) {
        message.message.fillRange(0, message.message.length, 0);
      }
      if (error is SodiumException || error is StreamClosedEarlyException) {
        throw const CorruptedDataException();
      }
      rethrow;
    } finally {
      await output.cancel();
    }
  }

  static SecureKey _deriveKey(SodiumSumo sodium, SecureKey vaultKey) => sodium
      .crypto
      .kdfHkdfSha256
      .expand(masterKey: vaultKey, context: backupContext, outLen: _keyLength);

  static Uint8List _associatedData(Uint8List prefix) =>
      buildAssociatedData([backupContext, prefix]);

  static String _payloadJson(
    List<StoredRecord> records,
    DateTime createdAt,
    SyncInfo? sync,
  ) {
    final ids = <String>{};
    final entries = <Map<String, Object>>[];
    for (final record in records) {
      if (!recordTypes.contains(record.type)) {
        throw ArgumentError.value(record.type, 'type', 'Yedeklenmeyen tür');
      }
      if (sync != null && record.type == _settingsType) {
        throw ArgumentError.value(record.type, 'type', 'Senkrona girmez');
      }
      final id = base64.encode(record.id);
      if (record.id.length != _recordIdLength || !ids.add(id)) {
        throw ArgumentError.value(id, 'id', 'Geçersiz veya yinelenen kimlik');
      }
      entries.add({
        'id': id,
        'type': record.type,
        'createdAt': record.createdAt.millisecondsSinceEpoch,
        'updatedAt': record.updatedAt.millisecondsSinceEpoch,
        'blob': base64.encode(record.blob),
      });
    }
    return jsonEncode({
      'version': sync == null ? backupPayloadVersion : syncPayloadVersion,
      'createdAt': createdAt.millisecondsSinceEpoch,
      'records': entries,
      if (sync != null) 'sync': _syncJson(sync),
    });
  }

  static Map<String, Object?> _syncJson(SyncInfo sync) {
    final name = sync.deviceName;
    if (!SyncInfo.devicePattern.hasMatch(sync.device) ||
        (name != null && name.length > SyncInfo.maxDeviceNameLength)) {
      throw ArgumentError.value(sync.device, 'device', 'Geçersiz cihaz');
    }
    final ids = <String>{};
    final deleted = <Map<String, Object>>[];
    for (final tombstone in sync.deleted) {
      final id = base64.encode(tombstone.id);
      if (tombstone.id.length != _recordIdLength || !ids.add(id)) {
        throw ArgumentError.value(id, 'deleted', 'Geçersiz veya yinelenen');
      }
      deleted.add({
        'id': id,
        'deletedAt': tombstone.deletedAt.millisecondsSinceEpoch,
      });
    }
    return {
      'device': sync.device,
      'deviceName': name,
      'passwordChangedAt': sync.passwordChangedAt?.millisecondsSinceEpoch,
      'recoveryChangedAt': sync.recoveryChangedAt?.millisecondsSinceEpoch,
      'deleted': deleted,
    };
  }

  static BackupContents _parsePayload(Uint8List bytes) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw const InvalidBackupException('İçerik okunamadı.');
    }
    // Sürüm, alan denetiminden önce okunur: daha yeni bir sürüm kök alanlarını
    // değiştirebilir ve bu "bozuk" değil "daha yeni" diye bildirilmeli. İçerik
    // AEAD ile doğrulanmış olduğundan buraya yalnızca KeyKey'in yazdığı gelir.
    // Senkron dosyasının sürümü yedekten ayrı yürür (şu an 7 ve 8).
    if (decoded is Map<String, Object?>) {
      final version = decoded['version'];
      final newest = decoded.containsKey('sync')
          ? syncPayloadVersion
          : backupPayloadVersion;
      if (version is int && version > newest) {
        throw const NewerBackupException('Daha yeni içerik sürümü.');
      }
    }
    const rootKeys = {'version', 'createdAt', 'records'};
    final hasSync =
        decoded is Map<String, Object?> && decoded.containsKey('sync');
    final root = _object(decoded, hasSync ? {...rootKeys, 'sync'} : rootKeys);
    final version = root['version'];
    if (version is! int || version < legacyPayloadVersion) {
      throw const InvalidBackupException('Desteklenmeyen içerik sürümü.');
    }
    if (hasSync && version < _firstSyncPayloadVersion) {
      throw const InvalidBackupException('Bu sürümde senkron bilgisi olamaz.');
    }
    final allowed = version == legacyPayloadVersion
        ? legacyRecordTypes
        : recordTypes;
    final list = root['records'];
    if (list is! List<Object?> || list.length > maxRecords) {
      throw const InvalidBackupException('Geçersiz kayıt listesi.');
    }
    final ids = <String>{};
    final records = <StoredRecord>[];
    for (final item in list) {
      final entry = _object(item, const {
        'id',
        'type',
        'createdAt',
        'updatedAt',
        'blob',
      });
      final type = entry['type'];
      if (type is! String || !allowed.contains(type)) {
        throw const InvalidBackupException('Desteklenmeyen kayıt türü.');
      }
      if (hasSync && type == _settingsType) {
        throw const InvalidBackupException('Senkron dosyasında ayar kaydı.');
      }
      final id = _bytes(entry['id']);
      if (id.length != _recordIdLength || !ids.add(entry['id']! as String)) {
        throw const InvalidBackupException('Geçersiz kayıt kimliği.');
      }
      records.add(
        StoredRecord(
          id: id,
          type: type,
          blob: _bytes(entry['blob']),
          createdAt: _time(entry['createdAt']),
          updatedAt: _time(entry['updatedAt']),
        ),
      );
    }
    final sync = hasSync ? _parseSync(root['sync'], records.length) : null;
    return BackupContents(
      createdAt: _time(root['createdAt']),
      records: records,
      version: version,
      sync: sync,
    );
  }

  static SyncInfo _parseSync(Object? value, int recordCount) {
    final sync = _object(value, const {
      'device',
      'deviceName',
      'passwordChangedAt',
      'recoveryChangedAt',
      'deleted',
    });
    final device = sync['device'];
    if (device is! String || !SyncInfo.devicePattern.hasMatch(device)) {
      throw const InvalidBackupException('Geçersiz cihaz kimliği.');
    }
    final name = sync['deviceName'];
    if (name != null &&
        (name is! String || name.length > SyncInfo.maxDeviceNameLength)) {
      throw const InvalidBackupException('Geçersiz cihaz adı.');
    }
    final list = sync['deleted'];
    if (list is! List<Object?> || recordCount + list.length > maxRecords) {
      throw const InvalidBackupException('Geçersiz silme kayıtları.');
    }
    final ids = <String>{};
    final deleted = <StoredTombstone>[];
    for (final item in list) {
      final entry = _object(item, const {'id', 'deletedAt'});
      final id = _bytes(entry['id']);
      if (id.length != _recordIdLength || !ids.add(entry['id']! as String)) {
        throw const InvalidBackupException('Geçersiz silme kaydı kimliği.');
      }
      deleted.add(
        StoredTombstone(id: id, deletedAt: _time(entry['deletedAt'])),
      );
    }
    return SyncInfo(
      device: device,
      deviceName: name as String?,
      passwordChangedAt: _timeOrNull(sync['passwordChangedAt']),
      recoveryChangedAt: _timeOrNull(sync['recoveryChangedAt']),
      deleted: deleted,
    );
  }

  static DateTime? _timeOrNull(Object? value) =>
      value == null ? null : _time(value);

  static Map<String, Object?> _object(Object? value, Set<String> keys) {
    if (value is! Map<String, Object?> ||
        value.length != keys.length ||
        !value.keys.every(keys.contains)) {
      throw const InvalidBackupException('Geçersiz alanlar.');
    }
    return value;
  }

  static Uint8List _bytes(Object? value) {
    if (value is! String || value.isEmpty) {
      throw const InvalidBackupException('Geçersiz ikili alan.');
    }
    final Uint8List bytes;
    try {
      bytes = base64.decode(value);
    } on FormatException {
      throw const InvalidBackupException('Geçersiz Base64.');
    }
    // Tek geçerli gösterim: dolgulu, standart alfabe.
    if (base64.encode(bytes) != value) {
      throw const InvalidBackupException('Geçersiz Base64.');
    }
    return bytes;
  }

  static DateTime _time(Object? value) {
    if (value is! int || value < 0) {
      throw const InvalidBackupException('Geçersiz zaman.');
    }
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  static Uint8List _uint32(int value) =>
      (ByteData(_lengthBytes)..setUint32(0, value)).buffer.asUint8List();
}

/// Bayt dizisini baştan sona okur. Yetmeyen okumada `null` döner.
final class _Reader {
  new(this._bytes);

  final Uint8List _bytes;
  int offset = 0;

  bool get isDone => offset == _bytes.length;

  Uint8List? take(int length) {
    if (length < 0 || _bytes.length - offset < length) return null;
    final view = Uint8List.sublistView(_bytes, offset, offset + length);
    offset += length;
    return view;
  }

  int? uint32() {
    final bytes = take(BackupCodec._lengthBytes);
    if (bytes == null) return null;
    return ByteData.sublistView(bytes).getUint32(0);
  }
}
