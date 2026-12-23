import 'dart:convert';
import 'dart:typed_data';

import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/storage/vault_store.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/data/sync_stop_note.dart';
import 'package:sodium/sodium_sumo.dart';

/// Klasörde bu cihaza ait geçerli bir dur notu var: eşitleme hiçbir şey
/// indirmeden durdu. Klasöre dokunulmaz; durmayı uygulayan kontrolcü ayarı
/// sildikten sonra [SyncService.leaveFolder] ile kendi dosyasını ve notunu
/// siler. Böylece durma uygulanamazsa (kasa kilitlendi) not yerinde kalır.
/// [wipe] ancak cihaz notun hedeflerindeyse `true` olabilir.
/// Tasarım: resources/docs/senkron-durdurma.md.
final class SyncStoppedException implements Exception {
  const new({required this.note, required this.wipe});

  final SyncStopNote note;
  final bool wipe;

  @override
  String toString() => 'SyncStoppedException(wipe: $wipe)';
}

/// Kaldır'ın sonucu: cihaz bir sonraki eşitlemesinde duracak ya da dosyası
/// okunamadığı için yalnızca dosyası silindi.
enum RemoveOutcome { stopped, fileOnly }

/// "Bütün cihazlarda kapat"ın sonucu. [notified] hepsi notu yazıldı mı;
/// yazılamadıysa hiçbir dosya silinmez. [allDeleted] bütün dosyalar silindi mi.
final class CloseEverywhereOutcome {
  const new({required this.notified, required this.allDeleted});

  final bool notified;
  final bool allDeleted;
}

/// Klasördeki bir telefon.
final class SyncDevice {
  const new({
    required this.device,
    this.name,
    this.modified,
    this.self = false,
  });

  final String device;

  /// Telefonun modeli; dosyası hiç açılmadıysa `null`.
  final String? name;
  final DateTime? modified;

  /// Bu telefon mu.
  final bool self;
}

/// Bir eşitlemenin sonucu.
final class SyncResult {
  const new({
    required this.at,
    required this.digest,
    this.issues = const [],
    this.devices = const [],
    this.uploaded = false,
    this.changedLocal = false,
  });

  final DateTime at;

  /// Birleşmiş halin özeti; ayar kaydına `lastDigest` olarak yazılır.
  final String digest;
  final List<SyncIssue> issues;
  final List<SyncDevice> devices;

  /// Bu telefonun dosyası yüklendi mi.
  final bool uploaded;

  /// Yerel kasa değişti mi.
  final bool changedLocal;
}

/// Klasörde başka bir kasanın dosyası var; eşitleme hiçbir şey yazmadı.
final class OtherVaultException implements Exception {
  const new();

  @override
  String toString() => 'OtherVaultException';
}

/// Senkron açılırken klasörün durumu.
sealed class FolderState {
  const new();
}

/// Senkron dosyası yok.
final class FolderEmpty extends FolderState {
  const new();
}

/// Dosyaların hepsi bu kasanın.
final class FolderSameVault extends FolderState {
  const new();
}

/// Dosyaların hepsi başka tek bir kasanın; [newest] en yeni dosyası (bu
/// telefonu o kasaya katmak için).
final class FolderOtherVault extends FolderState {
  const new(this.newest);

  final BackupFile newest;
}

/// Klasörde birden çok kasanın dosyası var.
final class FolderMixedVaults extends FolderState {
  const new();
}

/// Bir kasa oturumu boyunca bellekte tutulan bilgiler: değişmeyen dosya
/// yeniden indirilmez. Kasa kilitlenince atılır.
final class SyncCache {
  final _etags = <String, String>{};
  final _names = <String, String?>{};

  /// Bu telefonun yüklediği dosya; bir sonraki listede ETag'i öğrenilir.
  String? _uploaded;
}

/// Senkron klasörüyle bir eşitleme: indir, birleştir, kendi dosyanı yükle.
/// Tasarım: `resources/docs/senkron.md`. Kontrolcü testleri sahtesini
/// verebilsin diye `final` değil.
class SyncService {
  new({
    required this._store,
    required this._codec,
    required this._sodium,
    required this._transport,
    required this._device,
    required this._deviceName,
    required this._now,
  });

  static const _prefix = 'keykey-sync-';
  static const _suffix = '.keykey';
  static final _name = RegExp(r'^keykey-sync-([0-9a-f]{6})\.keykey$');
  static const _settingsType = 'settings';

  final VaultStore _store;
  final BackupCodec _codec;
  final SodiumSumo _sodium;
  final SyncTransport Function(SyncSettings settings) _transport;
  final String _device;
  final Future<String> Function() _deviceName;
  final DateTime Function() _now;

  String get _ownName => fileName(_device);

  /// Bir telefonun senkron dosyasının adı.
  static String fileName(String device) => '$_prefix$device$_suffix';

  /// Klasörü (yoksa oluşturup) okur ve dosyaların yalnızca şifresiz üst
  /// bilgisine bakar. Okunamayan dosyalar sayılmaz.
  ///
  /// [vaultId] `null` ise (kasası olmayan yeni telefon) tek kasalı bir klasör
  /// [FolderOtherVault] olarak, en yeni dosyasıyla döner.
  Future<FolderState> inspect(SyncSettings settings, Uint8List? vaultId) async {
    final transport = _transport(settings);
    await transport.ensureFolder();
    final files = [
      for (final file in await transport.list())
        if (_name.hasMatch(file.name)) file,
    ];
    final ours = <BackupFile>[];
    final others = <(RemoteFile, BackupFile)>[];
    for (final remote in files) {
      final BackupFile file;
      try {
        file = _codec.parse(await transport.read(remote.name));
      } on InvalidBackupException {
        continue;
      }
      if (vaultId != null && _sameBytes(file.header.vaultId, vaultId)) {
        ours.add(file);
      } else {
        others.add((remote, file));
      }
    }
    if (others.isEmpty) {
      return ours.isEmpty ? const FolderEmpty() : const FolderSameVault();
    }
    final otherIds = {
      for (final (_, f) in others) base64.encode(f.header.vaultId),
    };
    if (ours.isNotEmpty || otherIds.length > 1) {
      return const FolderMixedVaults();
    }
    others.sort((a, b) {
      final at = a.$1.modified;
      final bt = b.$1.modified;
      if (at != null && bt != null && at != bt) return at.compareTo(bt);
      if (at != bt) return at == null ? -1 : 1;
      return a.$1.name.compareTo(b.$1.name);
    });
    return FolderOtherVault(others.last.$2);
  }

  /// Bir eşitleme. Okuma ya da açma sırasında hata olursa kasa değişmez;
  /// klasörde başka kasanın dosyası varsa [OtherVaultException]. Birleşme
  /// yazıldıktan sonra bir hata çıkarsa kasa birleşmiş kalır; [onLocalChanged]
  /// birleştirme yazılır yazılmaz çağrıldığı için denetleyici listeleri
  /// yenileyebilir, sonuç dönmediği için son özet değişmez ve sonraki
  /// eşitleme yeniden yükler.
  Future<SyncResult> sync(
    VaultSession session,
    SyncSettings settings, {
    SyncCache? cache,
    void Function(List<SyncIssue> issues)? onLocalChanged,
  }) async {
    final memory = cache ?? SyncCache();
    final transport = _transport(settings);
    final all = await transport.list();
    final marks = SyncMarks(store: _store, session: session, sodium: _sodium);
    final enabledAt = await marks.readEnabledAt();
    await _checkStop(transport, session, all, enabledAt);
    final listed = [
      for (final file in all)
        if (_name.hasMatch(file.name)) file,
    ]..sort((a, b) => a.name.compareTo(b.name));

    // İndirme: değişmeyen dosya ve bu telefonun az önce yüklediği atlanır.
    final issues = <SyncIssue>[];
    final downloaded = <(RemoteFile, BackupFile)>[];
    for (final remote in listed) {
      if (remote.name == memory._uploaded && remote.etag != null) {
        memory._etags[remote.name] = remote.etag!;
        memory._uploaded = null;
        continue;
      }
      final etag = remote.etag;
      if (etag != null && memory._etags[remote.name] == etag) continue;
      final device = _deviceOf(remote.name);
      final Uint8List bytes;
      try {
        bytes = await transport.read(remote.name);
      } on SyncTransportException catch (error) {
        // Listeyle okuma arasında silindi (o telefon senkronu kapattı ya da
        // kaldırıldı); tur bu yüzden düşmez.
        if (error.kind == SyncFailureKind.notFound) continue;
        rethrow;
      }
      try {
        downloaded.add((remote, _codec.parse(bytes)));
      } on NewerBackupException {
        issues.add(NewerApp(device));
      } on InvalidBackupException {
        issues.add(UnreadableDevice(device));
      }
    }
    final vaultId = session.header.vaultId;
    if (downloaded.any((d) => !_sameBytes(d.$2.header.vaultId, vaultId))) {
      throw const OtherVaultException();
    }

    final sources = <SyncSource>[];
    for (final (remote, file) in downloaded) {
      final device = _deviceOf(remote.name);
      final BackupContents contents;
      try {
        contents = await _codec.open(file, session.vaultKey);
      } on NewerBackupException {
        issues.add(NewerApp(device));
        continue;
      } on InvalidBackupException {
        issues.add(UnreadableDevice(device));
        continue;
      } on CryptoException {
        issues.add(UnreadableDevice(device));
        continue;
      }
      final info = contents.sync;
      if (info == null || info.device != device) {
        issues.add(UnreadableDevice(device));
        continue;
      }
      sources.add(
        SyncSource(
          device: device,
          deviceName: info.deviceName,
          header: file.header,
          contents: contents,
          modified: remote.modified,
        ),
      );
    }

    // Okuma, birleştirme, yazma ve birleşmiş halin okunması tek işlemde:
    // arada kaydedilen bir değişiklik eski bir plana ezilmez, yerine başka
    // kasa konmuşsa yazılmaz. Üst bilgi ile yuva zamanları da aynı anın
    // görüntüsüdür; araya giren parola değişikliği eski yuvayı yeni zamanla
    // yükletmez. Oturumun üst bilgisi de işlem içinde güncellenir, böylece
    // sonra biten bir parola değişikliğinin yazdığını ezmez.
    final (state, plan) = await _store.transaction(() async {
      final local = await _localState(session);
      final plan = SyncMerger(
        cipher: session.records,
        now: _now(),
      ).merge(local, sources);
      if (plan.isEmpty) {
        session.header = local.header;
        return (local, plan);
      }
      await _store.applyChanges(plan.changes);
      final merged = await _localState(session);
      session.header = merged.header;
      return (merged, plan);
    });
    if (!plan.isEmpty) onLocalChanged?.call(List.unmodifiable(plan.issues));
    issues.addAll(plan.issues);

    // Sorunsuz dosyalar bir dahaki eşitlemede indirilmez.
    final troubled = {for (final issue in issues) ?_issueDevice(issue)};
    for (final source in sources) {
      final name = fileName(source.device);
      memory._names[name] = source.deviceName;
      final etag = listed.firstWhere((f) => f.name == name).etag;
      if (etag != null && !troubled.contains(source.device)) {
        memory._etags[name] = etag;
      } else {
        memory._etags.remove(name);
      }
    }

    final digest = _digest(state);
    final ownListed = listed.any((f) => f.name == _ownName);
    var uploaded = false;
    final deviceName = await _deviceName();
    // Senkronun açıldığı an yoksa (1.17 öncesinde açılmış ya da sır
    // silinmiş) dosya yeniden yüklenir ve an onun zamanı olur: bundan sonra
    // yazılan notlar bu dosyayı ya da sonrakini hedefler, eskiler geçersiz.
    if (digest != settings.lastDigest || !ownListed || enabledAt == null) {
      final createdAt = _now();
      final bytes = await _codec.encode(
        header: state.header,
        vaultKey: session.vaultKey,
        records: state.records,
        createdAt: createdAt,
        sync: SyncInfo(
          device: _device,
          deviceName: deviceName.isEmpty ? null : _clip(deviceName),
          passwordChangedAt: state.times.passwordChangedAt,
          recoveryChangedAt: state.times.recoveryChangedAt,
          deleted: state.tombstones,
        ),
      );
      // İş sürerken kasa kilitlendiyse yüklemeyi başlatma.
      final _ = session.vaultKey;
      await transport.write(_ownName, bytes);
      memory
        .._uploaded = _ownName
        .._etags.remove(_ownName);
      uploaded = true;
      if (enabledAt == null) {
        try {
          await marks.writeEnabledAt(createdAt);
        } on Exception {
          // Yazılamazsa sonraki eşitleme yeniden dener.
        }
      }
    }

    final at = _now();
    return SyncResult(
      at: at,
      digest: digest,
      issues: issues,
      changedLocal: !plan.isEmpty,
      uploaded: uploaded,
      devices: [
        for (final remote in listed)
          if (remote.name != _ownName)
            SyncDevice(
              device: _deviceOf(remote.name),
              name: memory._names[remote.name],
              modified: remote.modified,
            ),
        SyncDevice(
          device: _device,
          name: deviceName,
          modified: uploaded
              ? at
              : listed.where((f) => f.name == _ownName).firstOrNull?.modified,
          self: true,
        ),
      ],
    );
  }

  /// Bu cihaza ait geçerli bir not varsa [SyncStoppedException] fırlatır.
  /// Cihaz notu da hepsi notu da geçerliyse silme isteyen uygulanır; ikisi
  /// de aynıysa cihaz notu.
  ///
  /// Not, hedeflerindeki zaman bu cihazın senkronu açtığı andan eski değilse
  /// geçerlidir; böylece sunucunun geri koyduğu eski bir not yok sayılır.
  /// Hedeflerde olmayan cihazı yalnızca hepsi notu durdurur, o da açılışından
  /// sonra yazılmışsa ve hiçbir zaman silme istemeden.
  Future<void> _checkStop(
    SyncTransport transport,
    VaultSession session,
    List<RemoteFile> files,
    DateTime? enabledAt,
  ) async {
    final ownNote = SyncStopNote.fileNameFor(_device);
    final names = {for (final file in files) file.name};
    SyncStoppedException? found;
    for (final name in [ownNote, SyncStopNote.allFileName]) {
      if (!names.contains(name)) continue;
      final Uint8List blob;
      try {
        blob = await transport.read(name);
      } on SyncTransportException catch (error) {
        if (error.kind == SyncFailureKind.notFound) continue;
        rethrow;
      }
      final cipher = SyncStopNoteCipher(
        _sodium,
        session.vaultKey,
        session.header.vaultId,
      );
      final SyncStopNote? note;
      try {
        note = cipher.open(name, blob);
      } finally {
        cipher.dispose();
      }
      if (note == null) continue;
      final target = note.targets[_device];
      final bool valid;
      if (target != null) {
        valid = enabledAt == null || !target.isBefore(enabledAt);
      } else {
        valid =
            name == SyncStopNote.allFileName &&
            (enabledAt == null || !note.at.isBefore(enabledAt));
      }
      if (!valid) continue;
      final stop = SyncStoppedException(
        note: note,
        wipe: note.wipe && target != null,
      );
      if (stop.wipe) throw stop;
      found ??= stop;
    }
    if (found != null) throw found;
  }

  /// Başka bir cihazı klasörden kaldırır: önce ona not yazar, sonra
  /// dosyasını siler. Dosyası açılamıyorsa (bozuk, daha yeni sürüm, başka
  /// kasa ya da yok) not yazılmaz, yalnızca dosya silinir. Not yazılamazsa
  /// dosyaya dokunulmaz ve hata fırlar.
  Future<RemoveOutcome> removeDevice(
    VaultSession session,
    SyncSettings settings,
    String device, {
    required bool wipe,
  }) async {
    final noteName = SyncStopNote.fileNameFor(device);
    final transport = _transport(settings);
    final name = fileName(device);
    final createdAt = await _createdAt(transport, session, name, device);
    if (createdAt == null) {
      await transport.delete(name);
      return RemoveOutcome.fileOnly;
    }
    await _writeNote(
      transport,
      session,
      noteName,
      wipe: wipe,
      targets: {device: createdAt},
    );
    await transport.delete(name);
    return RemoveOutcome.stopped;
  }

  /// Durdurulan cihaz klasörden çıkar: kendi senkron dosyasını ve kendi
  /// notunu siler. Hepsi notu kalır (öteki cihazlar da görmeli). Hatalar
  /// yutulur; kalan dosyayı sonra Kaldır, kalan notu yeniden açma siler.
  Future<void> leaveFolder(SyncSettings settings) async {
    final transport = _transport(settings);
    for (final name in [_ownName, SyncStopNote.fileNameFor(_device)]) {
      try {
        await transport.delete(name);
      } on Exception {
        continue;
      }
    }
  }

  /// Senkron yalnızca bu cihazda kapatılırken kendi dosyasını siler; not
  /// yazılmaz.
  Future<void> deleteOwnFile(SyncSettings settings) =>
      _transport(settings).delete(_ownName);

  /// Senkronu bütün cihazlarda kapatır: öteki cihazların son dosyalarının
  /// zamanıyla hepsi notunu yazar, sonra bütün senkron dosyalarını ve hepsi
  /// notunun karşıladığı cihaz notlarını siler. Hepsi notu "koru" derken
  /// bekleyen bir Kaldır+sil notu kalır; yoksa o silme isteği kaybolurdu.
  /// Hepsi notu kalır; yeniden açan cihaz onu siler.
  Future<CloseEverywhereOutcome> closeEverywhere(
    VaultSession session,
    SyncSettings settings, {
    required bool wipe,
  }) async {
    final transport = _transport(settings);
    final files = await transport.list();
    final targets = <String, DateTime>{};
    for (final file in files) {
      if (file.name == _ownName || !_name.hasMatch(file.name)) continue;
      final device = _deviceOf(file.name);
      // Okunamayan dosyanın cihazı hedeflere girmez: hepsi notunda yalnızca
      // durur, kasası silinmez. Tek bir hata bütün kapatmayı bırakmasın.
      final DateTime? createdAt;
      try {
        createdAt = await _createdAt(transport, session, file.name, device);
      } on SyncTransportException {
        continue;
      }
      if (createdAt != null) targets[device] = createdAt;
    }
    try {
      await _writeNote(
        transport,
        session,
        SyncStopNote.allFileName,
        wipe: wipe,
        targets: targets,
      );
    } on SyncTransportException {
      return const CloseEverywhereOutcome(notified: false, allDeleted: false);
    }
    var allDeleted = true;
    for (final file in files) {
      if (!_name.hasMatch(file.name) &&
          !SyncStopNote.deviceFile.hasMatch(file.name)) {
        continue;
      }
      if (!wipe &&
          SyncStopNote.deviceFile.hasMatch(file.name) &&
          await _asksWipe(transport, session, file.name)) {
        continue;
      }
      try {
        await transport.delete(file.name);
      } on SyncTransportException {
        allDeleted = false;
      }
    }
    return CloseEverywhereOutcome(notified: true, allDeleted: allDeleted);
  }

  /// Klasördeki cihaz notu açılıyor ve silme istiyor mu. Okunamayan ya da
  /// açılamayan not `false`: silinmesinde sakınca yok.
  Future<bool> _asksWipe(
    SyncTransport transport,
    VaultSession session,
    String name,
  ) async {
    final Uint8List blob;
    try {
      blob = await transport.read(name);
    } on SyncTransportException {
      return false;
    }
    final cipher = SyncStopNoteCipher(
      _sodium,
      session.vaultKey,
      session.header.vaultId,
    );
    try {
      return cipher.open(name, blob)?.wipe ?? false;
    } finally {
      cipher.dispose();
    }
  }

  /// Senkron bu cihazda yeniden açılırken bu cihazın notunu ve hepsi notunu
  /// siler. Silinemezse hata fırlar; açma yarıda kalmalıdır.
  Future<void> clearStopNotes(SyncSettings settings) async {
    final transport = _transport(settings);
    await transport.delete(SyncStopNote.fileNameFor(_device));
    await transport.delete(SyncStopNote.allFileName);
  }

  /// Bir cihazın senkron dosyasının (şifreli) oluşturulma anı; dosya yoksa,
  /// açılamıyorsa ya da başka bir cihazın içeriğini taşıyorsa `null`.
  Future<DateTime?> _createdAt(
    SyncTransport transport,
    VaultSession session,
    String name,
    String device,
  ) async {
    try {
      final file = _codec.parse(await transport.read(name));
      if (!_sameBytes(file.header.vaultId, session.header.vaultId)) {
        return null;
      }
      final contents = await _codec.open(file, session.vaultKey);
      if (contents.sync?.device != device) return null;
      return contents.createdAt;
    } on SyncTransportException catch (error) {
      if (error.kind == SyncFailureKind.notFound) return null;
      rethrow;
    } on InvalidBackupException {
      return null;
    } on CryptoException {
      return null;
    }
  }

  Future<void> _writeNote(
    SyncTransport transport,
    VaultSession session,
    String name, {
    required bool wipe,
    required Map<String, DateTime> targets,
  }) async {
    final cipher = SyncStopNoteCipher(
      _sodium,
      session.vaultKey,
      session.header.vaultId,
    );
    final Uint8List blob;
    try {
      blob = cipher.seal(
        name,
        SyncStopNote(
          by: _device,
          byName: await _deviceName(),
          at: _now(),
          wipe: wipe,
          targets: targets,
        ),
      );
    } finally {
      cipher.dispose();
    }
    await transport.write(name, blob);
  }

  /// Yerel durum diskten: üst bilgi de oturumdan değil diskten okunur, yuva
  /// zamanlarıyla birlikte. Diskteki kasa oturumun kasası değilse (geri
  /// yükleme başka bir kasa koydu) [VaultLockedException].
  Future<LocalState> _localState(VaultSession session) async {
    final header = await _store.readHeader();
    if (header == null || !_sameBytes(header.vaultId, session.header.vaultId)) {
      throw const VaultLockedException();
    }
    return LocalState(
      records: [
        for (final record in await _store.allRecords())
          if (record.type != _settingsType) record,
      ],
      tombstones: await _store.allTombstones(),
      header: header,
      times: await _store.readHeaderTimes(),
    );
  }

  /// Birleşmiş halin özeti (BLAKE2b-256, onaltılık): kayıtların kimliği,
  /// türü, `updatedAt` değeri ve şifreli verisinin özeti; silme kayıtları;
  /// üst bilgi; yuva zamanları. Hepsi sıralı ve uzunluk önekli.
  String _digest(LocalState state) {
    final out = BytesBuilder(copy: false);
    void bytes(List<int> value) {
      out
        ..add(_int(value.length))
        ..add(value);
    }

    final records = [...state.records]
      ..sort((a, b) => _compareBytes(a.id, b.id));
    out.add(_int(records.length));
    for (final record in records) {
      bytes(record.id);
      bytes(utf8.encode(record.type));
      out.add(_int(record.updatedAt.millisecondsSinceEpoch));
      bytes(_hash(record.blob));
    }
    final tombstones = [...state.tombstones]
      ..sort((a, b) => _compareBytes(a.id, b.id));
    out.add(_int(tombstones.length));
    for (final tombstone in tombstones) {
      bytes(tombstone.id);
      out.add(_int(tombstone.deletedAt.millisecondsSinceEpoch));
    }
    bytes(utf8.encode(state.header.toJsonString()));
    out
      ..add(_int(state.times.passwordChangedAt?.millisecondsSinceEpoch ?? -1))
      ..add(_int(state.times.recoveryChangedAt?.millisecondsSinceEpoch ?? -1));
    final digest = _hash(out.takeBytes());
    return [for (final byte in digest) byte.toRadixString(16).padLeft(2, '0')]
        .join();
  }

  Uint8List _hash(Uint8List message) =>
      _sodium.crypto.genericHash(message: message, outLen: 32);

  static Uint8List _int(int value) =>
      (ByteData(8)..setInt64(0, value)).buffer.asUint8List();

  static String _deviceOf(String name) => _name.firstMatch(name)!.group(1)!;

  static String? _issueDevice(SyncIssue issue) => switch (issue) {
    ClockAhead(:final device) ||
    UnreadableDevice(:final device) ||
    TypeConflict(:final device) ||
    NewerApp(:final device) ||
    SlotsDiffer(:final device) => device,
    PasswordAdopted() || RecoveryAdopted() || StoppedByDevice() => null,
  };

  static String _clip(String name) => name.length > SyncInfo.maxDeviceNameLength
      ? name.substring(0, SyncInfo.maxDeviceNameLength)
      : name;

  static bool _sameBytes(Uint8List a, Uint8List b) => _compareBytes(a, b) == 0;

  static int _compareBytes(Uint8List a, Uint8List b) {
    final length = a.length < b.length ? a.length : b.length;
    for (var i = 0; i < length; i++) {
      if (a[i] != b[i]) return a[i] - b[i];
    }
    return a.length - b.length;
  }
}
