import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/platform/document_files.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/application/backup_service.dart';
import 'package:keykey/features/backup/application/plaintext_exporter.dart';
import 'package:keykey/features/backup/presentation/auto_backup_tile.dart';
import 'package:keykey/features/backup/presentation/restore_screen.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Açık kasanın yedeğini üretir ve kullanıcının seçtiği yere kaydeder.
///
/// Dosya kasa açıkken üretilir; seçici açıkken yalnızca şifreli baytlar
/// bekler. Başarılıysa son yedek zamanı ayar kaydına yazılır ve `true`
/// döner.
Future<bool> backUpVault(BuildContext context, WidgetRef ref) async {
  final status = ref.read(vaultControllerProvider);
  if (status is! VaultOpen) return false;
  final l10n = AppLocalizations.of(context);
  final snack = kkSnackFor(context);
  final settings = ref.read(settingsControllerProvider.notifier);
  final files = ref.read(documentFilesProvider);
  final exporter = ref.read(plaintextExporterProvider);
  final now = ref.read(backupClockProvider)();
  final Uint8List bytes;
  try {
    bytes = await ref.read(backupServiceProvider).create(status.session, now);
  } on VaultLockedException {
    return false;
  } on BackupTooLargeException {
    snack(l10n.backupTooLarge);
    return false;
  }
  var unreadable = 0;
  try {
    unreadable = await exporter.unreadableCount(status.session);
  } on VaultLockedException {
    return false;
  } on Exception {
    // Sayılamadı; yedek yine alınır.
  }
  final result = await ref
      .read(externalActivityGateProvider.notifier)
      .run(
        () => files.save(
          suggestedName: BackupService.fileNameFor(
            now,
            prefix: l10n.backupFilePrefix,
          ),
          mimeType: BackupService.mimeType,
          bytes: bytes,
        ),
      );
  switch (result) {
    case DocumentSaveResult.saved:
      try {
        await settings.recordBackup(now);
      } on VaultLockedException {
        // Dosya kaydedildi; kasa kilitlendiği için zaman yazılamadı.
      }
      snack(
        unreadable > 0
            ? l10n.backupSavedUnreadable(unreadable)
            : l10n.backupSaved,
      );
      return true;
    case DocumentSaveResult.cancelled:
      return false;
    case DocumentSaveResult.failed:
      snack(l10n.backupFailed);
      return false;
  }
}

/// Ayarlardaki "Yedek" grubu: otomatik yedek ve geri yükleme. Yedek alma
/// ayarların en üstündeki `BackupStatusCard`'da; içe ve dışa aktarma
/// `TransferSection`'da.
class BackupSection extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final autoBackupOn =
        ref.watch(settingsControllerProvider)?.autoBackupFolder != null;
    return KkSection(
      title: l10n.settingsGroupBackup,
      children: [
        const AutoBackupSwitchTile(),
        if (autoBackupOn) ...const [
          AutoBackupChangeFolderTile(),
          AutoBackupNowTile(),
        ],
        ListTile(
          leading: const KkIconBox(icon: Icons.settings_backup_restore_rounded),
          title: Text(l10n.restoreTitle),
          subtitle: KkRowSubtitle(l10n.restoreHelp),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => unawaited(pickBackupToRestore(context, ref)),
        ),
      ],
    );
  }
}
