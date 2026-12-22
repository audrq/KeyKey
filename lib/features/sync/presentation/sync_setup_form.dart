import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_form.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/core/backup/backup_codec.dart';
import 'package:keykey/core/network/secure_url.dart';
import 'package:keykey/core/network/sync_transport.dart';
import 'package:keykey/core/platform/drive_auth.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/backup/presentation/restore_screen.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/application/sync_controller.dart';
import 'package:keykey/features/sync/application/sync_service.dart';
import 'package:keykey/features/sync/data/sync_marks.dart';
import 'package:keykey/features/sync/presentation/drive_connect.dart';
import 'package:keykey/features/sync/presentation/sync_screen.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Senkron kapalıyken: önce yer seçilir (Google Drive ya da kendi WebDAV
/// sunucusu).
///
/// - **Google Drive:** açıklama penceresi, Google hesabı seçimi ve izin,
///   sonra uygulama klasörü denetlenir. Tasarım: `resources/docs/
///   google-drive.md`, "Ekranlar".
/// - **WebDAV:** klasör adresi, kullanıcı adı ve uygulama parolası;
///   **Bağlan** klasörü denetler, ancak boşsa ya da bu kasanınsa açıklama
///   penceresinden sonra senkron açılır. Tasarım: `resources/docs/senkron.md`,
///   "Senkronu açmak".
///
/// [newPhone] ise kasası olmayan telefondadır ("Yeni telefon"): yerde tek
/// kasa varsa en yeni dosyası geri yükleme ekranında açılır.
class SyncSetupForm extends ConsumerStatefulWidget {
  const new({this.newPhone = false, super.key});

  final bool newPhone;

  @override
  ConsumerState<SyncSetupForm> createState() => _SyncSetupFormState();
}

class _SyncSetupFormState extends ConsumerState<SyncSetupForm> {
  final _folder = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  String? _folderError;
  String? _error;

  /// Yer seçildi: WebDAV formu gösteriliyor.
  bool _webDav = false;

  /// Google Play hizmetleri var mı; öğrenilene kadar `null`.
  bool? _driveAvailable;

  /// Senkronu başka bir cihaz durdurduysa kim ve ne zaman; kurulumun üstünde
  /// gösterilir, senkron açılınca ya da ✕ ile silinir.
  SyncStopped? _stopped;

  @override
  void initState() {
    super.initState();
    unawaited(_checkDrive());
    unawaited(_readStopped());
  }

  Future<void> _readStopped() async {
    final vault = ref.read(vaultControllerProvider);
    if (widget.newPhone || vault is! VaultOpen) return;
    final stopped = await ref
        .read(syncMarksProvider)(vault.session)
        .readStopped();
    if (mounted) setState(() => _stopped = stopped);
  }

  Future<void> _dismissStopped() async {
    final vault = ref.read(vaultControllerProvider);
    if (vault is! VaultOpen) return;
    setState(() => _stopped = null);
    await ref.read(syncMarksProvider)(vault.session).clearStopped();
  }

  Future<void> _checkDrive() async {
    final available = await ref.read(driveAuthProvider).isAvailable();
    if (mounted) setState(() => _driveAvailable = available);
  }

  /// Bu ekranın kasası: açık kasanın kimliği, yeni telefonda `null`. Ekran
  /// durumu tutmuyorsa (kasa kilitlendi) işlem yapılmaz.
  ({Uint8List? id})? _vaultId() {
    return switch (ref.read(vaultControllerProvider)) {
      VaultOpen(:final session) when !widget.newPhone => (
        id: session.header.vaultId,
      ),
      VaultNotSetUp() when widget.newPhone => (id: null),
      _ => null,
    };
  }

  @override
  void dispose() {
    _folder.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      !_busy &&
      _folder.text.trim().isNotEmpty &&
      _username.text.isNotEmpty &&
      _password.text.isNotEmpty;

  Future<void> _connect() async {
    if (!_canSubmit) return;
    final l10n = AppLocalizations.of(context);
    final uri = Uri.tryParse(_folder.text.trim());
    if (uri == null || !isSecureServiceUrl(uri)) {
      setState(() {
        _folderError = l10n.syncFolderInvalid;
        _error = null;
      });
      return;
    }
    final vault = _vaultId();
    if (vault == null) return;
    final vaultId = vault.id;
    final settings = WebDavSyncSettings(
      folder: uri,
      username: _username.text,
      appPassword: _password.text,
    );
    setState(() {
      _busy = true;
      _folderError = null;
      _error = null;
    });
    final FolderState folder;
    try {
      folder = await ref.read(syncServiceProvider).inspect(settings, vaultId);
    } on SyncTransportException catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = syncFailureText(l10n, error.kind);
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _proceed(folder, settings, confirmed: false);
  }

  /// Google Drive: açıklama penceresi (yeni telefonda yok), hesap seçimi ve
  /// izin, sonra uygulama klasörü denetlenir. Vazgeçilirse bir şey yazılmaz.
  Future<void> _connectDrive() async {
    if (_busy) return;
    final l10n = AppLocalizations.of(context);
    final vault = _vaultId();
    if (vault == null) return;
    if (!widget.newPhone) {
      final go = await showKkConfirm(
        context,
        title: l10n.syncDriveConfirmTitle,
        message: l10n.syncDriveConfirmBody,
        confirmLabel: l10n.syncDriveChooseAccount,
        cancelLabel: l10n.syncCancel,
      );
      if (!go || !mounted) return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final driveAuth = ref.read(driveAuthProvider);
    SyncSettings? connected;
    try {
      final settings = connected = await connectDrive(ref);
      // Kasa bu arada kilitlendiyse ekran gitmiştir; klasöre bakılmaz.
      if (settings == null || !mounted) return;
      final folder = await ref
          .read(syncServiceProvider)
          .inspect(settings, vault.id);
      if (!mounted) return;
      setState(() => _busy = false);
      await _proceed(folder, settings, confirmed: true);
    } on SyncTransportException catch (error) {
      if (mounted) {
        setState(() => _error = syncFailureText(l10n, error.kind, drive: true));
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
      // Masaüstünde izin "Bağlan"da saklanır. Senkron açılmadan bırakıldıysa
      // (karışık klasör, katılmaktan vazgeçme, klasör hatası) bu cihazda
      // kalmasın; kapatma düğmesi senkron kapalıyken yok. Yeni telefonda izin
      // kasa kurulana dek yalnızca bellekte, ona dokunulmaz.
      if (connected is DriveSyncSettings && !widget.newPhone && mounted) {
        final now = ref.read(settingsControllerProvider)?.sync;
        if (now is! DriveSyncSettings || now.account != connected.account) {
          await driveAuth.forget(connected.account);
        }
      }
    }
  }

  /// Klasörün durumuna göre: aç, katıl, ya da neden açılmadığını söyle.
  /// [confirmed] ise açıklama penceresi zaten gösterildi.
  Future<void> _proceed(
    FolderState folder,
    SyncSettings settings, {
    required bool confirmed,
  }) async {
    final l10n = AppLocalizations.of(context);
    final drive = settings is DriveSyncSettings;
    if (widget.newPhone) return await _setUpFrom(folder, settings);
    switch (folder) {
      case FolderEmpty() || FolderSameVault():
        if (confirmed) {
          await _enable(settings);
        } else {
          await _confirmAndEnable(settings);
        }
      case FolderOtherVault(:final newest):
        await _offerJoin(newest, settings);
      case FolderMixedVaults():
        await showSyncInfo(
          context,
          title: drive ? l10n.syncMixedDriveTitle : l10n.syncMixedTitle,
          message: drive ? l10n.syncMixedDriveBody : l10n.syncMixedBody,
        );
    }
  }

  /// Klasörde başka kasa var: bu telefon o kasaya katılabilir. Önce
  /// seçenek, sonra ana parolanın değişeceği uyarısı; vazgeçilirse bir şey
  /// yazılmaz.
  Future<void> _offerJoin(BackupFile newest, SyncSettings settings) async {
    final l10n = AppLocalizations.of(context);
    final join = await showKkConfirm(
      context,
      title: l10n.syncOtherVaultTitle,
      message: l10n.syncOtherVaultBody,
      confirmLabel: l10n.syncJoinButton,
      cancelLabel: l10n.syncCancel,
    );
    if (!join || !mounted) return;
    final confirmed = await showKkConfirm(
      context,
      title: l10n.syncJoinWarnTitle,
      message: l10n.syncJoinWarnBody,
      confirmLabel: l10n.syncJoinConfirm,
      cancelLabel: l10n.syncCancel,
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    await context.push(
      AppRoutes.syncJoin,
      extra: SyncRestoreRequest(file: newest, sync: settings),
    );
  }

  Future<void> _setUpFrom(FolderState folder, SyncSettings settings) async {
    final l10n = AppLocalizations.of(context);
    final drive = settings is DriveSyncSettings;
    switch (folder) {
      case FolderEmpty() || FolderSameVault():
        setState(
          () => _error = drive ? l10n.syncNoDriveFiles : l10n.syncNoFiles,
        );
      case FolderOtherVault(:final newest):
        await context.push(
          AppRoutes.restore,
          extra: SyncRestoreRequest(file: newest, sync: settings),
        );
      case FolderMixedVaults():
        await showSyncInfo(
          context,
          title: drive ? l10n.syncMixedDriveTitle : l10n.syncMixedTitle,
          message: drive ? l10n.syncMixedDriveBody : l10n.syncMixedSetupBody,
        );
    }
  }

  Future<void> _confirmAndEnable(SyncSettings settings) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showKkConfirm(
      context,
      title: l10n.syncConfirmTitle,
      message: l10n.syncConfirmBody,
      confirmLabel: l10n.syncConfirmOn,
      cancelLabel: l10n.syncCancel,
    );
    if (!confirmed || !mounted) return;
    await _enable(settings);
  }

  Future<void> _enable(SyncSettings settings) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    // Ekrandan çıkılsa da kullanılabilsin diye önceden alınır.
    final controller = ref.read(syncControllerProvider.notifier);
    final service = ref.read(syncServiceProvider);
    final marksFactory = ref.read(syncMarksProvider);
    final clock = ref.read(syncClockProvider);
    final settingsController = ref.read(settingsControllerProvider.notifier);
    final vault = ref.read(vaultControllerProvider);
    if (vault is! VaultOpen) return;
    // Bu cihazı ya da bütün cihazları durduran eski notlar önce silinir;
    // silinemezse açılmaz, yoksa ilk eşitleme hemen yeniden durdururdu.
    // Tasarım: resources/docs/senkron-durdurma.md.
    try {
      await service.clearStopNotes(settings);
    } on SyncTransportException catch (error) {
      if (mounted) {
        setState(
          () => _error = syncFailureText(
            l10n,
            error.kind,
            drive: settings is DriveSyncSettings,
          ),
        );
      }
      return;
    }
    try {
      final marks = marksFactory(vault.session);
      await marks.writeEnabledAt(clock());
      await marks.clearStopped();
      await settingsController.setSync(settings);
    } on VaultLockedException {
      return;
    }
    snack(l10n.syncEnabled);
    final status = await controller.syncNow();
    final error = syncStatusError(
      l10n,
      status,
      drive: settings is DriveSyncSettings,
    );
    if (error != null) snack(error);
  }

  @override
  Widget build(BuildContext context) {
    if (!_webDav) return _buildChoice(context);
    // Geri, yer seçimine döner.
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !_busy) {
          setState(() {
            _webDav = false;
            _error = null;
            _folderError = null;
          });
        }
      },
      child: _buildWebDav(context),
    );
  }

  Widget _buildChoice(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final available = _driveAvailable;
    final error = _error;
    final stopped = _stopped;
    return KkScaffold(
      appBar: kkAppBar(
        context,
        title: widget.newPhone ? l10n.setupFromSync : l10n.syncTitle,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          0,
          8,
          0,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          if (stopped != null) ...[
            KkStatusCard(
              tone: KkTone.warn,
              icon: Icons.cloud_off_rounded,
              title: l10n.syncStoppedBy(stopped.byName ?? stopped.by),
              subtitle: l10n.syncStoppedAt(
                DateFormat.yMMMd(
                  Localizations.localeOf(context).toLanguageTag(),
                ).add_Hm().format(stopped.at.toLocal()),
              ),
              onClose: () => unawaited(_dismissStopped()),
              closeLabel: l10n.addClose,
            ),
            const SizedBox(height: 12),
          ],
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: GlassSurface(
              padding: const EdgeInsets.all(16),
              child: Text(
                widget.newPhone
                    ? l10n.syncChooseSetupIntro
                    : l10n.syncChooseIntro,
                style: theme.textTheme.bodyMedium,
              ),
            ),
          ),
          if (_busy) const LinearProgressIndicator(),
          KkSection(
            title: l10n.syncWhereTitle,
            children: [
              ListTile(
                leading: const KkIconBox(icon: Icons.add_to_drive_rounded),
                title: Text(l10n.syncDriveOption),
                subtitle: KkRowSubtitle(switch ((
                  available,
                  ref.watch(platformCapabilitiesProvider).playServices,
                )) {
                  (false, true) => l10n.syncDriveUnavailable,
                  (false, false) => l10n.syncDriveUnavailableDesktop,
                  (_, true) => l10n.syncDriveOptionHelp,
                  (_, false) => l10n.syncDriveOptionHelpDesktop,
                }),
                trailing: const Icon(Icons.chevron_right_rounded),
                enabled: available ?? false,
                onTap: _busy ? null : () => unawaited(_connectDrive()),
              ),
              ListTile(
                leading: const KkIconBox(icon: Icons.dns_rounded),
                title: Text(l10n.syncWebDavOption),
                subtitle: KkRowSubtitle(l10n.syncWebDavOptionHelp),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: _busy
                    ? null
                    : () => setState(() {
                        _webDav = true;
                        _error = null;
                      }),
              ),
            ],
          ),
          if (error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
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

  Widget _buildWebDav(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return KkScaffold(
      appBar: kkAppBar(
        context,
        title: widget.newPhone ? l10n.setupFromSync : l10n.syncTitle,
      ),
      bottomNavigationBar: ListenableBuilder(
        listenable: Listenable.merge([_folder, _username, _password]),
        builder: (context, _) => KkBottomAction(
          label: l10n.syncConnect,
          busy: _busy,
          onPressed: _canSubmit ? _connect : null,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassSurface(
              padding: const EdgeInsets.all(16),
              child: Text(
                widget.newPhone ? l10n.syncSetupIntro : l10n.syncIntro,
                style: theme.textTheme.bodyMedium,
              ),
            ),
            const SizedBox(height: 12),
            KkFieldCard(
              child: SecretField(
                controller: _folder,
                label: l10n.syncFolderLabel,
                obscure: false,
                plain: PlainKeyboard.url,
                enabled: !_busy,
                helperText: l10n.syncFolderHelp,
                errorText: _folderError,
                textInputAction: TextInputAction.next,
                onChanged: (_) {
                  if (_folderError != null) {
                    setState(() => _folderError = null);
                  }
                },
              ),
            ),
            KkFieldCard(
              child: SecretField(
                controller: _username,
                label: l10n.syncUsernameLabel,
                obscure: false,
                plain: PlainKeyboard.text,
                enabled: !_busy,
                textInputAction: TextInputAction.next,
              ),
            ),
            KkFieldCard(
              child: SecretField(
                controller: _password,
                label: l10n.syncAppPasswordLabel,
                enabled: !_busy,
                helperText: l10n.syncAppPasswordHelp,
                errorText: _error,
                onSubmitted: (_) => unawaited(_connect()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
