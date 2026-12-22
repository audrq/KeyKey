import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/crypto/crypto_exceptions.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/lock/application/recovery_key_text.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/biometric_words.dart';
import 'package:keykey/features/lock/presentation/recovery_key_formatter.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/application/sync_join.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/presentation/sync_screen.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Bu telefonu klasördeki kasaya katar: o kasanın ana parolası ya da
/// kurtarma anahtarı istenir. Uyarı bu ekrana gelmeden gösterilir.
class SyncJoinScreen extends ConsumerStatefulWidget {
  const new({required this.file, required this.sync, super.key});

  /// Klasördeki en yeni dosya.
  final BackupFile file;
  final SyncSettings sync;

  @override
  ConsumerState<SyncJoinScreen> createState() => _SyncJoinScreenState();
}

class _SyncJoinScreenState extends ConsumerState<SyncJoinScreen> {
  final _secret = TextEditingController();
  bool _useRecoveryKey = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _secret.dispose();
    super.dispose();
  }

  Future<void> _join() async {
    if (_busy || _secret.text.isEmpty) return;
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final controller = container.read(vaultControllerProvider.notifier);
    final vault = container.read(vaultControllerProvider);
    if (vault is! VaultOpen) return;
    final secret = _secret.text;
    final isRecoveryKey = _useRecoveryKey;
    final file = widget.file;
    final sync = widget.sync;
    final syncService = container.read(syncServiceProvider);
    final syncJoin = container.read(syncJoinProvider);
    final syncMarks = container.read(syncMarksProvider);
    final syncClock = container.read(syncClockProvider);
    final windowsHello = container
        .read(platformCapabilitiesProvider)
        .windowsHello;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Bu cihazı ya da bütün cihazları durduran eski notlar önce silinir;
    // silinemezse katılınmaz. Tasarım: resources/docs/senkron-durdurma.md.
    try {
      await syncService.clearStopNotes(sync);
    } on SyncTransportException catch (error) {
      _fail(
        syncFailureText(l10n, error.kind, drive: sync is DriveSyncSettings),
      );
      if (mounted) setState(() => _busy = false);
      return;
    }
    if (container.read(vaultControllerProvider) is! VaultOpen) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    try {
      final session = await syncJoin.join(
        current: vault.session,
        remote: file,
        secret: secret,
        isRecoveryKey: isRecoveryKey,
        settings: sync,
      );
      if (mounted) _secret.clear();
      var adopted = false;
      try {
        final header = session.header;
        if (container.read(vaultControllerProvider) is! VaultOpen) {
          // Katılırken kilitlendi: kasa artık o kasanın parolasıyla açılır.
          controller.lockReplaced(header);
          return;
        }
        // İlk eşitlemeden önce: bundan eski notlar bu cihazı durdurmaz.
        // Yazılamazsa notlar yine geçerli sayılır (1.17 öncesi gibi).
        try {
          await syncMarks(session).writeEnabledAt(syncClock());
        } on Exception {
          // Katılma yine tamam.
        }
        if (container.read(vaultControllerProvider) is! VaultOpen) {
          // İşaret yazılırken kilitlendi: kasa artık o kasanın parolasıyla
          // açılır.
          controller.lockReplaced(header);
          return;
        }
        controller.replaceSession(session);
        adopted = true;
      } finally {
        if (!adopted) session.dispose();
      }
      final words = BiometricWords(l10n, hello: windowsHello);
      snack('${l10n.syncJoinDone} ${words.reenable}');
      if (mounted) context.go(AppRoutes.sync);
    } on InvalidRecoveryKeyException {
      _fail(l10n.recoveryKeyInvalid);
    } on WrongSecretException {
      _fail(
        isRecoveryKey
            ? l10n.syncJoinWrongRecoveryKey
            : l10n.syncJoinWrongPassword,
      );
    } on KeyDerivationFailedException {
      _fail(l10n.keyDerivationFailed);
    } on NewerBackupException {
      _fail(l10n.restoreNewerVersion);
    } on Exception {
      _fail(l10n.syncJoinFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _fail(String message) {
    if (mounted) setState(() => _error = message);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: !_busy,
      child: KkScaffold(
        appBar: kkAppBar(context, title: l10n.syncJoinTitle),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.syncJoinIntro),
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
                    onSubmitted: (_) => unawaited(_join()),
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
                    onSubmitted: (_) => unawaited(_join()),
                  ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: _busy || _secret.text.isEmpty
                      ? null
                      : () => unawaited(_join()),
                  child: Text(l10n.syncJoinSubmit),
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
              ],
            ),
          ),
        ),
      ),
    );
  }
}
