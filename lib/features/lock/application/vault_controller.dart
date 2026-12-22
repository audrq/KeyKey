import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/crypto/vault_header.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/core/vault/vault_service.dart';
import 'package:keykey/core/vault/vault_session.dart';

/// Kasanın uygulama içindeki durumu.
sealed class VaultStatus {
  const new();
}

/// Henüz kasa yok, kurulum gerekiyor.
final class VaultNotSetUp extends VaultStatus {
  const new();
}

/// Kasa var ama anahtarlar bellekte değil.
final class VaultLocked extends VaultStatus {
  const new(this.header);

  final VaultHeader header;
}

/// Kasa açık.
final class VaultOpen extends VaultStatus {
  const new(this.session);

  final VaultSession session;
}

/// Kurtarma anahtarıyla girildi, yeni parola belirlenmeden devam edilemez.
final class VaultRecovering extends VaultStatus {
  const new(this.session);

  final VaultSession session;
}

/// Kasa dosyası bozuk veya daha yeni bir sürüme ait. Dosyaya dokunulmaz.
final class VaultUnavailable extends VaultStatus {
  const new({this.transient = false});

  /// Dosya bozuk değil, şu an erişilemedi (meşgul, dolu disk, salt okunur).
  /// Hata ekranı depolamayı temizlemeyi önermez.
  final bool transient;
}

/// Uygulama başlarken `main` tarafından doldurulur.
final vaultServiceProvider = Provider<VaultService>(
  (ref) => throw UnimplementedError('VaultService sağlanmadı.'),
);

/// Uygulama başlarken `main` tarafından doldurulur.
final initialVaultStatusProvider = Provider<VaultStatus>(
  (ref) => throw UnimplementedError('Başlangıç durumu sağlanmadı.'),
);

final vaultControllerProvider = NotifierProvider<VaultController, VaultStatus>(
  VaultController.new,
);

/// Ekranların kasayla konuştuğu tek yer.
class VaultController extends Notifier<VaultStatus> {
  /// Her kilit isteğinde artar. Argon2id sürerken uygulama arka plana geçerse,
  /// işlem sonradan bitse bile kasa açılmasın diye karşılaştırılır.
  int _lockGeneration = 0;

  /// Her kurulum başlangıcında ya da iptalinde artar. Argon2id sürerken
  /// `cancelSetup` veya yeni bir `prepareVault` çağrılırsa eski sonuç
  /// bellekte kalmasın diye karşılaştırılır.
  int _setupGeneration = 0;

  PendingVault? _pending;

  /// Açık oturum. `onDispose` içinde `state` okunamadığı için ayrıca tutulur.
  VaultSession? _session;

  final Set<void Function()> _lockListeners = {};
  final Set<void Function()> _headerListeners = {};

  VaultService get _service => ref.read(vaultServiceProvider);

  /// Kilitlenirken eşzamanlı çağrılır.
  ///
  /// Çözülmüş veri tutanlar bunu kullanmalıdır: Riverpod bağımlıları sonraki
  /// karede yeniler, uygulama arka plandayken ise kare çizilmez. Yalnızca
  /// `ref.watch` kullanan bir durum kilitten sonra da bellekte kalırdı.
  void addLockListener(void Function() listener) =>
      _lockListeners.add(listener);

  void removeLockListener(void Function() listener) =>
      _lockListeners.remove(listener);

  /// Kasa açıkken ana parola ya da kurtarma anahtarı değişip üst bilgi
  /// diske yazılınca çağrılır (senkron hemen yükler; eski parolayla açılan
  /// dosya sunucuda beklemesin).
  void addHeaderListener(void Function() listener) =>
      _headerListeners.add(listener);

  void removeHeaderListener(void Function() listener) =>
      _headerListeners.remove(listener);

  void _headerChanged() {
    for (final listener in _headerListeners.toList()) {
      listener();
    }
  }

  @override
  VaultStatus build() {
    final initial = ref.watch(initialVaultStatusProvider);
    _session = switch (initial) {
      VaultOpen(:final session) || VaultRecovering(:final session) => session,
      VaultNotSetUp() || VaultLocked() || VaultUnavailable() => null,
    };
    ref.onDispose(() {
      _session?.dispose();
      _session = null;
      cancelSetup();
    });
    return initial;
  }

  /// Kasayı bellekte oluşturur ve gösterilecek kurtarma anahtarını döndürür.
  ///
  /// İşlem sürerken [cancelSetup] ya da yeni bir [prepareVault] çağrılırsa
  /// oluşan kasa silinir ve `null` döner.
  Future<String?> prepareVault(String password) async {
    cancelSetup();
    final generation = _setupGeneration;
    final PendingVault pending;
    try {
      pending = await _service.prepareVault(password);
    } on Object {
      if (generation == _setupGeneration) rethrow;
      return null;
    }
    if (generation != _setupGeneration) {
      pending.dispose();
      return null;
    }
    _pending = pending;
    return pending.recoveryKeyText;
  }

  /// Yazılan kurtarma anahtarı doğruysa kasayı kurar ve açar.
  ///
  /// Anahtar yanlışsa hata fırlatır, oluşturulan kasa beklemeye devam eder.
  Future<void> confirmSetup(String typedRecoveryKey) async {
    final pending = _pending;
    if (pending == null) throw StateError('Hazırlanmış kasa yok.');
    final generation = _lockGeneration;
    // İşlem sürerken ekran kapanırsa cancelSetup anahtarı silmesin.
    _pending = null;
    final VaultSession session;
    try {
      session = await _service.confirmRecoveryKey(pending, typedRecoveryKey);
    } on Object {
      _pending = pending;
      rethrow;
    }
    if (generation == _lockGeneration) {
      _session = session;
      state = VaultOpen(session);
    } else {
      // Kasa diske yazıldı ama uygulama bu sırada arka plana geçti.
      state = VaultLocked(session.header);
      session.dispose();
    }
  }

  /// Kullanıcı kurulumdan vazgeçti. Diskte zaten bir şey yok.
  void cancelSetup() {
    _setupGeneration++;
    _pending?.dispose();
    _pending = null;
  }

  Future<Duration> remainingWait() => _service.remainingWait();

  Future<PasswordAttempt> unlockWithPassword(String password) async {
    final status = state;
    if (status is! VaultLocked) throw StateError('Kasa kilitli değil.');

    final generation = _lockGeneration;
    final outcome = await _service.unlockWithPassword(status.header, password);
    final session = outcome.session;
    if (session != null) _adopt(session, generation);
    return outcome.attempt;
  }

  /// Beklerken açılan oturumu kasa hâlâ kilitliyse alır, değilse siler.
  /// Windows Hello penceresi kipli değil: Hello beklerken kasa parolayla
  /// açılmış ya da kurtarmaya geçmiş olabilir; o oturum ezilmez.
  void _adopt(VaultSession session, int generation) {
    if (generation == _lockGeneration && state is VaultLocked) {
      _session = session;
      state = VaultOpen(session);
    } else {
      session.dispose();
    }
  }

  /// Geçersizse hata fırlatır. Başarılıysa yeni parola belirlenmesi gerekir.
  void unlockWithRecoveryKey(String text) {
    final status = state;
    if (status is! VaultLocked) throw StateError('Kasa kilitli değil.');
    final session = _service.unlockWithRecoveryKey(status.header, text);
    _session = session;
    state = VaultRecovering(session);
  }

  /// Kurtarma anahtarıyla girdikten sonra yeni parolayı belirler.
  Future<void> setNewPassword(String password) async {
    final status = state;
    if (status is! VaultRecovering) throw StateError('Kurtarma sürmüyor.');
    final generation = _lockGeneration;
    try {
      await _service.setNewPassword(status.session, password);
    } on Object {
      // Kilit anahtarı işlem sürerken sildiyse sonuç önemsizdir: kasa kilitli.
      if (generation == _lockGeneration) rethrow;
    }
    if (generation == _lockGeneration) {
      state = VaultOpen(status.session);
    } else {
      _syncLockedHeader(status.session);
    }
  }

  Future<PasswordAttempt> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final status = state;
    if (status is! VaultOpen) throw StateError('Kasa açık değil.');
    final generation = _lockGeneration;
    try {
      final attempt = await _service.changePassword(
        status.session,
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
      if (attempt is PasswordAccepted && generation == _lockGeneration) {
        _headerChanged();
      }
      return attempt;
    } on Object {
      if (generation == _lockGeneration) rethrow;
      return const PasswordInterrupted();
    } finally {
      if (generation != _lockGeneration) _syncLockedHeader(status.session);
    }
  }

  /// Ana parolayı doğrulayıp yeni bir kurtarma anahtarı hazırlar; diske bir
  /// şey yazmaz. Bu sırada kasa kilitlenirse [PasswordInterrupted] döner.
  Future<(PasswordAttempt, PendingRecoveryKey?)> prepareNewRecoveryKey(
    String currentPassword,
  ) async {
    final status = state;
    if (status is! VaultOpen) throw StateError('Kasa açık değil.');
    final generation = _lockGeneration;
    try {
      final result = await _service.prepareNewRecoveryKey(
        status.session,
        currentPassword,
      );
      if (generation != _lockGeneration) {
        return (const PasswordInterrupted(), null);
      }
      return result;
    } on Object {
      if (generation == _lockGeneration) rethrow;
      return (const PasswordInterrupted(), null);
    }
  }

  /// Yazılan anahtar doğruysa yeni kurtarma anahtarını yazar. Kasa
  /// kilitliyse [VaultLockedException]. Yazarken kilitlenirse kilit ekranı
  /// diskteki yeni üst bilgiyle açılır.
  Future<void> confirmNewRecoveryKey(
    PendingRecoveryKey pending,
    String typedRecoveryKey,
  ) async {
    final status = state;
    if (status is! VaultOpen) throw const VaultLockedException();
    final generation = _lockGeneration;
    try {
      await _service.confirmNewRecoveryKey(
        status.session,
        pending,
        typedRecoveryKey,
      );
      if (generation == _lockGeneration) _headerChanged();
    } finally {
      if (generation != _lockGeneration) _syncLockedHeader(status.session);
    }
  }

  Future<BiometricSupport> biometricSupport() => _service.biometricSupport();

  Future<bool> isBiometricEnabled() => _service.isBiometricEnabled();

  Future<bool> isBiometricUsable() => _service.isBiometricUsable();

  Future<void> disableBiometric() => _service.disableBiometric();

  Future<BiometricOutcome<void>> enableBiometric(BiometricTexts texts) {
    final status = state;
    if (status is! VaultOpen) throw StateError('Kasa açık değil.');
    return _service.enableBiometric(status.session, texts);
  }

  /// [onVerified], parmak izi kabul edilip kasa anahtarı çözüldükten sonra,
  /// kasa açılmadan önce beklenir: kilit ekranı kadranı bu arada döndürür.
  /// Beklerken kasa başka yoldan açılır ya da kilitlenirse oturum silinir.
  Future<BiometricOutcome<void>> unlockWithBiometric(
    BiometricTexts texts, {
    Future<void> Function()? onVerified,
  }) async {
    final status = state;
    if (status is! VaultLocked) throw StateError('Kasa kilitli değil.');

    final generation = _lockGeneration;
    final outcome = await _service.unlockWithBiometric(status.header, texts);
    switch (outcome) {
      case BiometricSuccess(value: final session):
        if (onVerified != null) {
          try {
            await onVerified();
          } on Object {
            // Süs; hatası kasanın açılmasını engellemez.
          }
        }
        _adopt(session, generation);
        return const BiometricSuccess(null);
      case BiometricCancelled():
        return const BiometricCancelled();
      case BiometricLockedOut():
        return const BiometricLockedOut();
      case BiometricInvalidated():
        return const BiometricInvalidated();
      case BiometricFailed():
        return const BiometricFailed();
    }
  }

  /// Kasa açıkken kullanıcının ana parolayı bildiğini doğrular, kasanın
  /// durumunu değiştirmez. Örneğin 2FA kodlarını göstermeden önce.
  ///
  /// Kilit ekranındaki yolun aynısıdır: hatalı denemeler aynı sayaca eklenir
  /// ve aynı bekleme uygulanır, yani bu pencere parola denemek için
  /// kullanılamaz.
  Future<PasswordAttempt> confirmPassword(String password) async {
    final status = state;
    if (status is! VaultOpen) throw const VaultLockedException();
    final outcome = await _service.unlockWithPassword(
      status.session.header,
      password,
    );
    outcome.session?.dispose();
    return outcome.attempt;
  }

  /// Kasa açıkken parmak iziyle doğrular. Keystore anahtarı kasa anahtarını
  /// gerçekten açmalıdır; yalnızca "doğrulandı" cevabına güvenilmez.
  Future<BiometricOutcome<void>> confirmBiometric(BiometricTexts texts) async {
    final status = state;
    if (status is! VaultOpen) throw const VaultLockedException();
    final outcome = await _service.unlockWithBiometric(
      status.session.header,
      texts,
    );
    switch (outcome) {
      case BiometricSuccess(value: final session):
        session.dispose();
        return const BiometricSuccess(null);
      case BiometricCancelled():
        return const BiometricCancelled();
      case BiometricLockedOut():
        return const BiometricLockedOut();
      case BiometricInvalidated():
        return const BiometricInvalidated();
      case BiometricFailed():
        return const BiometricFailed();
    }
  }

  /// Yedekten kurulan kasayı açık hale getirir. Yalnızca kasa kurulu değilken
  /// çağrılır; değilse oturumu siler ve [StateError] fırlatır.
  void openRestored(VaultSession session) {
    if (state is! VaultNotSetUp) {
      session.dispose();
      throw StateError('Kasa zaten kurulu.');
    }
    cancelSetup();
    _session = session;
    state = VaultOpen(session);
  }

  /// Senkron kasasına katılınca kasa anahtarı değişir: süren işler kilit
  /// dinleyicileriyle bırakılır, eski oturum kapanır ve kasa [session] ile
  /// açık kalır (kilit ekranına gidilmez). Kasa açık değilse oturumu siler
  /// ve [StateError] fırlatır.
  void replaceSession(VaultSession session) {
    final old = _session;
    if (state is! VaultOpen || old == null) {
      session.dispose();
      throw StateError('Kasa açık değil.');
    }
    _lockGeneration++;
    for (final listener in _lockListeners.toList()) {
      listener();
    }
    _session = session;
    state = VaultOpen(session);
    old.dispose();
  }

  /// Başka bir cihaz kasanın silinmesini istedi: süren işler kilit
  /// dinleyicileriyle bırakılır, oturum kapanır, kasa tek işlemde silinir ve
  /// kurulum ekranına dönülür. Silme hata verirse kasa kilitli kalır (veri
  /// yerinde) ve hata fırlar. Tasarım: resources/docs/senkron-durdurma.md.
  Future<void> erase() async {
    lock();
    await _service.eraseVault();
    state = const VaultNotSetUp();
  }

  /// Kasa yedekle değiştirildikten sonra kilitler. Kasa artık yedeğin üst
  /// bilgisiyle, yani yedeğin ana parolasıyla açılır.
  void lockReplaced(VaultHeader header) {
    lock();
    state = VaultLocked(header);
  }

  /// Anahtarları bellekten siler. Kasa zaten kilitliyse de sürmekte olan bir
  /// açma işleminin sonucunu geçersiz kılar.
  void lock() {
    _lockGeneration++;
    for (final listener in _lockListeners.toList()) {
      listener();
    }
    final session = _session;
    if (session == null) return;
    _session = null;
    state = VaultLocked(session.header);
    session.dispose();
  }

  /// Parola yazılırken kilitlendiyse kilit durumu yeni üst bilgiyi tutmalı,
  /// yoksa uygulama yeniden başlayana kadar eski parola çalışmaya devam eder.
  /// Kasa kilitliyse diskteki üst bilgiyi kilit ekranına alır. Kilitten
  /// hemen önce başlamış bir eşitleme yuvaları değiştirmiş olabilir; kilit
  /// ekranı eski üst bilgiyle kalırsa eski parola bu telefonda bir kez daha
  /// açardı.
  Future<void> refreshLockedHeader() async {
    if (state is! VaultLocked) return;
    final header = await _service.readHeader();
    if (header != null && state is VaultLocked) state = VaultLocked(header);
  }

  void _syncLockedHeader(VaultSession session) {
    if (state is VaultLocked) state = VaultLocked(session.header);
  }
}
