import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/core/platform/platform_capabilities.dart';
import 'package:keykey/features/lock/application/vault_controller.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Kasa dosyası okunamıyor. Dosyaya dokunulmaz, kullanıcı veri kaybetmez.
/// Geçici hatada (meşgul, dolu disk) depolamayı temizlemek önerilmez.
class UnavailableScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(vaultControllerProvider);
    final transient = status is VaultUnavailable && status.transient;
    final desktop = ref.watch(platformCapabilitiesProvider).desktopLockRules;
    final theme = Theme.of(context);
    return KkScaffold(
      body: SafeArea(
        child: Center(
          // Uzun açıklama küçük ekranda ve büyük yazıda kayabilsin.
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: GlassSurface(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: 56,
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    transient
                        ? l10n.unavailableTransientTitle
                        : l10n.unavailableTitle,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    transient
                        ? l10n.unavailableTransientMessage
                        : desktop
                        ? l10n.unavailableMessageWindows
                        : l10n.unavailableMessage,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
