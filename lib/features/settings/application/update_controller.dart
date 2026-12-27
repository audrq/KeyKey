import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/network/release_client.dart';
import 'package:keykey/core/platform/app_packages.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/onboarding/application/terms_controller.dart';

/// KeyKey'in sitesindeki sürümü uygulamanın sürümüyle karşılaştırır.
final updateSourceProvider = FutureProvider<UpdateSource>(
  (ref) async =>
      ReleaseClient(currentVersion: await ref.watch(appVersionProvider.future)),
);

final updateClockProvider = Provider<DateTime Function()>(
  (ref) => DateTime.now,
);

/// Açılıştan sonra ilk denetimin gecikmesi; `null` ise kendiliğinden
/// denetlenmez (testler).
final updateStartDelayProvider = Provider<Duration?>(
  (ref) => const Duration(minutes: 1),
);

/// Kurucunun indirildiği geçici klasör.
final updateDownloadDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) =>
      () => Directory.systemTemp.createTemp('keykey-guncelleme'),
);

/// Elle denetimin sonucu.
enum UpdateCheckResult { available, upToDate, failed }

@immutable
final class UpdateState {
  const new({this.available, this.progress, this.failed = false});

  /// Şeritte gösterilecek yeni sürüm.
  final ReleaseInfo? available;

  /// İndirme sürüyorsa 0..1.
  final double? progress;

  /// Son kurma denemesi başarısız oldu.
  final bool failed;
}

final updateControllerProvider =
    NotifierProvider<UpdateController, UpdateState>(UpdateController.new);

/// Kurulum dosyasıyla kurulan Windows KeyKey'in güncellemesi: açılıştan
/// 1 dakika sonra ve 24 saatte bir denetler (ayar kapalıysa ya da Store
/// paketiyse hiç), şeridi besler, kurar. Tasarım:
/// `resources/docs/masaustu-doldurma.md`, "Güncelleme".
final class UpdateController extends Notifier<UpdateState> {
  static const interval = Duration(hours: 24);

  @override
  UpdateState build() {
    final delay = ref.watch(updateStartDelayProvider);
    if (delay != null && ref.watch(platformCapabilitiesProvider).updateCheck) {
      Timer? periodic;
      final start = Timer(delay, () {
        unawaited(checkIfDue());
        periodic = Timer.periodic(
          const Duration(hours: 1),
          (_) => unawaited(checkIfDue()),
        );
      });
      ref.onDispose(() {
        start.cancel();
        periodic?.cancel();
      });
    }
    return const UpdateState();
  }

  DateTime _now() => ref.read(updateClockProvider)();

  /// Ayar açıksa ve son denetimden 24 saat geçtiyse (saat geri alındıysa
  /// da) denetler. Kullanım koşulları (bu denetimi anlatan sürüm 7)
  /// kabul edilmeden ve indirme sürerken denetlemez. Hata sessizce geçer.
  Future<void> checkIfDue() async {
    if (!ref.read(platformCapabilitiesProvider).updateCheck) return;
    if (!ref.read(termsAcceptedProvider)) return;
    if (state.progress != null) return;
    final settings = await ref.read(desktopSettingsProvider.future);
    if (!settings.checkUpdates) return;
    final last = settings.lastUpdateCheck;
    final since = last == null ? null : _now().difference(last);
    if (since != null && !since.isNegative && since < interval) return;
    await _check(respectSkipped: true);
  }

  /// "Şimdi denetle": atlanan sürüm de gösterilir.
  Future<UpdateCheckResult> checkNow() => _check(respectSkipped: false);

  Future<UpdateCheckResult> _check({required bool respectSkipped}) async {
    final ReleaseInfo? info;
    try {
      info = await (await ref.read(updateSourceProvider.future)).latest();
    } on UpdateException {
      return UpdateCheckResult.failed;
    }
    final settings = await ref
        .read(desktopSettingsProvider.notifier)
        .change((s) => s.copyWith(lastUpdateCheck: _now()));
    final hidden =
        respectSkipped &&
        info != null &&
        info.version == settings.skippedVersion;
    state = UpdateState(available: hidden ? null : info);
    return info == null
        ? UpdateCheckResult.upToDate
        : UpdateCheckResult.available;
  }

  /// Şeridin kapatılması: bu sürüm bir daha kendiliğinden gösterilmez.
  Future<void> skip() async {
    final version = state.available?.version;
    state = const UpdateState();
    if (version == null) return;
    await ref
        .read(desktopSettingsProvider.notifier)
        .change((s) => s.copyWith(skippedVersion: version));
  }

  /// İndirir, doğrular, kasayı kilitler ve kurucuyu başlatır; KeyKey
  /// kapanır, kurucu bitince yeniden açar.
  Future<void> install() async {
    final release = state.available;
    final api = ref.read(desktopBridgeProvider)?.api;
    if (release == null || api == null || state.progress != null) return;
    state = UpdateState(available: release, progress: 0);
    try {
      final dir = await ref.read(updateDownloadDirectoryProvider)();
      final source = await ref.read(updateSourceProvider.future);
      final file = await source.download(
        release,
        dir,
        progress: (value) =>
            state = UpdateState(available: release, progress: value),
      );
      ref.read(vaultControllerProvider.notifier).lock();
      await api.launchInstallerAndExit(file.path);
    } on Object {
      state = UpdateState(available: release, failed: true);
    }
  }
}
