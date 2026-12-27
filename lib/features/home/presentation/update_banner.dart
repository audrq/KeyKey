import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/kk_sheet.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/app/web_page.dart';
import 'package:keykey/features/settings/application/update_controller.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Ana sayfanın üstünde yeni sürüm şeridi (yalnızca kurulum dosyasıyla
/// kurulan Windows KeyKey): Yenilikler, Kur, kapat (= bu sürümü atla).
class UpdateBanner extends ConsumerWidget {
  const new({super.key});

  Future<void> _install(
    BuildContext context,
    WidgetRef ref,
    String version,
  ) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showKkConfirm(
      context,
      title: l10n.updateConfirmTitle(version),
      message: l10n.updateConfirmBody,
      confirmLabel: l10n.updateConfirmInstall,
      cancelLabel: l10n.updateCancel,
    );
    if (!confirmed) return;
    await ref.read(updateControllerProvider.notifier).install();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final update = ref.watch(updateControllerProvider);
    final release = update.available;
    if (release == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final busy = update.progress != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KkStatusCard(
        tone: update.failed ? KkTone.bad : KkTone.good,
        icon: Icons.system_update_rounded,
        title: l10n.updateAvailable(release.version),
        subtitle: busy
            ? l10n.updateDownloading
            : update.failed
            ? l10n.updateFailed
            : null,
        progress: update.progress,
        onClose: busy
            ? null
            : () =>
                  unawaited(ref.read(updateControllerProvider.notifier).skip()),
        closeLabel: l10n.updateSkip,
        action: Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => unawaited(
                openWebPage(context, ref, whatsNewPage(context, release.page)),
              ),
              child: Text(l10n.updateWhatsNew),
            ),
            FilledButton(
              onPressed: busy
                  ? null
                  : () => unawaited(_install(context, ref, release.version)),
              child: Text(l10n.updateInstall),
            ),
          ],
        ),
      ),
    );
  }
}
