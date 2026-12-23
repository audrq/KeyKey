import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_entrance.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/app/ui/kk_switch.dart';
import 'package:keykey/app/web_page.dart';
import 'package:keykey/core/platform/app_packages.dart';
import 'package:keykey/core/platform/desktop_bridge.dart';
import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/core/platform/sensitive_clipboard.dart';
import 'package:keykey/core/vault/biometric_bridge.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/presentation/confirm_identity.dart';
import 'package:keykey/features/autofill/presentation/autofill_setup_section.dart';
import 'package:keykey/features/autofill/presentation/desktop_quick_fill_section.dart';
import 'package:keykey/features/backup/presentation/backup_section.dart';
import 'package:keykey/features/backup/presentation/backup_status_card.dart';
import 'package:keykey/features/backup/presentation/transfer_section.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/features/lock/presentation/biometric_words.dart';
import 'package:keykey/features/lock/presentation/lock_button.dart';
import 'package:keykey/features/settings/application/recovery_renewal_notice.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/settings/application/theme_controller.dart';
import 'package:keykey/features/settings/application/update_controller.dart';
import 'package:keykey/features/settings/data/app_settings.dart';
import 'package:keykey/features/sync/presentation/sync_screen.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const new({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  BiometricSupport _support = BiometricSupport.unavailable;
  bool _biometricEnabled = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadBiometric());
    _scheduleRenewalNotice();
  }

  /// Yeni kurtarma anahtarı doğrulanmadan kasa kilitlendiyse, kilit
  /// açılınca bir kez söylenir: not alınan anahtar geçersiz, eskisi geçerli.
  void _scheduleRenewalNotice() {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || ref.read(vaultControllerProvider) is! VaultOpen) return;
      if (!ref.read(recoveryRenewalInterruptedProvider.notifier).take()) {
        return;
      }
      final l10n = AppLocalizations.of(context);
      final retry = await showKkConfirm(
        context,
        title: l10n.newRecoveryInterruptedTitle,
        message: l10n.newRecoveryInterruptedBody,
        confirmLabel: l10n.newRecoveryRetry,
        cancelLabel: l10n.newRecoveryInterruptedClose,
      );
      if (retry && mounted) unawaited(context.push(AppRoutes.newRecoveryKey));
    });
  }

  Future<void> _loadBiometric() async {
    final controller = ref.read(vaultControllerProvider.notifier);
    final support = await controller.biometricSupport();
    final enabled = await controller.isBiometricUsable();
    if (!mounted) return;
    setState(() {
      _support = support;
      _biometricEnabled = enabled;
    });
  }

  BiometricWords _words(AppLocalizations l10n) => BiometricWords(
    l10n,
    hello: ref.read(platformCapabilitiesProvider).windowsHello,
  );

  Future<void> _setBiometric({required bool enable}) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final words = _words(l10n);
    final controller = ref.read(vaultControllerProvider.notifier);
    setState(() => _busy = true);
    try {
      if (enable) {
        final outcome = await controller.enableBiometric(
          BiometricTexts(
            title: l10n.biometricEnableTitle,
            negativeButton: l10n.biometricCancel,
          ),
        );
        final message = switch (outcome) {
          BiometricSuccess() || BiometricCancelled() => null,
          BiometricLockedOut() => l10n.biometricEnableLockedOut,
          BiometricInvalidated() || BiometricFailed() => words.enableFailed,
        };
        if (message != null) {
          snack(message);
        }
      } else {
        await controller.disableBiometric();
      }
    } on Exception {
      snack(words.enableFailed);
    } finally {
      // Pencere açıkken kasa kilitlenip ekran kapanmış olabilir.
      if (mounted) await _loadBiometric();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Açmak serbesttir. Kapatmak kimlik doğrulaması ister, yoksa kilidi açık
  /// telefonu eline alan biri ayarı kapatıp kodları görebilirdi.
  Future<void> _setOtpRequireAuth({required bool value}) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    if (!value && !await confirmIdentity(context, ref)) return;
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .setOtpRequireAuth(value: value);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      snack(l10n.loginSaveFailed);
    }
  }

  Future<void> _setAutofillCopyOtp({required bool value}) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .setAutofillCopyOtp(value: value);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      snack(l10n.loginSaveFailed);
    }
  }

  Future<void> _setAutofillVerifySites({required bool value}) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .setAutofillVerifySites(value: value);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      snack(l10n.loginSaveFailed);
    }
  }

  Future<void> _setPlainKeyboard({required bool value}) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .setPlainKeyboard(value: value);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      snack(l10n.loginSaveFailed);
    }
  }

  static String _backgroundLockName(
    AppLocalizations l10n,
    BackgroundLock lock,
  ) => switch (lock) {
    BackgroundLock.immediately => l10n.backgroundLockImmediately,
    BackgroundLock.seconds30 => l10n.backgroundLockSeconds30,
    BackgroundLock.minute1 => l10n.backgroundLockMinute1,
  };

  /// Alttan açılan pencerede Hemen / 30 saniye / 1 dakika; seçilmeden
  /// kapatılırsa süre değişmez.
  Future<void> _checkNow() async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final result = await container
        .read(updateControllerProvider.notifier)
        .checkNow();
    snack(switch (result) {
      UpdateCheckResult.available => l10n.updateFound(
        container.read(updateControllerProvider).available?.version ?? '',
      ),
      UpdateCheckResult.upToDate => l10n.updateUpToDate,
      UpdateCheckResult.failed => l10n.updateCheckFailed,
    });
  }

  static String _desktopLockName(
    AppLocalizations l10n,
    DesktopLock lock, {
    bool short = false,
  }) {
    if (lock == DesktopLock.untilSystemLock) {
      return short
          ? l10n.desktopLockUntilSystemLockShort
          : l10n.desktopLockUntilSystemLock;
    }
    final minutes = lock.idleLimit?.inMinutes;
    if (minutes == null) {
      return short ? l10n.desktopLockOnHideShort : l10n.desktopLockOnHide;
    }
    return short
        ? l10n.desktopLockIdleShort(minutes)
        : l10n.desktopLockIdle(minutes);
  }

  Future<void> _chooseDesktopLock(DesktopLock current) async {
    final l10n = AppLocalizations.of(context);
    final chosen = await _choose<DesktopLock>(
      title: l10n.desktopLockTitle,
      note: l10n.desktopLockHelp,
      options: DesktopLock.values,
      current: current,
      label: (lock) => _desktopLockName(l10n, lock),
    );
    if (!mounted || chosen == null || chosen == current) return;
    await ref
        .read(desktopSettingsProvider.notifier)
        .change((s) => s.copyWith(lock: chosen));
  }

  Future<void> _chooseBackgroundLock(BackgroundLock current) async {
    final l10n = AppLocalizations.of(context);
    final snack = kkSnackFor(context);
    final chosen = await _choose<BackgroundLock>(
      title: l10n.settingsBackgroundLock,
      note: ref.read(platformCapabilitiesProvider).desktopLockRules
          ? l10n.settingsBackgroundLockHelpWindows
          : l10n.settingsBackgroundLockHelp,
      options: BackgroundLock.values,
      current: current,
      label: (lock) => _backgroundLockName(l10n, lock),
    );
    if (!mounted || chosen == null || chosen == current) return;
    try {
      await ref
          .read(settingsControllerProvider.notifier)
          .setBackgroundLock(chosen);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on Exception {
      snack(l10n.loginSaveFailed);
    }
  }

  /// Alttan açılan seçim penceresi; seçilmeden kapatılırsa `null`.
  Future<T?> _choose<T>({
    required String title,
    required List<T> options,
    required T current,
    required String Function(T) label,
    String? note,
  }) => showKkSheet<T>(
    context,
    builder: (context) {
      final accent = KkGlass.of(context).accent;
      final textTheme = Theme.of(context).textTheme;
      return SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              if (note != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(note, style: textTheme.bodyMedium),
                ),
              for (final option in options)
                ListTile(
                  title: Text(label(option)),
                  selected: option == current,
                  trailing: option == current
                      ? Icon(Icons.check_rounded, color: accent)
                      : null,
                  onTap: () => Navigator.pop(context, option),
                ),
            ],
          ),
        ),
      );
    },
  );

  static String _themeName(AppLocalizations l10n, ThemeMode mode) =>
      switch (mode) {
        ThemeMode.system => l10n.themeSystem,
        ThemeMode.light => l10n.themeLight,
        ThemeMode.dark => l10n.themeDark,
      };

  /// Alttan açılan pencerede Sistem / Açık / Koyu; seçilmeden kapatılırsa
  /// tema değişmez.
  Future<void> _chooseTheme(ThemeMode current) async {
    final l10n = AppLocalizations.of(context);
    final chosen = await _choose<ThemeMode>(
      title: l10n.settingsTheme,
      options: ThemeMode.values,
      current: current,
      label: (mode) => _themeName(l10n, mode),
    );
    // Pencere açıkken ekran kapanmış olabilir (ör. kasa kilitlendi).
    if (!mounted || chosen == null) return;
    await ref.read(themeModeProvider.notifier).select(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Ekran kilit boyunca açık kaldıysa uyarı kasa açılınca çıkar.
    ref.listen(vaultControllerProvider, (previous, next) {
      if (previous is! VaultOpen && next is VaultOpen) _scheduleRenewalNotice();
    });
    if (ref.watch(settingsLoadFailedProvider)) {
      return KkScaffold(
        glow: KkGlass.of(context).glow,
        appBar: kkRootAppBar(
          context,
          title: l10n.navSettings,
          actions: const [KkLockButton()],
        ),
        body: KkLoadFailed(
          onRetry: () =>
              unawaited(ref.read(settingsControllerProvider.notifier).retry()),
        ),
      );
    }
    final settings = ref.watch(settingsControllerProvider);
    final capabilities = ref.watch(platformCapabilitiesProvider);
    final version = ref.watch(appVersionProvider).value;
    final desktop = ref.watch(desktopSettingsProvider).value;
    // Bilgisayarda boşta kilidi yalnızca Windows köprüsü varken.
    final desktopLock = ref.watch(desktopBridgeProvider) == null
        ? null
        : desktop?.lock;
    final themeMode = ref.watch(themeModeProvider);
    return KkScaffold(
      glow: KkGlass.of(context).glow,
      appBar: kkRootAppBar(
        context,
        title: l10n.navSettings,
        actions: const [KkLockButton()],
      ),
      body: KkEntranceScope(
        // Tembel liste değil: ekrandan çıkan üst satırlar atılırsa yalnızca
        // klavyeyle gezen biri Tab ve Shift+Tab ile onlara dönemiyordu.
        child: SingleChildScrollView(
          // Altta: yüzen menü.
          padding: EdgeInsets.only(bottom: navClearance(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, section) in [
                const BackupStatusCard(),
                KkSection(
                  title: l10n.settingsGroupLock,
                  children: [
                    ListTile(
                      leading: const KkIconBox(icon: Icons.password_rounded),
                      title: Text(l10n.changePasswordTitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.changePassword),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.key_rounded),
                      title: Text(l10n.newRecoveryTitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.newRecoveryKey),
                    ),
                    if (_support == BiometricSupport.available)
                      KkSwitchTile(
                        infoTitle: _words(l10n).setting,
                        info: _words(l10n).settingHint,
                        secondary: const KkIconBox(
                          icon: Icons.fingerprint_rounded,
                        ),
                        title: Text(_words(l10n).setting),
                        value: _biometricEnabled,
                        onChanged: _busy
                            ? null
                            : (value) => _setBiometric(enable: value),
                      ),
                    if (_support == BiometricSupport.notEnrolled)
                      ListTile(
                        enabled: false,
                        leading: const KkIconBox(
                          icon: Icons.fingerprint_rounded,
                        ),
                        title: Text(_words(l10n).setting),
                        subtitle: KkRowSubtitle(_words(l10n).notEnrolled),
                      ),
                    // Windows: bilgisayar boşta kalınca kilit (Faz 8).
                    if (desktopLock != null)
                      ListTile(
                        leading: const KkIconBox(
                          icon: Icons.desktop_windows_rounded,
                        ),
                        title: Text(l10n.desktopLockTitle),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _desktopLockName(l10n, desktopLock, short: true),
                            ),
                            KkInfoButton(
                              title: l10n.desktopLockTitle,
                              info: l10n.desktopLockHelp,
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                        onTap: () => unawaited(_chooseDesktopLock(desktopLock)),
                      ),
                    if (desktopLock == null ||
                        desktopLock == DesktopLock.onHide)
                      ListTile(
                        leading: const KkIconBox(icon: Icons.timer_rounded),
                        title: Text(l10n.settingsBackgroundLock),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _backgroundLockName(
                                l10n,
                                settings?.backgroundLock ??
                                    BackgroundLock.immediately,
                              ),
                            ),
                            KkInfoButton(
                              title: l10n.settingsBackgroundLock,
                              info: capabilities.desktopLockRules
                                  ? l10n.settingsBackgroundLockHelpWindows
                                  : l10n.settingsBackgroundLockHelp,
                            ),
                            const Icon(Icons.chevron_right_rounded),
                          ],
                        ),
                        enabled: settings != null,
                        onTap: settings == null
                            ? null
                            : () => unawaited(
                                _chooseBackgroundLock(settings.backgroundLock),
                              ),
                      ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.lock_rounded),
                      title: Text(l10n.settingsLockNow),
                      onTap: () =>
                          ref.read(vaultControllerProvider.notifier).lock(),
                    ),
                  ],
                ),
                KkSection(
                  title: l10n.settingsGroupPrivacy,
                  children: [
                    KkSwitchTile(
                      infoTitle: l10n.settingsOtpRequireAuth,
                      info: l10n.settingsOtpRequireAuthHelp,
                      secondary: const KkIconBox(icon: Icons.shield_rounded),
                      title: Text(l10n.settingsOtpRequireAuth),
                      value: settings?.otpRequireAuth ?? false,
                      onChanged: settings == null
                          ? null
                          : (value) => _setOtpRequireAuth(value: value),
                    ),
                    if (capabilities.plainKeyboardSetting)
                      KkSwitchTile(
                        infoTitle: l10n.settingsPlainKeyboard,
                        info: l10n.settingsPlainKeyboardHelp,
                        secondary: const KkIconBox(
                          icon: Icons.keyboard_rounded,
                        ),
                        title: Text(l10n.settingsPlainKeyboard),
                        value: settings?.plainKeyboard ?? false,
                        onChanged: settings == null
                            ? null
                            : (value) =>
                                  unawaited(_setPlainKeyboard(value: value)),
                      ),
                  ],
                ),
                if (capabilities.quickFill) const DesktopQuickFillSection(),
                if (capabilities.autofill)
                  AutofillSetupSection(
                    children: [
                      KkSwitchTile(
                        infoTitle: l10n.settingsAutofillCopyOtp,
                        info: l10n.settingsAutofillCopyOtpHelp(
                          SensitiveClipboard.clearAfter.inSeconds,
                        ),
                        secondary: const KkIconBox(
                          icon: Icons.content_paste_go_rounded,
                        ),
                        title: Text(l10n.settingsAutofillCopyOtp),
                        value: settings?.autofillCopyOtp ?? false,
                        onChanged: settings == null
                            ? null
                            : (value) =>
                                  unawaited(_setAutofillCopyOtp(value: value)),
                      ),
                      KkSwitchTile(
                        infoTitle: l10n.settingsAutofillVerifySites,
                        info: l10n.settingsAutofillVerifySitesHelp,
                        secondary: const KkIconBox(
                          icon: Icons.travel_explore_rounded,
                        ),
                        title: Text(l10n.settingsAutofillVerifySites),
                        value: settings?.autofillVerifySites ?? false,
                        onChanged: settings == null
                            ? null
                            : (value) => unawaited(
                                _setAutofillVerifySites(value: value),
                              ),
                      ),
                    ],
                  ),
                const BackupSection(),
                const SyncSection(),
                const TransferSection(),
                KkSection(
                  title: l10n.settingsGroupAppearance,
                  children: [
                    ListTile(
                      leading: const KkIconBox(icon: Icons.contrast_rounded),
                      title: Text(l10n.settingsTheme),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_themeName(l10n, themeMode)),
                          const Icon(Icons.chevron_right_rounded),
                        ],
                      ),
                      onTap: () => unawaited(_chooseTheme(themeMode)),
                    ),
                  ],
                ),
                KkSection(
                  title: l10n.settingsGroupAbout,
                  children: [
                    ListTile(
                      leading: const KkIconBox(icon: Icons.info_rounded),
                      title: Text(l10n.settingsVersion),
                      trailing: Text(version ?? ''),
                    ),
                    if (capabilities.updateCheck) ...[
                      KkSwitchTile(
                        infoTitle: l10n.settingsCheckUpdates,
                        info: l10n.settingsCheckUpdatesHelp,
                        secondary: const KkIconBox(icon: Icons.update_rounded),
                        title: Text(l10n.settingsCheckUpdates),
                        value: desktop?.checkUpdates ?? false,
                        onChanged: desktop == null
                            ? null
                            : (value) => unawaited(
                                ref
                                    .read(desktopSettingsProvider.notifier)
                                    .change(
                                      (s) => s.copyWith(checkUpdates: value),
                                    ),
                              ),
                      ),
                      ListTile(
                        leading: const KkIconBox(
                          icon: Icons.system_update_rounded,
                        ),
                        title: Text(l10n.settingsCheckNow),
                        onTap: () => unawaited(_checkNow()),
                      ),
                    ],
                    ListTile(
                      leading: const KkIconBox(
                        icon: Icons.auto_stories_rounded,
                      ),
                      title: Text(l10n.settingsShowIntro),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.intro),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.code_rounded),
                      title: Text(l10n.aboutSource),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => unawaited(
                        openWebPage(context, ref, Uri.parse(keyKeyRepository)),
                      ),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.bug_report_rounded),
                      title: Text(l10n.aboutIssues),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => unawaited(
                        openWebPage(
                          context,
                          ref,
                          Uri.parse('$keyKeyRepository/issues'),
                        ),
                      ),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.gavel_rounded),
                      title: Text(l10n.termsTitle),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.settingsTerms),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.privacy_tip_rounded),
                      title: Text(l10n.aboutPrivacy),
                      trailing: const Icon(Icons.open_in_new_rounded),
                      onTap: () => unawaited(
                        openWebPage(context, ref, privacyPage(context)),
                      ),
                    ),
                    ListTile(
                      leading: const KkIconBox(icon: Icons.description_rounded),
                      title: Text(l10n.settingsLicenses),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => context.push(AppRoutes.licenses),
                    ),
                  ],
                ),
              ].indexed)
                KkEntrance(index: i, child: section),
            ],
          ),
        ),
      ),
    );
  }
}
