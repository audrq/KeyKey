import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/crypto/record_cipher.dart';
import 'package:keykey/core/network/secure_url.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/generator/application/generator_preferences.dart';
import 'package:keykey/features/vault/application/login_search.dart';

/// Otomatik yedeğin klasörü: Android'in klasör ağacı adresi ve gösterilen ad.
final class AutoBackupFolder {
  const new({required this.uri, required this.name});

  static final _windowsFolder = RegExp('^file:///[A-Za-z]:/');

  /// Android'de `content://…/tree/…`, bilgisayarda `file:///…`.
  final String uri;

  /// Ayarlarda gösterilen ad.
  final String name;

  Map<String, Object?> toJson() => {'uri': uri, 'name': name};

  /// Tam iki alan, ikisi de boş olmayan metin, adres `content://` ya da
  /// Windows sürücüsündeki bir klasör (`file:///C:/…`). Uymazsa `null`.
  /// Android'de düz dosya yolu kabul edilmez.
  static AutoBackupFolder? tryParse(Object? value) {
    if (value is! Map<String, Object?> ||
        value.length != 2 ||
        !value.keys.toSet().containsAll(const {'uri', 'name'})) {
      return null;
    }
    final uri = value['uri'];
    final name = value['name'];
    if (uri is! String ||
        !(uri.startsWith('content://') || _windowsFolder.hasMatch(uri))) {
      return null;
    }
    if (name is! String || name.isEmpty) return null;
    return AutoBackupFolder(uri: uri, name: name);
  }
}

/// Senkronun bu telefondaki bilgileri: nereyle eşitlendiği ve son eşitlemenin
/// izi. Ayar kaydıyla kasanın içinde şifreli durur; senkron dosyasına girmez.
/// Tasarım: `resources/docs/senkron.md` ve `resources/docs/google-drive.md`.
sealed class SyncSettings {
  const new();

  /// Son başarılı eşitlemenin zamanı.
  DateTime? get lastSyncAt;

  /// Son yüklenen senkron dosyasının içerik özeti (64 küçük onaltılık
  /// karakter); değişmeyen durum yeniden yüklenmez.
  String? get lastDigest;

  /// Son eşitlemenin izini değiştirir; bağlantı bilgileri aynı kalır.
  SyncSettings withLastSync(DateTime at, String digest);

  Map<String, Object?> toJson();

  static final _digest = RegExp(r'^[0-9a-f]{64}$');

  /// `kind` alanına göre WebDAV ya da Drive. `kind` alanı olmayan beş alanlı
  /// nesne ayar kaydının sürüm 7 ve 8'inden kalan WebDAV bilgisidir. Alan
  /// kümesi tam olmalı, her alan kurala uymalı; uymazsa `null`.
  static SyncSettings? tryParse(Object? value) {
    if (value is! Map<String, Object?>) return null;
    if (!value.containsKey('kind')) return WebDavSyncSettings._parse(value);
    final rest = {...value}..remove('kind');
    return switch (value['kind']) {
      'webdav' => WebDavSyncSettings._parse(rest),
      'drive' => DriveSyncSettings._parse(rest),
      _ => null,
    };
  }

  static bool _hasKeys(Map<String, Object?> value, Set<String> keys) =>
      value.length == keys.length && keys.containsAll(value.keys);

  /// Son eşitlemenin izi kurala uyuyor mu.
  static bool _validTrace(Object? lastSyncAt, Object? lastDigest) =>
      (lastSyncAt == null || (lastSyncAt is int && lastSyncAt >= 0)) &&
      (lastDigest == null ||
          (lastDigest is String && _digest.hasMatch(lastDigest)));

  static DateTime? _time(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
      : null;
}

/// Kendi sunucusuyla (WebDAV) eşitleme.
final class WebDavSyncSettings extends SyncSettings {
  const new({
    required this.folder,
    required this.username,
    required this.appPassword,
    this.lastSyncAt,
    this.lastDigest,
  });

  /// WebDAV klasörünün adresi ([isSecureServiceUrl]).
  final Uri folder;

  final String username;

  /// Sunucunun uygulama parolası (ya da hesap parolası).
  final String appPassword;

  @override
  final DateTime? lastSyncAt;

  @override
  final String? lastDigest;

  @override
  WebDavSyncSettings withLastSync(DateTime at, String digest) =>
      WebDavSyncSettings(
        folder: folder,
        username: username,
        appPassword: appPassword,
        lastSyncAt: at,
        lastDigest: digest,
      );

  @override
  Map<String, Object?> toJson() => {
    'kind': 'webdav',
    'folder': folder.toString(),
    'username': username,
    'appPassword': appPassword,
    'lastSyncAt': lastSyncAt?.millisecondsSinceEpoch,
    'lastDigest': lastDigest,
  };

  /// Tam beş alan; adres kurala uyar, kullanıcı adı ve parola boş değil.
  static WebDavSyncSettings? _parse(Map<String, Object?> value) {
    const keys = {
      'folder',
      'username',
      'appPassword',
      'lastSyncAt',
      'lastDigest',
    };
    if (!SyncSettings._hasKeys(value, keys)) return null;
    final folder = value['folder'];
    final username = value['username'];
    final appPassword = value['appPassword'];
    final lastSyncAt = value['lastSyncAt'];
    final lastDigest = value['lastDigest'];
    if (folder is! String) return null;
    final uri = Uri.tryParse(folder);
    if (uri == null || !isSecureServiceUrl(uri)) return null;
    if (username is! String || username.isEmpty) return null;
    if (appPassword is! String || appPassword.isEmpty) return null;
    if (!SyncSettings._validTrace(lastSyncAt, lastDigest)) return null;
    return WebDavSyncSettings(
      folder: uri,
      username: username,
      appPassword: appPassword,
      lastSyncAt: SyncSettings._time(lastSyncAt),
      lastDigest: lastDigest as String?,
    );
  }

  /// Kimlik bilgisi günlüğe ya da hata mesajına düşmesin.
  @override
  String toString() => 'SyncSettings(webdav, ${folder.host})';
}

/// Google Drive'ın uygulama klasörüyle eşitleme.
final class DriveSyncSettings extends SyncSettings {
  /// [account] kırpılıp küçük harfe çevrilir.
  new({required String account, this.lastSyncAt, this.lastDigest})
    : account = normalizeAccount(account);

  /// En uzun e-posta adresi.
  static const maxAccountLength = 254;

  /// Bağlanırken seçilen Google hesabının e-postası, küçük harf. Her
  /// eşitlemede Drive'ın bildirdiği hesapla karşılaştırılır.
  final String account;

  @override
  final DateTime? lastSyncAt;

  @override
  final String? lastDigest;

  static String normalizeAccount(String account) =>
      account.trim().toLowerCase();

  @override
  DriveSyncSettings withLastSync(DateTime at, String digest) =>
      DriveSyncSettings(account: account, lastSyncAt: at, lastDigest: digest);

  @override
  Map<String, Object?> toJson() => {
    'kind': 'drive',
    'account': account,
    'lastSyncAt': lastSyncAt?.millisecondsSinceEpoch,
    'lastDigest': lastDigest,
  };

  /// Tam üç alan; hesap boş değil, `@` içerir ve 254 karakteri aşmaz.
  static DriveSyncSettings? _parse(Map<String, Object?> value) {
    const keys = {'account', 'lastSyncAt', 'lastDigest'};
    if (!SyncSettings._hasKeys(value, keys)) return null;
    final account = value['account'];
    final lastSyncAt = value['lastSyncAt'];
    final lastDigest = value['lastDigest'];
    if (account is! String) return null;
    final normalized = normalizeAccount(account);
    if (normalized.isEmpty ||
        !normalized.contains('@') ||
        normalized.length > maxAccountLength) {
      return null;
    }
    if (!SyncSettings._validTrace(lastSyncAt, lastDigest)) return null;
    return DriveSyncSettings(
      account: normalized,
      lastSyncAt: SyncSettings._time(lastSyncAt),
      lastDigest: lastDigest as String?,
    );
  }

  /// Hesap günlüğe ya da hata mesajına düşmesin.
  @override
  String toString() => 'SyncSettings(drive)';
}

/// Uygulama arka plana geçince kasanın kilitlenmeden önce bekleyeceği süre.
///
/// Kurallar güvenlik tasarımı belgesinin Otomatik kilit bölümündedir.
enum BackgroundLock {
  immediately(0),
  seconds30(30),
  minute1(60);

  new(this.seconds);

  /// Kayıtta yazılan değer.
  final int seconds;

  Duration get delay => Duration(seconds: seconds);

  /// Kayıttaki değere karşılık gelen süre; tanınmazsa `null`.
  static BackgroundLock? bySeconds(Object? value) {
    for (final lock in values) {
      if (value is int && lock.seconds == value) return lock;
    }
    return null;
  }
}

/// Kasanın içinde, şifreli saklanan ayarlar.
///
/// Biçim güvenlik tasarımı belgesinde. Okurken doğrulama katıdır.
final class AppSettings {
  const new({
    required this.otpRequireAuth,
    required this.autofillCopyOtp,
    this.lastBackupAt,
    this.backupReminderSnoozedUntil,
    this.vaultSort = LoginSort.name,
    this.generator = GeneratorPreferences.defaults,
    this.autoBackupFolder,
    this.backgroundLock = BackgroundLock.immediately,
    this.plainKeyboard = false,
    this.sync,
    this.autofillVerifySites = false,
  });

  static const defaults = AppSettings(
    otpRequireAuth: false,
    autofillCopyOtp: true,
  );

  /// Ek onay açık. Kayıt var ama okunamıyorsa da bu kullanılır: dosyayı
  /// değiştiren biri ayarı böyle kapatamasın; kullanıcı doğrulayıp kapatabilir.
  /// Kod kopyalama da kapalı sayılır.
  static const requireAuth = AppSettings(
    otpRequireAuth: true,
    autofillCopyOtp: false,
  );

  /// Sürüm 2 [autofillCopyOtp], sürüm 3 yedek bilgilerini ([lastBackupAt],
  /// [backupReminderSnoozedUntil]), sürüm 4 [vaultSort] ve [generator]
  /// alanlarını, sürüm 5 [autoBackupFolder] alanını, sürüm 6
  /// [backgroundLock] ve [plainKeyboard] alanlarını, sürüm 7 [sync] alanını,
  /// sürüm 8 [autofillVerifySites] alanını ekledi, sürüm 9 [sync]'e Google
  /// Drive türünü ve `kind` alanını getirdi. Eski sürümler okunmaya devam
  /// eder.
  static const currentVersion = 9;

  /// 2FA kodlarını göstermeden önce parmak izi veya ana parola istenir.
  final bool otpRequireAuth;

  /// Otomatik doldurmadan sonra kayda bağlı 2FA hesabının güncel kodu güvenli
  /// panoya kopyalanır.
  final bool autofillCopyOtp;

  /// Son başarılı yedeğin zamanı; hiç yedek alınmadıysa `null`.
  final DateTime? lastBackupAt;

  /// Yedek hatırlatıcısı bu zamana kadar gösterilmez.
  final DateTime? backupReminderSnoozedUntil;

  /// Kasa listesinin sıralaması.
  final LoginSort vaultSort;

  /// Parola üreticisinin son kullanılan seçenekleri.
  final GeneratorPreferences generator;

  /// Otomatik yedeğin klasörü; kapalıysa `null`.
  final AutoBackupFolder? autoBackupFolder;

  /// Arka plana geçince kilitlenmeden önceki bekleme.
  final BackgroundLock backgroundLock;

  /// Gizli olmayan kutularda (ad, site, klasör, arama) normal klavye.
  final bool plainKeyboard;

  /// Senkron bilgileri; kapalıysa `null`.
  final SyncSettings? sync;

  /// Otomatik doldurmada uygulamanın sitesi, sistem doğrulamamışsa,
  /// sitenin `assetlinks.json` dosyasıyla internetten doğrulanır. Varsayılan
  /// kapalı.
  final bool autofillVerifySites;

  /// Yedek zamanları yalnızca ileri alınır, silinmez; bu yüzden `null`
  /// verilen alan olduğu gibi kalır.
  AppSettings copyWith({
    bool? otpRequireAuth,
    bool? autofillCopyOtp,
    DateTime? lastBackupAt,
    DateTime? backupReminderSnoozedUntil,
    LoginSort? vaultSort,
    GeneratorPreferences? generator,
    BackgroundLock? backgroundLock,
    bool? plainKeyboard,
    bool? autofillVerifySites,
  }) => AppSettings(
    otpRequireAuth: otpRequireAuth ?? this.otpRequireAuth,
    autofillCopyOtp: autofillCopyOtp ?? this.autofillCopyOtp,
    lastBackupAt: lastBackupAt ?? this.lastBackupAt,
    backupReminderSnoozedUntil:
        backupReminderSnoozedUntil ?? this.backupReminderSnoozedUntil,
    vaultSort: vaultSort ?? this.vaultSort,
    generator: generator ?? this.generator,
    autoBackupFolder: autoBackupFolder,
    backgroundLock: backgroundLock ?? this.backgroundLock,
    plainKeyboard: plainKeyboard ?? this.plainKeyboard,
    sync: sync,
    autofillVerifySites: autofillVerifySites ?? this.autofillVerifySites,
  );

  /// Otomatik yedeğin klasörünü değiştirir; `null` kapatır. [copyWith] bu
  /// alana dokunmaz.
  AppSettings withAutoBackupFolder(AutoBackupFolder? folder) => AppSettings(
    otpRequireAuth: otpRequireAuth,
    autofillCopyOtp: autofillCopyOtp,
    lastBackupAt: lastBackupAt,
    backupReminderSnoozedUntil: backupReminderSnoozedUntil,
    vaultSort: vaultSort,
    generator: generator,
    autoBackupFolder: folder,
    backgroundLock: backgroundLock,
    plainKeyboard: plainKeyboard,
    sync: sync,
    autofillVerifySites: autofillVerifySites,
  );

  /// Senkron bilgilerini değiştirir; `null` kapatır. [copyWith] bu alana
  /// dokunmaz.
  AppSettings withSync(SyncSettings? sync) => AppSettings(
    otpRequireAuth: otpRequireAuth,
    autofillCopyOtp: autofillCopyOtp,
    lastBackupAt: lastBackupAt,
    backupReminderSnoozedUntil: backupReminderSnoozedUntil,
    vaultSort: vaultSort,
    generator: generator,
    autoBackupFolder: autoBackupFolder,
    backgroundLock: backgroundLock,
    plainKeyboard: plainKeyboard,
    sync: sync,
    autofillVerifySites: autofillVerifySites,
  );

  /// Yedek zamanı ve hatırlatıcı ertelemesi olmadan; başka bir kasaya
  /// geçilince bu telefonun yedekleri o kasanın değildir.
  AppSettings withoutBackupHistory() => AppSettings(
    otpRequireAuth: otpRequireAuth,
    autofillCopyOtp: autofillCopyOtp,
    vaultSort: vaultSort,
    generator: generator,
    autoBackupFolder: autoBackupFolder,
    backgroundLock: backgroundLock,
    plainKeyboard: plainKeyboard,
    sync: sync,
    autofillVerifySites: autofillVerifySites,
  );

  Uint8List toJsonBytes() => utf8.encode(
    jsonEncode({
      'version': currentVersion,
      'otpRequireAuth': otpRequireAuth,
      'autofillCopyOtp': autofillCopyOtp,
      'lastBackupAt': lastBackupAt?.millisecondsSinceEpoch,
      'backupReminderSnoozedUntil':
          backupReminderSnoozedUntil?.millisecondsSinceEpoch,
      'vaultSort': _sortName(vaultSort),
      'generator': generator.toJson(),
      'autoBackupFolder': autoBackupFolder?.toJson(),
      'backgroundLockSeconds': backgroundLock.seconds,
      'plainKeyboard': plainKeyboard,
      'sync': sync?.toJson(),
      'autofillVerifySites': autofillVerifySites,
    }),
  );

  /// Yeni bir sıralama eklenirse derleyici burada adını ister; yoksa kayıt
  /// `null` yazar ve bir sonraki açılışta okunamazdı.
  static String _sortName(LoginSort sort) => switch (sort) {
    LoginSort.name => 'name',
    LoginSort.recentlyUpdated => 'recent',
  };

  /// Biçime uymayan içerikte `null` döner.
  static AppSettings? tryParse(Uint8List bytes) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      return null;
    }
    if (decoded is! Map<String, Object?>) return null;
    // Sürüm 1'de kod kopyalama yoktu; varsayılanı açık. Sürüm 3'ten önce
    // yedek bilgisi, sürüm 4'ten önce sıralama ve üretici, sürüm 5'ten önce
    // otomatik yedek, sürüm 6'dan önce arka plan kilidi süresi ve klavye
    // ayarı, sürüm 7'den önce senkron, sürüm 8'den önce site doğrulama
    // yoktu.
    const v3 = {
      'version',
      'otpRequireAuth',
      'autofillCopyOtp',
      'lastBackupAt',
      'backupReminderSnoozedUntil',
    };
    const v6 = {
      ...v3,
      'vaultSort',
      'generator',
      'autoBackupFolder',
      'backgroundLockSeconds',
      'plainKeyboard',
    };
    final version = decoded['version'];
    final keys = switch (version) {
      1 => const {'version', 'otpRequireAuth'},
      2 => const {'version', 'otpRequireAuth', 'autofillCopyOtp'},
      3 => v3,
      4 => const {...v3, 'vaultSort', 'generator'},
      5 => const {...v3, 'vaultSort', 'generator', 'autoBackupFolder'},
      6 => v6,
      7 => const {...v6, 'sync'},
      8 || currentVersion => const {...v6, 'sync', 'autofillVerifySites'},
      _ => null,
    };
    if (keys == null ||
        decoded.length != keys.length ||
        !keys.containsAll(decoded.keys)) {
      return null;
    }
    final otpRequireAuth = decoded['otpRequireAuth'];
    final autofillCopyOtp =
        decoded['autofillCopyOtp'] ?? defaults.autofillCopyOtp;
    if (otpRequireAuth is! bool || autofillCopyOtp is! bool) return null;
    final lastBackupAt = decoded['lastBackupAt'];
    final snoozedUntil = decoded['backupReminderSnoozedUntil'];
    if (!_isTime(lastBackupAt) || !_isTime(snoozedUntil)) return null;
    var vaultSort = LoginSort.name;
    var generator = GeneratorPreferences.defaults;
    if (version case 4 || 5 || 6 || 7 || 8 || currentVersion) {
      final sortName = decoded['vaultSort'];
      final sort = LoginSort.values
          .where((s) => _sortName(s) == sortName)
          .firstOrNull;
      final parsed = GeneratorPreferences.tryParse(decoded['generator']);
      if (sort == null || parsed == null) return null;
      vaultSort = sort;
      generator = parsed;
    }
    AutoBackupFolder? autoBackupFolder;
    if (version case 5 || 6 || 7 || 8 || currentVersion) {
      final folder = decoded['autoBackupFolder'];
      if (folder != null) {
        autoBackupFolder = AutoBackupFolder.tryParse(folder);
        if (autoBackupFolder == null) return null;
      }
    }
    var backgroundLock = BackgroundLock.immediately;
    var plainKeyboard = false;
    if (version case 6 || 7 || 8 || currentVersion) {
      final lock = BackgroundLock.bySeconds(decoded['backgroundLockSeconds']);
      final plain = decoded['plainKeyboard'];
      if (lock == null || plain is! bool) return null;
      backgroundLock = lock;
      plainKeyboard = plain;
    }
    SyncSettings? sync;
    final rawSync = decoded['sync'];
    if (version case 7 || 8 || currentVersion when rawSync != null) {
      // Sürüm 9'dan önce yalnızca WebDAV vardı ve `kind` alanı yazılmazdı;
      // sürüm 9 her zaman yazar.
      final hasKind =
          rawSync is Map<String, Object?> && rawSync.containsKey('kind');
      if (hasKind != (version == currentVersion)) return null;
      sync = SyncSettings.tryParse(rawSync);
      if (sync == null) return null;
    }
    var autofillVerifySites = false;
    if (version case 8 || currentVersion) {
      final verify = decoded['autofillVerifySites'];
      if (verify is! bool) return null;
      autofillVerifySites = verify;
    }
    return AppSettings(
      otpRequireAuth: otpRequireAuth,
      autofillCopyOtp: autofillCopyOtp,
      lastBackupAt: _toTime(lastBackupAt),
      backupReminderSnoozedUntil: _toTime(snoozedUntil),
      vaultSort: vaultSort,
      generator: generator,
      autoBackupFolder: autoBackupFolder,
      backgroundLock: backgroundLock,
      plainKeyboard: plainKeyboard,
      sync: sync,
      autofillVerifySites: autofillVerifySites,
    );
  }

  /// Zaman alanı yok, `null` veya 1970'ten beri geçen milisaniye olabilir.
  static bool _isTime(Object? value) =>
      value == null || (value is int && value >= 0);

  static DateTime? _toTime(Object? value) => value is int
      ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true)
      : null;
}

/// Ayarları kayıt anahtarıyla şifreleyip tek bir kayıtta saklar.
class SettingsRepository {
  new({
    required this._store,
    required this._session,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const recordType = 'settings';

  /// Ayarlar tek kayıttır, kimliği sabittir. Tür ek doğrulama verisinde
  /// olduğu için başka bir kaydın yerine konamaz.
  static Uint8List get recordId => Uint8List(RecordCipher.recordIdLength);

  final VaultStore _store;
  final VaultSession _session;
  final DateTime Function() _clock;

  /// Kayıt yoksa [AppSettings.defaults], okunamazsa
  /// [AppSettings.requireAuth] döner. Okunamayan kayda dokunulmaz.
  Future<AppSettings> load() async {
    final stored = await _store.getRecord(recordId);
    if (stored == null) return AppSettings.defaults;
    if (stored.type != recordType) return AppSettings.requireAuth;
    final Uint8List plain;
    try {
      plain = _session.records.decrypt(
        recordId: recordId,
        type: recordType,
        blob: stored.blob,
      );
    } on CorruptedDataException {
      return AppSettings.requireAuth;
    }
    try {
      return AppSettings.tryParse(plain) ?? AppSettings.requireAuth;
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  /// [change] verilirse kayıttaki güncel ayarlara, kayıt yoksa ya da
  /// okunamıyorsa [settings]'e uygulanır; diske tek işlemde yazılır ve
  /// yazılan ayarlar döner. Verilmezse [settings] olduğu gibi yazılır.
  ///
  /// Diskteki kasa oturumun kasası değilse (silinmiş ya da yerine başka kasa
  /// konmuş) hiçbir şey yazılmaz ve [VaultLockedException] fırlatılır.
  Future<AppSettings> save(
    AppSettings settings, {
    AppSettings Function(AppSettings)? change,
  }) {
    return _store.transaction(() async {
      final header = await _store.readHeader();
      if (header == null ||
          !listEquals(header.vaultId, _session.header.vaultId)) {
        throw const VaultLockedException();
      }
      final existing = await _store.getRecord(recordId);
      final updated = change == null
          ? settings
          : change(_decodeStored(existing) ?? settings);
      final plain = updated.toJsonBytes();
      try {
        final now = _clock();
        await _store.putRecord(
          StoredRecord(
            id: recordId,
            type: recordType,
            blob: _session.records.encrypt(
              recordId: recordId,
              type: recordType,
              plainText: plain,
            ),
            createdAt: existing?.createdAt ?? now,
            updatedAt: now,
          ),
        );
      } finally {
        plain.fillRange(0, plain.length, 0);
      }
      return updated;
    });
  }

  /// Kayıttaki ayarlar; kayıt yoksa, türü başka ise ya da açılamıyorsa `null`.
  AppSettings? _decodeStored(StoredRecord? stored) {
    if (stored == null || stored.type != recordType) return null;
    final Uint8List plain;
    try {
      plain = _session.records.decrypt(
        recordId: recordId,
        type: recordType,
        blob: stored.blob,
      );
    } on CorruptedDataException {
      return null;
    }
    try {
      return AppSettings.tryParse(plain);
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }
}
