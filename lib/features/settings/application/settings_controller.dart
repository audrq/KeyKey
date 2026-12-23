import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/generator/application/generator_preferences.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/vault/application/login_search.dart';

/// Açık oturum için depoyu kurar. Testler ve `main` doldurur.
final settingsRepositoryFactoryProvider =
    Provider<SettingsRepository Function(VaultSession)>(
      (ref) => throw UnimplementedError('Ayar deposu sağlanmadı.'),
    );

/// Kasadaki ayarlar. Kasa kilitliyken veya ayarlar okunurken `null`.
/// Gizli olmayan kutularda normal klavye; ayarlar yüklenmemişse kapalı.
final plainKeyboardProvider = Provider<bool>(
  (ref) => ref.watch(settingsControllerProvider)?.plainKeyboard ?? false,
);

final settingsControllerProvider =
    NotifierProvider<SettingsController, AppSettings?>(SettingsController.new);

/// Ayarlar denemelerden sonra diskten okunamadı; ekranlar hata ve
/// "yeniden dene" gösterir. Kasa kilitlenince temizlenir.
final settingsLoadFailedProvider = NotifierProvider<SettingsLoadFailed, bool>(
  SettingsLoadFailed.new,
);

class SettingsLoadFailed extends Notifier<bool> {
  @override
  bool build() => false;

  void markFailed() => state = true;
  void clear() => state = false;
}

class SettingsController extends Notifier<AppSettings?> {
  SettingsRepository? _repository;
  int _generation = 0;
  Future<void> _queue = Future.value();

  @override
  AppSettings? build() {
    _generation++;
    final vault = ref.read(vaultControllerProvider.notifier)
      ..addLockListener(_wipe);
    ref.onDispose(() {
      vault.removeLockListener(_wipe);
      // Süren yükleme atılmış denetleyiciye yazmasın; uygulama kapanırken
      // oturum kilit dinleyicisi çağrılmadan kapanabilir.
      _generation++;
    });

    final status = ref.watch(vaultControllerProvider);
    if (status is! VaultOpen) {
      _repository = null;
      return null;
    }
    final repository = ref.read(settingsRepositoryFactoryProvider)(
      status.session,
    );
    _repository = repository;
    unawaited(_load(repository, _generation));
    return null;
  }

  void _wipe() {
    _generation++;
    _repository = null;
    state = null;
    ref.read(settingsLoadFailedProvider.notifier).clear();
  }

  /// Geçici okuma hatasında (meşgul veritabanı, giriş/çıkış hatası) birkaç
  /// kez bekleyip yeniden dener: ayarlar yüklenmezse kilit açıkken senkron
  /// kapalı görünür ve hiçbir ayar yazılamaz. Varsayılanlara düşülmez; sonra
  /// kaydedilirse diskteki ayarları ezerdi.
  Future<void> _load(SettingsRepository repository, int generation) async {
    for (var attempt = 0; ; attempt++) {
      final AppSettings settings;
      try {
        settings = await repository.load();
      } on VaultLockedException {
        if (generation == _generation) rethrow;
        return;
      } on Exception {
        if (generation != _generation) return;
        if (attempt >= _loadRetries.length) {
          ref.read(settingsLoadFailedProvider.notifier).markFailed();
          return;
        }
        await Future<void>.delayed(_loadRetries[attempt]);
        if (generation != _generation) return;
        continue;
      }
      if (generation == _generation) {
        ref.read(settingsLoadFailedProvider.notifier).clear();
        state = settings;
      }
      return;
    }
  }

  static const _loadRetries = [
    Duration(milliseconds: 200),
    Duration(milliseconds: 800),
    Duration(seconds: 3),
  ];

  /// Ayarlar denemelerden sonra okunamadıysa yeniden dener.
  Future<void> retry() async {
    final repository = _repository;
    if (repository == null || !ref.read(settingsLoadFailedProvider)) return;
    ref.read(settingsLoadFailedProvider.notifier).clear();
    try {
      await _load(repository, _generation);
    } on VaultLockedException {
      // Okuma sürerken kilitlendi; kilit ekranı zaten geliyor.
    }
  }

  Future<void> setOtpRequireAuth({required bool value}) =>
      _update((current) => current.copyWith(otpRequireAuth: value));

  Future<void> setAutofillCopyOtp({required bool value}) =>
      _update((current) => current.copyWith(autofillCopyOtp: value));

  Future<void> setAutofillVerifySites({required bool value}) =>
      _update((current) => current.copyWith(autofillVerifySites: value));

  /// Başarılı bir yedeğin zamanını yazar.
  Future<void> recordBackup(DateTime at) =>
      _update((current) => current.copyWith(lastBackupAt: at));

  /// Yedek hatırlatıcısını [until] anına kadar susturur.
  Future<void> snoozeBackupReminder(DateTime until) =>
      _update((current) => current.copyWith(backupReminderSnoozedUntil: until));

  Future<void> setVaultSort(LoginSort sort) =>
      _update((current) => current.copyWith(vaultSort: sort));

  /// Üreticinin son kullanılan seçenekleri; üretilen parola değil.
  Future<void> setGenerator(GeneratorPreferences generator) =>
      _update((current) => current.copyWith(generator: generator));

  Future<void> setBackgroundLock(BackgroundLock lock) =>
      _update((current) => current.copyWith(backgroundLock: lock));

  Future<void> setPlainKeyboard({required bool value}) =>
      _update((current) => current.copyWith(plainKeyboard: value));

  /// Otomatik yedeğin klasörü; `null` kapatır. Ayar kaydının okuyamayacağı
  /// bir adres [FormatException] fırlatır: yazılsaydı kaydın tamamı
  /// okunamaz olurdu.
  Future<void> setAutoBackupFolder(AutoBackupFolder? folder) async {
    if (folder != null && AutoBackupFolder.tryParse(folder.toJson()) == null) {
      throw const FormatException('Geçersiz otomatik yedek klasörü.');
    }
    await _update((current) => current.withAutoBackupFolder(folder));
  }

  /// Senkron bilgileri; `null` senkronu kapatır.
  Future<void> setSync(SyncSettings? sync) =>
      _update((current) => current.withSync(sync));

  /// Başarılı bir eşitlemenin zamanını ve yüklenen halin özetini yazar.
  /// Senkron bu arada kapatıldıysa bir şey yazmaz.
  Future<void> recordSync(DateTime at, String digest) => _update((current) {
    final sync = current.sync;
    return sync == null
        ? current
        : current.withSync(sync.withLastSync(at, digest));
  });

  /// Değişiklikler sırayla yazılır ve her biri sırası geldiğindeki güncel
  /// ayarlara uygulanır; arka planda yazılan son yedek zamanı, kullanıcının
  /// o sırada yaptığı bir değişikliği ezmez.
  Future<void> _update(AppSettings Function(AppSettings) change) {
    final repository = _repository;
    if (repository == null || state == null) {
      return Future.error(const VaultLockedException());
    }
    final run = _queue.then((_) async {
      final current = state;
      if (!identical(_repository, repository) || current == null) {
        throw const VaultLockedException();
      }
      final written = await repository.save(current, change: change);
      if (identical(_repository, repository)) state = written;
    });
    _queue = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }
}
