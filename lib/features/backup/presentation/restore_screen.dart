import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/document_files.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/backup/application/auto_backup_controller.dart';
import 'package:keykey/features/backup/application/restore_service.dart';
import 'package:keykey/features/lock/application/external_activity_gate.dart';
import 'package:keykey/features/lock/application/recovery_key_text.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/recovery_key_formatter.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/presentation/sync_screen.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/records_controller.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Belge seçiciyle bir yedek seçtirir, yapısını denetler ve geri yükleme
/// ekranını açar.
Future<void> pickBackupToRestore(BuildContext context, WidgetRef ref) async {
  final l10n = AppLocalizations.of(context);
  final show = kkSnackFor(context);

  final files = ref.read(documentFilesProvider);
  final result = await ref
      .read(externalActivityGateProvider.notifier)
      .run(
        () => files.open(
          mimeTypes: const ['*/*'],
          maxBytes: BackupCodec.maxFileSize,
        ),
      );
  if (!context.mounted) return;
  switch (result) {
    case DocumentOpenCancelled():
      return;
    case DocumentTooLarge():
      show(l10n.restoreTooLarge);
    case DocumentOpenFailed():
      show(l10n.restoreOpenFailed);
    case DocumentOpened(:final bytes):
      final BackupFile file;
      try {
        file = ref.read(restoreServiceProvider).parse(bytes);
      } on NewerBackupException {
        show(l10n.restoreNewerVersion);
        return;
      } on InvalidBackupException {
        show(l10n.restoreNotBackup);
        return;
      }
      await context.push(AppRoutes.restore, extra: file);
  }
}

/// Senkron klasöründen yeni telefona kurulum: klasördeki en yeni dosya ve
/// bu telefonun senkron bilgisi.
final class SyncRestoreRequest {
  const new({required this.file, required this.sync});

  final BackupFile file;
  final SyncSettings sync;
}

/// Seçilen yedeği açar, özetini gösterir ve kasaya alır.
///
/// Kasa kurulu değilse yedekten yeni kasa kurulur. Açık bir kasada yedek
/// birleştirilir ya da ek onayla kasanın yerine konur.
class RestoreScreen extends ConsumerStatefulWidget {
  const new({required this.file, this.sync, super.key});

  final BackupFile file;

  /// Senkrondan kurulumda bu telefonun senkron bilgisi; kasa kurulunca
  /// senkron açık olur ve ilk eşitleme kilit açılınca yapılır.
  final SyncSettings? sync;

  @override
  ConsumerState<RestoreScreen> createState() => _RestoreScreenState();
}

class _RestoreScreenState extends ConsumerState<RestoreScreen> {
  final _secret = TextEditingController();
  bool _useRecoveryKey = false;
  bool _busy = false;
  bool _disposed = false;
  bool _usingBackup = false;
  String? _error;
  OpenedBackup? _opened;

  @override
  void dispose() {
    _disposed = true;
    if (!_usingBackup) _opened?.dispose();
    _secret.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_busy || _secret.text.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final service = ref.read(restoreServiceProvider);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final opened = _useRecoveryKey
          ? await service.openWithRecoveryKey(widget.file, _secret.text)
          : await service.openWithPassword(widget.file, _secret.text);
      if (!mounted) {
        opened.dispose();
        return;
      }
      // Senkrondan kurulum eksik dosyayla yapılmaz (RestoreService).
      if (widget.sync != null && opened.skippedCount > 0) {
        opened.dispose();
        _fail(l10n.restoreCorrupted);
        return;
      }
      _secret.clear();
      setState(() => _opened = opened);
    } on InvalidRecoveryKeyException {
      _fail(l10n.recoveryKeyInvalid);
    } on WrongSecretException {
      final fromSync = widget.sync != null;
      _fail(switch ((_useRecoveryKey, fromSync)) {
        (true, true) => l10n.restoreSyncWrongRecoveryKey,
        (true, false) => l10n.restoreWrongRecoveryKey,
        (false, true) => l10n.restoreSyncWrongPassword,
        (false, false) => l10n.restoreWrongPassword,
      });
    } on KeyDerivationFailedException {
      _fail(l10n.keyDerivationFailed);
    } on CorruptedDataException {
      _fail(l10n.restoreCorrupted);
    } on NewerBackupException {
      _fail(l10n.restoreNewerVersion);
    } on InvalidBackupException {
      _fail(l10n.restoreCorrupted);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  /// Kasa kurulu değilken: yedekten kasa kurulur ve açılır.
  Future<void> _restoreNew(OpenedBackup backup) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(vaultControllerProvider.notifier);
    final restore = container.read(restoreServiceProvider);
    final vaultService = container.read(vaultServiceProvider);
    final sync = widget.sync;
    setState(() => _busy = true);
    _usingBackup = true;
    try {
      // Senkrondan kurulurken bu cihazı ya da bütün cihazları durduran eski
      // notlar önce silinir; silinemezse kurulmaz. Tasarım:
      // resources/docs/senkron-durdurma.md.
      if (sync != null) {
        try {
          await container.read(syncServiceProvider).clearStopNotes(sync);
        } on SyncTransportException catch (error) {
          _fail(
            syncFailureText(l10n, error.kind, drive: sync is DriveSyncSettings),
          );
          if (mounted) setState(() => _busy = false);
          return;
        }
      }
      try {
        await restore.replace(
          backup,
          sync: sync,
          syncInfo: sync == null ? null : backup.sync,
        );
        final session = vaultService.openRestoredSession(
          backup.header,
          backup.copyKey(),
        );
        var adopted = false;
        try {
          if (sync != null) {
            // İlk eşitlemeden önce: bundan eski notlar bu cihazı durdurmaz.
            try {
              await container
                  .read(syncMarksProvider)(session)
                  .writeEnabledAt(container.read(syncClockProvider)());
            } on Exception {
              // Notlar yine geçerli sayılır (1.17 öncesi gibi).
            }
          }
          if (container.read(vaultControllerProvider) is VaultNotSetUp) {
            controller.openRestored(session);
            adopted = true;
          } else {
            // Disk yeni kasayla değişti; durum artık kurulum değilse oturum
            // sahiplenilemez, kasa yeni üst bilgiyle kilitlenir.
            controller.lockReplaced(backup.header);
            return;
          }
        } finally {
          if (!adopted) session.dispose();
        }
        if (mounted) context.go(AppRoutes.home);
        snack(sync == null ? l10n.restoreDone : l10n.restoreSyncDone);
      } on Exception {
        _fail(l10n.restoreFailed);
        if (mounted) setState(() => _busy = false);
      }
    } finally {
      _usingBackup = false;
      if (_disposed) backup.dispose();
    }
  }

  /// Senkron açıksa şimdi: geri gelen kayıtlar öteki telefonlardaki daha
  /// eski silmeleri ve değişiklikleri yener.
  DateTime? _stampAt() => ref.read(settingsControllerProvider)?.sync == null
      ? null
      : ref.read(syncClockProvider)();

  Future<void> _merge(OpenedBackup backup, VaultSession session) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final restore = container.read(restoreServiceProvider);
    final stampAt = _stampAt();
    setState(() => _busy = true);
    _usingBackup = true;
    try {
      final counts = await restore.merge(backup, session, stampAt: stampAt);
      container
        ..invalidate(loginsControllerProvider)
        ..invalidate(otpsControllerProvider)
        ..invalidate(cardsControllerProvider)
        ..invalidate(notesControllerProvider);
      // Birleştirilen kayıtlar yedeğin zamanlarını taşır; değişiklik ölçütü
      // onları yeni saymayabilir. Otomatik yedek kapalıysa bir şey yapmaz.
      unawaited(
        container.read(autoBackupControllerProvider.notifier).backUpNow(),
      );
      if (mounted) context.pop();
      snack(l10n.restoreMerged(counts.added, counts.updated));
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      _fail(l10n.restoreFailed);
    } finally {
      _usingBackup = false;
      if (_disposed) backup.dispose();
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _replace(OpenedBackup backup) async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final confirmed = await showKkConfirm(
      context,
      title: l10n.restoreReplaceConfirmTitle,
      message: [
        l10n.restoreReplaceConfirmBody,
        if (backup.skippedCount > 0) l10n.restoreSkipped(backup.skippedCount),
      ].join('\n\n'),
      confirmLabel: l10n.restoreReplaceConfirm,
      cancelLabel: l10n.restoreCancel,
      destructive: true,
    );
    if (!confirmed || !mounted || _busy) return;
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(vaultControllerProvider.notifier);
    final restore = container.read(restoreServiceProvider);
    final vaultService = container.read(vaultServiceProvider);
    // Klasörün izni bu cihazda alındı; parmak izi yuvası gibi cihaza bağlı.
    final settings = container.read(settingsControllerProvider);
    final folder = settings?.autoBackupFolder;
    final stampAt = _stampAt();
    setState(() => _busy = true);
    _usingBackup = true;
    try {
      await restore.replace(
        backup,
        autoBackupFolder: folder,
        sync: settings?.sync,
        stampAt: stampAt,
      );
      // Parmak izi değiştirme bitince kapanır: yeni kasanın anahtarı eski
      // yuvayla açılmaz. Değiştirme düşerse kasa da parmak izi de olduğu gibi
      // kalır. Kapatılamazsa değiştirme geri alınmaz; yuva işlemde silindi.
      try {
        await vaultService.disableBiometric();
      } on Exception {
        // Yok sayılır.
      }
      // Kilit ekranına gidilir; kasa artık yedeğin ana parolasıyla açılır.
      // Bu sırada kasa kilitlenmiş olsa da kilit ekranı yeni üst bilgiyi alır.
      controller.lockReplaced(backup.header);
      // Klasördeki en yeni otomatik yedekler değiştirilen kasanın; yedeğin
      // kayıtları eski zamanlar taşıdığı için değişiklik ölçütü yazmazdı.
      // Kasa açılınca bir kez yazılır (kilit, bekleyen isteği silmeden önce
      // geçti).
      unawaited(
        container
            .read(autoBackupControllerProvider.notifier)
            .backUpNowOrOnOpen(),
      );
    } on Exception {
      _fail(l10n.restoreFailed);
      if (mounted) setState(() => _busy = false);
    } finally {
      _usingBackup = false;
      if (_disposed) backup.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final opened = _opened;
    return PopScope(
      canPop: !_busy,
      child: KkScaffold(
        appBar: kkAppBar(
          context,
          title: widget.sync == null ? l10n.restoreTitle : l10n.setupFromSync,
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: opened == null
                  ? _unlockStep(l10n)
                  : _summaryStep(l10n, opened),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _unlockStep(AppLocalizations l10n) {
    return [
      Text(
        widget.sync == null ? l10n.restoreUnlockIntro : l10n.restoreSyncIntro,
      ),
      const SizedBox(height: 16),
      if (_useRecoveryKey)
        SecretField(
          key: const ValueKey('recovery'),
          controller: _secret,
          label: l10n.recoveryKeyLabel,
          obscure: false,
          autofocus: true,
          enabled: !_busy,
          errorText: _error,
          helperText: l10n.recoveryKeyProgress(
            RecoveryKeyText.symbolsOf(_secret.text).length,
            RecoveryKeyText.textLength,
          ),
          inputFormatters: [RecoveryKeyFormatter()],
          style: const TextStyle(fontFamily: 'monospace'),
          maxLines: 3,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => unawaited(_open()),
        )
      else
        SecretField(
          key: const ValueKey('password'),
          controller: _secret,
          label: l10n.lockPasswordLabel,
          autofocus: true,
          enabled: !_busy,
          errorText: _error,
          onChanged: (_) => setState(() {}),
          onSubmitted: (_) => unawaited(_open()),
        ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _busy || _secret.text.isEmpty
            ? null
            : () => unawaited(_open()),
        child: Text(_busy ? l10n.restoreOpening : l10n.restoreOpen),
      ),
      TextButton(
        onPressed: _busy
            ? null
            : () => setState(() {
                _useRecoveryKey = !_useRecoveryKey;
                _secret.clear();
                _error = null;
              }),
        child: Text(
          _useRecoveryKey
              ? l10n.restoreUsePassword
              : l10n.restoreUseRecoveryKey,
        ),
      ),
    ];
  }

  List<Widget> _summaryStep(AppLocalizations l10n, OpenedBackup opened) {
    final locale = Localizations.localeOf(context).toLanguageTag();
    final date = DateFormat.yMMMd(locale)
        .add_Hm()
        .format(opened.createdAt.toLocal());
    final status = ref.watch(vaultControllerProvider);
    final theme = Theme.of(context);
    return [
      GlassSurface(
        padding: const EdgeInsets.all(16),
        child: Text(
          opened.hasCardsOrNotes
              ? l10n.restoreSummaryAll(
                  date,
                  opened.loginCount,
                  opened.otpCount,
                  opened.cardCount,
                  opened.noteCount,
                )
              : l10n.restoreSummary(date, opened.loginCount, opened.otpCount),
          style: theme.textTheme.titleMedium,
        ),
      ),
      if (opened.skippedCount > 0) ...[
        const SizedBox(height: 12),
        Text(
          l10n.restoreSkipped(opened.skippedCount),
          style: TextStyle(color: theme.colorScheme.error),
        ),
      ],
      if (_error != null) ...[
        const SizedBox(height: 12),
        Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
      ],
      const SizedBox(height: 24),
      if (status is VaultOpen) ...[
        if (ref.watch(settingsControllerProvider)?.sync != null) ...[
          GlassSurface(
            padding: const EdgeInsets.all(12),
            child: Text(l10n.restoreSyncOnNote),
          ),
          const SizedBox(height: 16),
        ],
        Text(l10n.restoreMergeHelp),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _busy
              ? null
              : () => unawaited(_merge(opened, status.session)),
          child: Text(l10n.restoreMerge),
        ),
        const SizedBox(height: 24),
        Text(l10n.restoreReplaceHelp),
        const SizedBox(height: 8),
        OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: theme.colorScheme.error,
          ),
          onPressed: _busy ? null : () => unawaited(_replace(opened)),
          child: Text(l10n.restoreReplace),
        ),
      ] else
        FilledButton(
          onPressed: _busy ? null : () => unawaited(_restoreNew(opened)),
          child: Text(l10n.restoreRestore),
        ),
    ];
  }
}
