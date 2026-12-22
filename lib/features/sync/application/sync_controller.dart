import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/drive_auth.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/backup/application/auto_backup_controller.dart';
import 'package:keykey/features/lock/application/lock_notice.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/remote_wipe_notice_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';

/// Senkronun bu oturumdaki durumu. Kasa kilitlenince sıfırlanır.
final class SyncStatus {
  const new({
    this.enabled = false,
    this.running = false,
    this.lastSyncAt,
    this.failure,
    this.otherVault = false,
    this.issues = const [],
    this.devices = const [],
  });

  /// Senkron açık mı (ayar kaydında bilgileri var mı).
  final bool enabled;

  /// Bir eşitleme sürüyor mu.
  final bool running;

  /// Son başarılı eşitleme.
  final DateTime? lastSyncAt;

  /// Son eşitlemenin hatası; başarıda `null`.
  final SyncFailureKind? failure;

  /// Klasörde başka bir kasanın dosyası çıktı; eşitleme bir şey yazmadı.
  final bool otherVault;

  /// Son başarılı eşitlemenin bildirdikleri.
  final List<SyncIssue> issues;
  final List<SyncDevice> devices;

  SyncStatus copyWith({bool? enabled, bool? running}) => SyncStatus(
    enabled: enabled ?? this.enabled,
    running: running ?? this.running,
    lastSyncAt: lastSyncAt,
    failure: failure,
    otherVault: otherVault,
    issues: issues,
    devices: devices,
  );
}

/// Son değişiklikten sonra eşitleme için beklenen süre.
final syncDelayProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 5),
);

/// Uygulama öne gelince, son eşitlemeden bu kadar geçtiyse yeniden eşitlenir.
final syncResumeGapProvider = Provider<Duration>(
  (ref) => const Duration(seconds: 60),
);

/// Eşitlemenin saati; testler sabitler.
final syncClockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

/// `main` doldurur, testler sahtesini verir.
final syncServiceProvider = Provider<SyncService>(
  (ref) => throw UnimplementedError('Senkron servisi sağlanmadı.'),
);

final syncControllerProvider = NotifierProvider<SyncController, SyncStatus>(
  SyncController.new,
);

/// Ne zaman eşitleneceğine karar verir. Tasarım: `resources/docs/senkron.md`,
/// "Ne zaman eşitlenir".
///
/// Yalnızca ana uygulamanın kabuğu dinler; otomatik doldurmanın ayrı
/// motorunda çalışmaz. Aynı anda tek eşitleme; sürerken gelen istekler
/// bittikten sonra tek eşitlemede karşılanır.
class SyncController extends Notifier<SyncStatus> {
  Timer? _timer;
  Future<void>? _running;
  Future<void>? _queued;

  /// Kasa her kilitlendiğinde artar; kilitten önce başlamış eşitlemenin
  /// sonucu atılır.
  int _generation = 0;

  /// Değişmeyen dosyalar yeniden indirilmesin; kilitte atılır.
  SyncCache _cache = SyncCache();

  /// Son biten eşitleme denemesi (öne gelme kuralı için).
  DateTime? _lastAttempt;

  /// Bir kez gösterilecek bildirimler: ana parola ya da kurtarma anahtarı
  /// başka telefonda değişti.
  final _notices = <SyncIssue>[];

  @override
  SyncStatus build() {
    final vault = ref.read(vaultControllerProvider.notifier)
      ..addLockListener(_onLock)
      ..addHeaderListener(_onHeaderChanged);
    ref
      ..onDispose(() {
        vault
          ..removeLockListener(_onLock)
          ..removeHeaderListener(_onHeaderChanged);
        _timer?.cancel();
        _generation++;
      })
      // Ayarlar kasa açılınca yüklenir: ilk eşitleme burada.
      ..listen(settingsControllerProvider, (previous, next) {
        final enabled = next?.sync != null;
        if (state.enabled != enabled) state = state.copyWith(enabled: enabled);
        if (previous == null && next != null && enabled) {
          unawaited(_request());
        }
      })
      // Yalnızca yüklenmiş bir listenin değişmesi tetikler; kasa açılırken
      // listelerin ilk yüklenmesi tetiklemez.
      ..listen(loginsControllerProvider, (previous, _) {
        if (previous is LoginsLoaded) onRecordsChanged();
      })
      ..listen(otpsControllerProvider, (previous, _) {
        if (previous is OtpsLoaded) onRecordsChanged();
      })
      ..listen(cardsControllerProvider, (previous, _) {
        if (previous is RecordsLoaded) onRecordsChanged();
      })
      ..listen(notesControllerProvider, (previous, _) {
        if (previous is RecordsLoaded) onRecordsChanged();
      });
    return SyncStatus(
      enabled: ref.read(settingsControllerProvider)?.sync != null,
    );
  }

  bool get _enabled => ref.read(settingsControllerProvider)?.sync != null;

  /// Şimdi eşitler; bitince durumu döndürür. Senkron kapalıysa hemen döner.
  Future<SyncStatus> syncNow() async {
    if (_enabled) await _request();
    return state;
  }

  /// Bir kayıt değişti: peş peşe değişiklikler tek eşitlemede, son
  /// değişiklikten [syncDelayProvider] sonra.
  void onRecordsChanged() {
    _timer?.cancel();
    _timer = null;
    if (!_enabled) return;
    _timer = Timer(ref.read(syncDelayProvider), () {
      _timer = null;
      unawaited(_request());
    });
  }

  /// Uygulama öne geldi: son eşitlemeden [syncResumeGapProvider] geçtiyse
  /// eşitler.
  void onResumed() {
    if (!_enabled || ref.read(vaultControllerProvider) is! VaultOpen) return;
    final last = _lastAttempt;
    final now = ref.read(syncClockProvider)();
    if (last != null &&
        now.difference(last) < ref.read(syncResumeGapProvider)) {
      return;
    }
    unawaited(_request());
  }

  /// Bekleyen ve süren eşitlemeler bitene kadar bekler; zamanlanmışı iptal
  /// eder. Senkron kapatılırken ayar silindikten sonra çağrılır: süren
  /// eşitleme kendi dosyasını yükleyebilir, dosya bundan sonra silinmeli.
  Future<void> whenIdle() async {
    _timer?.cancel();
    _timer = null;
    while (true) {
      final pending = _queued ?? _running;
      if (pending == null) return;
      await pending.then<void>((_) {}, onError: (Object _) {});
      if (identical(_queued ?? _running, pending)) return;
    }
  }

  /// Gösterilmemiş ilk bildirimi verir ve listeden çıkarır.
  SyncIssue? consumeNotice() => _notices.isEmpty ? null : _notices.removeAt(0);

  /// Eşitleme sürerken kasa kilitlendiyse, yazılmış olabilecek yuvalar kilit
  /// ekranına geçer.
  void _afterLock(int generation) {
    if (generation == _generation || !ref.mounted) return;
    unawaited(ref.read(vaultControllerProvider.notifier).refreshLockedHeader());
  }

  /// Ana parola ya da kurtarma anahtarı değişti: beklemeden eşitlenir.
  void _onHeaderChanged() {
    if (_enabled) unawaited(_request());
  }

  void _onLock() {
    _generation++;
    _timer?.cancel();
    _timer = null;
    _cache = SyncCache();
    _lastAttempt = null;
    _notices.clear();
    state = const SyncStatus();
  }

  /// Süren bir eşitleme yoksa başlatır; varsa bittikten sonra bir tane
  /// daha kurar (en çok bir tane bekler).
  Future<void> _request() {
    final queued = _queued;
    if (queued != null) return queued;
    final running = _running;
    if (running == null) return _start();
    // Önceki çalışma beklenmedik biçimde düşse de kuyruk ilerler; yoksa
    // _queued hiç temizlenmez ve senkron oturum boyunca durur.
    final next = running.then<void>((_) {}, onError: (Object _) {}).then((_) {
      _queued = null;
      return _start();
    });
    _queued = next;
    return next;
  }

  Future<void> _start() {
    final run = _run();
    _running = run;
    unawaited(
      run.whenComplete(() {
        if (identical(_running, run)) _running = null;
      }),
    );
    return run;
  }

  /// Bir eşitleme. Hata fırlatmaz; sonucu durumda.
  Future<void> _run() async {
    final generation = _generation;
    final vault = ref.read(vaultControllerProvider);
    final sync = ref.read(settingsControllerProvider)?.sync;
    if (vault is! VaultOpen || sync == null) return;
    state = state.copyWith(running: true);
    var localChanged = false;
    var localIssues = const <SyncIssue>[];
    final SyncResult result;
    try {
      result = await ref
          .read(syncServiceProvider)
          .sync(
            vault.session,
            sync,
            cache: _cache,
            onLocalChanged: (issues) {
              localChanged = true;
              localIssues = issues;
            },
          );
    } on VaultLockedException {
      _afterLock(generation);
      return;
    } on OtherVaultException {
      _finish(
        generation,
        failure: null,
        otherVault: true,
        localChanged: localChanged,
        localIssues: localIssues,
      );
      return;
    } on SyncStoppedException catch (stop) {
      await _applyStop(generation, vault.session, sync, stop);
      return;
    } on SyncTransportException catch (error) {
      _finish(
        generation,
        failure: error.kind,
        localChanged: localChanged,
        localIssues: localIssues,
      );
      return;
    } on Object {
      // Veritabanı, kodlayıcı ya da beklenmeyen yanıt: sessiz kalmasın.
      _finish(
        generation,
        failure: SyncFailureKind.badResponse,
        localChanged: localChanged,
        localIssues: localIssues,
      );
      return;
    }
    if (generation != _generation) {
      _afterLock(generation);
      return;
    }
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .recordSync(result.at, result.digest);
    } on VaultLockedException {
      return;
    } on Exception {
      // Ayar kaydı yazılamadı (dolu disk, meşgul veritabanı). Eşitleme yine
      // de oldu; sonraki eşitleme özeti yeniden hesaplar.
    }
    if (generation != _generation) return;
    if (localChanged || result.changedLocal) {
      _applyLocalChange(result.issues);
    } else {
      _addNotices(result.issues);
    }
    _lastAttempt = ref.read(syncClockProvider)();
    state = SyncStatus(
      enabled: _enabled,
      lastSyncAt: result.at,
      issues: result.issues,
      devices: result.devices,
    );
  }

  /// Başka bir cihaz bu cihazı durdurdu: ayar silinir, cihaz klasörden çıkar,
  /// Drive izni bu cihazda unutulur, neden söylenir. Silme istendiyse kasa
  /// silinir. Kasa kilitlendiyse hiçbir şey yapılmaz; not klasörde kaldığı
  /// için sonraki açılışta yine durur. Tasarım:
  /// resources/docs/senkron-durdurma.md.
  Future<void> _applyStop(
    int generation,
    VaultSession session,
    SyncSettings sync,
    SyncStoppedException stop,
  ) async {
    if (generation != _generation) {
      _afterLock(generation);
      return;
    }
    if (stop.wipe) {
      await _wipe(sync);
      return;
    }
    final note = stop.note;
    try {
      await ref
          .read(syncMarksProvider)(session)
          .writeStopped(
            SyncStopped(by: note.by, byName: note.byName, at: note.at),
          );
    } on Object {
      // Bilgi kutusu gösterilemez; durma yine uygulanır.
    }
    try {
      await ref.read(settingsControllerProvider.notifier).setSync(null);
    } on VaultLockedException {
      return;
    } on Exception {
      _finish(generation, failure: SyncFailureKind.badResponse);
      return;
    }
    await ref.read(syncServiceProvider).leaveFolder(sync);
    await _forgetDrive(sync);
    if (generation != _generation || !ref.mounted) return;
    _notices.add(StoppedByDevice(note.byName ?? note.by));
    _lastAttempt = ref.read(syncClockProvider)();
    state = const SyncStatus();
  }

  /// Kasayı siler. Kendi senkron dosyası önce silinir (Windows'ta Drive izni
  /// kasada, kasa gidince erişilemez); not ise kasa silindikten sonra: silme
  /// başarısız olursa ayar ve not yerinde kalır, sonraki eşitleme yeniden
  /// dener.
  Future<void> _wipe(SyncSettings sync) async {
    final service = ref.read(syncServiceProvider);
    final driveAuth = ref.read(driveAuthProvider);
    try {
      await service.deleteOwnFile(sync);
    } on Exception {
      // Dosya kalır; Kaldır onu sonra siler.
    }
    // Bayrak önce: kurulum ekranı nedenini söylesin.
    final notice = ref.read(remoteWipeNoticeProvider.notifier);
    await notice.show();
    try {
      await ref.read(vaultControllerProvider.notifier).erase();
    } on Exception {
      await notice.dismiss();
      // Silme önce oturumu kapattı; kilit ekranı nedenini söylesin.
      if (ref.mounted) ref.read(lockNoticeProvider.notifier).show();
      return;
    }
    await service.leaveFolder(sync);
    if (sync is DriveSyncSettings) {
      try {
        await driveAuth.forget(sync.account);
      } on Exception {
        // İzin bu cihazda kalır; kasa olmadığı için kullanılmaz.
      }
    }
  }

  Future<void> _forgetDrive(SyncSettings sync) async {
    if (sync is! DriveSyncSettings) return;
    try {
      await ref.read(driveAuthProvider).forget(sync.account);
    } on Exception {
      // İzin bu cihazda kalır; senkron kapalı olduğu için kullanılmaz.
    }
  }

  /// Yerel birleştirme yazıldığında listeleri yeniler, otomatik yedek ister
  /// ve benimsenen yuva bildirimlerini kuyruğa alır. Bir eşitlemede en çok
  /// bir kez çağrılır.
  void _applyLocalChange(List<SyncIssue> issues) {
    // Gelen kayıtlar öteki telefonun eski zamanlarını taşır, silmeler de
    // eski olabilir; otomatik yedeğin değişiklik ölçütü bunları görmez.
    unawaited(ref.read(autoBackupControllerProvider.notifier).backUpNow());
    unawaited(ref.read(loginsControllerProvider.notifier).reload());
    ref
      ..invalidate(otpsControllerProvider)
      ..invalidate(cardsControllerProvider)
      ..invalidate(notesControllerProvider);
    _addNotices(issues);
  }

  void _addNotices(List<SyncIssue> issues) {
    _notices.addAll(
      issues.where(
        (issue) => issue is PasswordAdopted || issue is RecoveryAdopted,
      ),
    );
  }

  void _finish(
    int generation, {
    required SyncFailureKind? failure,
    bool otherVault = false,
    bool localChanged = false,
    List<SyncIssue> localIssues = const [],
  }) {
    if (generation != _generation) {
      _afterLock(generation);
      return;
    }
    if (localChanged) _applyLocalChange(localIssues);
    _lastAttempt = ref.read(syncClockProvider)();
    state = SyncStatus(
      enabled: _enabled,
      lastSyncAt: state.lastSyncAt,
      failure: failure,
      otherVault: otherVault,
      issues: state.issues,
      devices: state.devices,
    );
  }
}
