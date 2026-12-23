import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/presentation/vault_search_results.dart';

/// Süzülmüş kayıtları türlerine göre bölümler hâlinde gösteren alt ekran:
/// klasör ve favoriler ekranlarının ortak düzeni.
class VaultSectionsScreen extends ConsumerWidget {
  const new({required this.title, required this.filter, super.key});

  final String title;

  /// Sıralama dışındaki süzgeç; sıralama ayardan gelir.
  final LoginFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(vaultEntriesProvider);
    final sort = watchVaultSort(ref);
    return KkScaffold(
      glow: KkGlass.of(context).glow,
      appBar: kkAppBar(context, title: title),
      body: switch (state) {
        VaultEntriesLoading() => const Center(
          child: CircularProgressIndicator(),
        ),
        VaultEntriesFailed() => KkLoadFailed(
          onRetry: () => retryVaultEntries(ref),
        ),
        VaultEntriesLoaded(:final indexed) => CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(top: 4, bottom: navClearance(context)),
              sliver: VaultEntrySections(
                entries: filterEntries(indexed, filter.copyWith(sort: sort)),
              ),
            ),
          ],
        ),
      },
    );
  }
}

/// Bir klasördeki parolalar, kartlar ve notlar (tasarım belgesi, "Klasör").
/// Çöpe giden ya da klasörden çıkan kayıt hemen düşer.
class FolderScreen extends StatelessWidget {
  const new({required this.name, super.key});

  final String name;

  @override
  Widget build(BuildContext context) => VaultSectionsScreen(
    title: name,
    filter: LoginFilter(folder: name),
  );
}
