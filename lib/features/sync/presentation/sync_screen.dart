import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/drive_auth.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/application/sync_merger.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/presentation/drive_connect.dart';
import 'package:keykey/features/sync/presentation/sync_devices.dart';
import 'package:keykey/features/sync/presentation/sync_setup_form.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// "3 dakika önce" gibi göreli zaman.
String syncAgo(AppLocalizations l10n, DateTime at, DateTime now) {
  final passed = now.difference(at);
  if (passed.inMinutes < 1) return l10n.syncJustNow;
  if (passed.inHours < 1) return l10n.syncMinutesAgo(passed.inMinutes);
  if (passed.inDays < 1) return l10n.syncHoursAgo(passed.inHours);
  return l10n.syncDaysAgo(passed.inDays);
}

/// Taşıyıcı hatasının kullanıcıya söylenişi. [drive] ise Google Drive'a
/// göre söylenir (kullanıcı adı ya da sunucu yok).
String syncFailureText(
  AppLocalizations l10n,
  SyncFailureKind kind, {
  bool drive = false,
}) => switch (kind) {
  SyncFailureKind.offline when drive => l10n.syncErrorDriveOffline,
  SyncFailureKind.unauthorized when drive => l10n.syncErrorDriveUnauthorized,
  SyncFailureKind.server when drive => l10n.syncErrorDriveServer,
  SyncFailureKind.insufficientStorage when drive => l10n.syncErrorDriveStorage,
  SyncFailureKind.offline => l10n.syncErrorOffline,
  SyncFailureKind.unauthorized => l10n.syncErrorUnauthorized,
  SyncFailureKind.certificate => l10n.syncErrorCertificate,
  SyncFailureKind.redirect => l10n.syncErrorRedirect,
  SyncFailureKind.notFound => l10n.syncErrorNotFound,
  SyncFailureKind.server => l10n.syncErrorServer,
  SyncFailureKind.insufficientStorage => l10n.syncErrorStorage,
  SyncFailureKind.tooLarge => l10n.syncErrorTooLarge,
  SyncFailureKind.badResponse => l10n.syncErrorBadResponse,
  SyncFailureKind.consentRequired => l10n.syncErrorConsentRequired,
  SyncFailureKind.accountMismatch => l10n.syncErrorAccountMismatch,
  SyncFailureKind.googleUnavailable => l10n.syncErrorGoogleUnavailable,
};

/// Durumun hata metni; hata yoksa `null`.
String? syncStatusError(
  AppLocalizations l10n,
  SyncStatus status, {
  bool drive = false,
}) {
  if (status.otherVault) return l10n.syncOtherVaultTitle;
  final failure = status.failure;
  return failure == null ? null : syncFailureText(l10n, failure, drive: drive);
}

/// Bu hatalarda Drive izni yeniden istenince eşitleme sürebilir.
/// Hesap uyuşmazlığı burada yok: aynı hesabı yeniden istemek onu düzeltmez,
/// metin senkronu kapatıp yeniden bağlanmayı söyler.
const Set<SyncFailureKind> _reconnectFailures = {
  SyncFailureKind.consentRequired,
  SyncFailureKind.unauthorized,
};

/// Bir eşitleme sorununun metni. Telefon, modeli biliniyorsa modeliyle
/// anılır. Bir kez gösterilen bildirimler (parola, kurtarma) burada yok.
String? syncIssueText(
  AppLocalizations l10n,
  SyncIssue issue,
  List<SyncDevice> devices,
) {
  String name(String device) =>
      devices.where((d) => d.device == device).firstOrNull?.name ?? device;
  return switch (issue) {
    ClockAhead(:final device) => l10n.syncIssueClock(name(device)),
    UnreadableDevice(:final device) ||
    TypeConflict(:final device) => l10n.syncIssueUnreadable(name(device)),
    NewerApp(:final device) => l10n.syncIssueNewer(name(device)),
    SlotsDiffer(:final device) => l10n.syncIssueSlots(name(device)),
    PasswordAdopted() || RecoveryAdopted() || StoppedByDevice() => null,
  };
}

/// Bir kez gösterilecek bildirimin metni.
String? syncNoticeText(AppLocalizations l10n, SyncIssue notice) =>
    switch (notice) {
      PasswordAdopted() => l10n.syncNoticePassword,
      RecoveryAdopted() => l10n.syncNoticeRecovery,
      StoppedByDevice(:final name) => l10n.syncStoppedBy(name),
      _ => null,
    };

/// Ayarlardaki senkron grubu: tek satır, senkron ekranına götürür.
class SyncSection extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final settings = ref.watch(settingsControllerProvider);
    final status = ref.watch(syncControllerProvider);
    final sync = settings?.sync;
    final error = syncStatusError(
      l10n,
      status,
      drive: sync is DriveSyncSettings,
    );
    final Widget subtitle;
    if (sync == null) {
      subtitle = KkRowSubtitle(l10n.syncRowOff);
    } else if (error != null) {
      subtitle = Text(error, style: TextStyle(color: theme.colorScheme.error));
    } else {
      final last = status.lastSyncAt ?? sync.lastSyncAt;
      subtitle = KkRowSubtitle(
        last == null
            ? l10n.syncRowNever
            : l10n.syncRowLast(
                syncAgo(l10n, last, ref.read(syncClockProvider)()),
              ),
      );
    }
    return KkSection(
      title: l10n.settingsGroupSync,
      children: [
        ListTile(
          leading: const KkIconBox(icon: Icons.cloud_sync_rounded),
          title: Text(l10n.syncRowTitle),
          subtitle: subtitle,
          trailing: const Icon(Icons.chevron_right_rounded),
          enabled: settings != null,
          onTap: () => context.push(AppRoutes.sync),
        ),
      ],
    );
  }
}

/// Ayarlar → Senkron. Kapalıyken kurulum formu, açıkken durum ve cihazlar.
class SyncScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (ref.watch(settingsLoadFailedProvider)) {
      return KkScaffold(
        appBar: kkAppBar(context, title: l10n.syncTitle),
        body: KkLoadFailed(
          onRetry: () =>
              unawaited(ref.read(settingsControllerProvider.notifier).retry()),
        ),
      );
    }
    final settings = ref.watch(settingsControllerProvider);
    if (settings == null) {
      return KkScaffold(
        appBar: kkAppBar(context, title: l10n.syncTitle),
        body: const SizedBox.shrink(),
      );
    }
    if (settings.sync == null) return const SyncSetupForm();
    return KkScaffold(
      appBar: kkAppBar(context, title: l10n.syncTitle),
      body: ListView(
        padding: EdgeInsets.only(
          bottom: 16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: const [_StatusSection(), SyncDevices(), _TurnOffSection()],
      ),
    );
  }
}

class _StatusSection extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final status = ref.watch(syncControllerProvider);
    final sync = ref.watch(settingsControllerProvider)?.sync;
    final last = status.lastSyncAt ?? sync?.lastSyncAt;
    final drive = sync is DriveSyncSettings ? sync : null;
    final error = syncStatusError(l10n, status, drive: drive != null);
    final reconnect =
        drive != null &&
        !status.running &&
        _reconnectFailures.contains(status.failure);
    final issues = [
      for (final issue in status.issues)
        ?syncIssueText(l10n, issue, status.devices),
    ];
    return KkSection(
      title: l10n.syncTitle,
      children: [
        ListTile(
          leading: const KkIconBox(icon: Icons.cloud_rounded),
          title: Text(l10n.syncPlaceLabel),
          subtitle: KkRowSubtitle(switch (sync) {
            DriveSyncSettings(:final account) => l10n.syncPlaceDrive(account),
            WebDavSyncSettings(:final folder) => folder.host,
            null => '',
          }),
        ),
        ListTile(
          leading: const KkIconBox(icon: Icons.cloud_done_rounded),
          title: Text(l10n.syncLastSync),
          subtitle: KkRowSubtitle(
            status.running
                ? l10n.syncRunning
                : last == null
                ? l10n.syncNever
                : syncAgo(l10n, last, ref.read(syncClockProvider)()),
          ),
          trailing: Text(l10n.syncStatusOn),
        ),
        for (final text in [?error, ...issues])
          ListTile(
            leading: Icon(
              Icons.error_outline_rounded,
              color: theme.colorScheme.error,
            ),
            title: Text(text, style: TextStyle(color: theme.colorScheme.error)),
          ),
        if (reconnect)
          ListTile(
            leading: const KkIconBox(icon: Icons.link_rounded),
            title: Text(l10n.syncReconnect),
            onTap: () => unawaited(_reconnect(context, ref, drive.account)),
          ),
        ListTile(
          leading: const KkIconBox(icon: Icons.sync_rounded),
          title: Text(l10n.syncNow),
          enabled: !status.running,
          onTap: () => unawaited(_syncNow(context, ref)),
        ),
      ],
    );
  }

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final drive =
        ref.read(settingsControllerProvider)?.sync is DriveSyncSettings;
    final status = await ref.read(syncControllerProvider.notifier).syncNow();
    if (!status.enabled) return;
    snack(syncStatusError(l10n, status, drive: drive) ?? l10n.syncDone);
  }

  /// Google'ın izni yeniden istenir (izin ekranı açılabilir), alınırsa
  /// hemen eşitlenir.
  Future<void> _reconnect(
    BuildContext context,
    WidgetRef ref,
    String account,
  ) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    try {
      if (!await reconnectDrive(ref, account)) return;
    } on SyncTransportException catch (error) {
      snack(syncFailureText(l10n, error.kind, drive: true));
      return;
    } on VaultLockedException {
      // Giriş sürerken kasa kilitlendi; kilit ekranı zaten önde.
      return;
    }
    if (!context.mounted) return;
    await _syncNow(context, ref);
  }
}

class _TurnOffSection extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
        icon: const Icon(Icons.cloud_off_rounded),
        label: Text(l10n.syncTurnOff),
        onPressed: () => unawaited(_turnOff(context, ref)),
      ),
    );
  }

  Future<void> _turnOff(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final sync = ref.read(settingsControllerProvider)?.sync;
    if (sync == null) return;
    final choice = await _confirmTurnOff(
      context,
      drive: sync is DriveSyncSettings,
    );
    if (choice == null) return;
    // Ayar silinince bu bölüm ağaçtan kalkar; gerekenler önceden alınır.
    final service = ref.read(syncServiceProvider);
    final controller = ref.read(syncControllerProvider.notifier);
    final driveAuth = ref.read(driveAuthProvider);
    final vault = ref.read(vaultControllerProvider);
    if (choice.everywhere && vault is! VaultOpen) return;
    // Önce ayar silinir ki yeni eşitleme başlamasın; süren eşitleme kendi
    // dosyasını yükleyebileceği için dosya o bittikten sonra silinir.
    try {
      await ref.read(settingsControllerProvider.notifier).setSync(null);
    } on VaultLockedException {
      return;
    }
    await controller.whenIdle();
    final String message;
    if (choice.everywhere) {
      // Kendi dosyası da öteki dosyalarla birlikte silinir.
      // Tasarım: resources/docs/senkron-durdurma.md, "Bütün cihazlarda kapat".
      CloseEverywhereOutcome outcome;
      try {
        outcome = await service.closeEverywhere(
          (vault as VaultOpen).session,
          sync,
          wipe: choice.wipe,
        );
      } on Exception {
        outcome = const CloseEverywhereOutcome(
          notified: false,
          allDeleted: false,
        );
      }
      message = !outcome.notified
          ? l10n.syncTurnOffNotNotified
          : outcome.allDeleted
          ? l10n.syncDisabled
          : l10n.syncTurnOffSomeLeft;
    } else {
      var deleted = true;
      if (choice.deleteFile) {
        try {
          await service.deleteOwnFile(sync);
        } on Exception {
          deleted = false;
        }
      }
      message = deleted ? l10n.syncDisabled : l10n.syncDeleteFailed;
    }
    // Masaüstünde saklanan Google izni bu cihazda silinir; Google'da iptal
    // edilmez (resources/docs/windows.md, "Bağlantıyı kesme").
    if (sync is DriveSyncSettings) await driveAuth.forget(sync.account);
    snack(message);
  }
}

/// Kapatma penceresinin seçimi. `everywhere` ise `deleteFile` her zaman
/// `true`dur; `wipe` yalnızca `everywhere` ile anlamlıdır.
typedef _TurnOffChoice = ({bool deleteFile, bool everywhere, bool wipe});

/// Kapatma penceresi: onaylanırsa seçim, vazgeçilirse `null`. [drive] ise
/// Google erişiminin neden kaldırılmadığı da söylenir.
Future<_TurnOffChoice?> _confirmTurnOff(
  BuildContext context, {
  required bool drive,
}) {
  final l10n = AppLocalizations.of(context);
  var deleteFile = true;
  var everywhere = false;
  var wipe = false;
  return showKkSheet<_TurnOffChoice>(
    context,
    builder: (context) {
      final theme = Theme.of(context);
      return StatefulBuilder(
        builder: (context, setState) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  l10n.syncTurnOffTitle,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(l10n.syncTurnOffBody, style: theme.textTheme.bodyMedium),
              if (drive) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.syncTurnOffDriveNote,
                  style: theme.textTheme.bodyMedium,
                ),
              ],
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: deleteFile || everywhere,
                title: Text(l10n.syncTurnOffDeleteFile),
                // Bütün cihazlarda kapatılınca bütün dosyalar silinir.
                onChanged: everywhere
                    ? null
                    : (value) => setState(() => deleteFile = value ?? false),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: everywhere,
                title: Text(l10n.syncTurnOffEverywhere),
                // Silme seçiliyken "kayıtlar kalır" denmez.
                subtitle: Text(
                  everywhere && wipe
                      ? l10n.syncTurnOffEverywhereHelp
                      : '${l10n.syncTurnOffEverywhereHelp} '
                            '${l10n.syncTurnOffKeepRecords}',
                ),
                onChanged: (value) =>
                    setState(() => everywhere = value ?? false),
              ),
              if (everywhere)
                SyncWipeChoice(
                  wipe: wipe,
                  keepLabel: l10n.syncKeepOthers,
                  wipeLabel: l10n.syncWipeOthers,
                  wipeHelp: l10n.syncWipeOthersHelp,
                  onChanged: (value) => setState(() => wipe = value),
                ),
              const SizedBox(height: 16),
              FilledButton(
                style: kkDangerButtonStyle(theme.colorScheme),
                onPressed: () => Navigator.of(context).pop((
                  deleteFile: deleteFile || everywhere,
                  everywhere: everywhere,
                  wipe: everywhere && wipe,
                )),
                child: Text(
                  everywhere && wipe
                      ? l10n.syncTurnOffWipeConfirm
                      : l10n.syncTurnOffConfirm,
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.syncCancel),
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Durdurulan cihazdaki verilerin korunması ya da silinmesi: iki seçenek
/// (varsayılan koru); "sil" seçiliyse altında silinecekler yazar.
/// Tasarım: resources/docs/senkron-durdurma.md.
class SyncWipeChoice extends StatelessWidget {
  const new({
    required this.wipe,
    required this.keepLabel,
    required this.wipeLabel,
    required this.wipeHelp,
    required this.onChanged,
    super.key,
  });

  final bool wipe;
  final String keepLabel;
  final String wipeLabel;
  final String wipeHelp;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return RadioGroup<bool>(
      groupValue: wipe,
      onChanged: (value) => onChanged(value ?? false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            value: false,
            title: Text(keepLabel),
          ),
          RadioListTile<bool>(
            contentPadding: EdgeInsets.zero,
            value: true,
            title: Text(wipeLabel),
          ),
          if (wipe)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  wipeHelp,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bilgi penceresi: tek "Tamam" düğmesi.
Future<void> showSyncInfo(
  BuildContext context, {
  required String title,
  required String message,
  String? button,
}) {
  final l10n = AppLocalizations.of(context);
  return showKkSheet<void>(
    context,
    builder: (context) {
      final theme = Theme.of(context);
      return Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(message, style: theme.textTheme.bodyMedium),
            const SizedBox(height: 24),
            OutlinedButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(button ?? l10n.syncOk),
            ),
          ],
        ),
      );
    },
  );
}
