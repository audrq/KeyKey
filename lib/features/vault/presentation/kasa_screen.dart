import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/desktop_shortcuts.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_empty_state.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_menu.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_split_view.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/features/lock/presentation/lock_button.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/presentation/vault_search_results.dart';
import 'package:keykey/features/vault/presentation/wallet_card.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

enum _KasaAction { report }

/// Kasa sekmesinin özeti (tasarım belgesi, "Kasa"): arama, favori karoları,
/// parolalar, kart yüzleri, notlar, klasörler ve çöp kutusu. Kaydı olmayan
/// türün bölümü görünmez. Aramaya yazılınca bölümlerin yerini türlere göre
/// gruplu sonuçlar alır.
class KasaScreen extends ConsumerStatefulWidget {
  const new({super.key});

  /// Özette en çok bu kadar favori karosu, parola ve not satırı durur.
  static const favoriteLimit = 10;
  static const loginLimit = 5;
  static const noteLimit = 3;

  @override
  ConsumerState<KasaScreen> createState() => _KasaScreenState();
}

class _KasaScreenState extends ConsumerState<KasaScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Ctrl+F: özet başa döner, arama kutusu odaklanır.
  void _focusSearch() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _searchFocus.requestFocus();
  }

  void _open(String location) => unawaited(kkOpenItem(context, location));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(vaultEntriesProvider);
    final loginsReady = ref.watch(
      loginsControllerProvider.select((state) => state is LoginsLoaded),
    );
    return DesktopCommandScope(
      commands: DesktopCommands(search: _focusSearch),
      child: KkScaffold(
        glow: KkGlass.of(context).glow,
        appBar: kkRootAppBar(
          context,
          title: l10n.navVault,
          actions: [
            KkBarSearchButton(
              tooltip: l10n.vaultSearch,
              scrollController: _scroll,
              focusNode: _searchFocus,
            ),
            KkMenuButton<_KasaAction>(
              tooltip: l10n.screenMore,
              onSelected: (action) => switch (action) {
                _KasaAction.report => _open(AppRoutes.vaultReport),
              },
              items: [
                KkMenuItem(
                  value: _KasaAction.report,
                  label: l10n.reportTitle,
                  icon: Icons.health_and_safety_outlined,
                  enabled: loginsReady,
                ),
              ],
            ),
            const KkLockButton(),
          ],
        ),
        body: switch (state) {
          VaultEntriesLoading() => const Center(
            child: CircularProgressIndicator(),
          ),
          VaultEntriesFailed() => KkLoadFailed(
            onRetry: () => retryVaultEntries(ref),
          ),
          VaultEntriesLoaded() => _loaded(context, l10n, state),
        },
      ),
    );
  }

  Widget _loaded(
    BuildContext context,
    AppLocalizations l10n,
    VaultEntriesLoaded state,
  ) {
    final active = sortEntries(
      state.entries.where((entry) => !entry.isTrashed).toList(),
      watchVaultSort(ref),
    );
    final trashed = state.trashed;
    if (active.isEmpty && trashed.isEmpty && state.unreadableCount == 0) {
      return KkEmptyState(
        icon: Icons.wallet_rounded,
        title: l10n.vaultEmptyTitle,
        body: l10n.vaultEmptyBody,
        action: FilledButton.icon(
          icon: const Icon(Icons.add_rounded),
          label: Text(l10n.vaultAddPassword),
          onPressed: () => _open(AppRoutes.vaultNew),
        ),
      );
    }
    final query = _search.text;
    final searching = query.trim().isNotEmpty;
    final scroll = CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: 4, bottom: navClearance(context)),
          sliver: SliverMainAxisGroup(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverToBoxAdapter(
                  child: SecretField(
                    controller: _search,
                    plain: PlainKeyboard.text,
                    focusNode: _searchFocus,
                    label: active.isEmpty
                        ? l10n.vaultSearchAll
                        : l10n.vaultSearchAllCount(active.length),
                    obscure: false,
                    search: true,
                    textInputAction: TextInputAction.search,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
              ),
              if (state.unreadableCount > 0)
                SliverPadding(
                  padding: const EdgeInsets.only(top: 12),
                  sliver: SliverToBoxAdapter(
                    child: KkStatusCard(
                      tone: KkTone.bad,
                      icon: Icons.warning_amber_rounded,
                      title: l10n.vaultUnreadable(state.unreadableCount),
                    ),
                  ),
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 8)),
              if (searching)
                VaultSearchResults(query: query)
              else
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _sections(context, l10n, active, trashed),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (didPop, _) {
        // Geri tuşu önce aramayı kapatır, bölümler geri gelir.
        if (!didPop && searching) setState(_search.clear);
      },
      child: scroll,
    );
  }

  List<Widget> _sections(
    BuildContext context,
    AppLocalizations l10n,
    List<VaultEntry> active,
    List<VaultEntry> trashed,
  ) {
    List<VaultEntry> ofKind(VaultKind kind) =>
        active.where((entry) => entry.kind == kind).toList(growable: false);
    final favorites = active.where((entry) => entry.favorite).toList();
    final logins = ofKind(VaultKind.login);
    final cards = ofKind(VaultKind.card);
    final notes = ofKind(VaultKind.note);
    final folders = foldersOfEntries(active);
    const gap = SizedBox(height: 8);
    return [
      if (favorites.isNotEmpty) ...[
        KkSectionHeader(
          title: l10n.vaultFavorites,
          onMore: favorites.length > KasaScreen.favoriteLimit
              ? () => _open(AppRoutes.favorites)
              : null,
          moreLabel: l10n.vaultSeeAll,
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, entry)
                  in favorites.take(KasaScreen.favoriteLimit).indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                VaultEntryKkTile(
                  entry: entry,
                  location: vaultEntryLocation(entry),
                ),
              ],
            ],
          ),
        ),
        gap,
      ],
      if (logins.isNotEmpty) ...[
        KkSectionHeader(
          title: l10n.navPasswords,
          count: logins.length,
          onMore: () => _open(AppRoutes.logins),
          moreLabel: l10n.vaultSeeAll,
        ),
        KkGroup(
          children: [
            for (final entry in logins.take(KasaScreen.loginLimit))
              vaultEntryTile(entry),
          ],
        ),
        gap,
      ],
      if (cards.isNotEmpty) ...[
        KkSectionHeader(
          title: l10n.navCards,
          count: cards.length,
          onMore: () => _open(AppRoutes.cards),
          moreLabel: l10n.vaultSeeAll,
        ),
        SizedBox(
          height: WalletCard.height,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: cards.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) => switch (cards[index]) {
              CardEntry(:final item) => WalletCard(item: item),
              LoginEntry() || NoteEntry() => const SizedBox.shrink(),
            },
          ),
        ),
        gap,
      ],
      if (notes.isNotEmpty) ...[
        KkSectionHeader(
          title: l10n.navNotes,
          count: notes.length,
          onMore: () => _open(AppRoutes.notes),
          moreLabel: l10n.vaultSeeAll,
        ),
        KkGroup(
          children: [
            for (final entry in notes.take(KasaScreen.noteLimit))
              vaultEntryTile(entry),
          ],
        ),
        gap,
      ],
      if (folders.isNotEmpty) ...[
        KkSectionHeader(title: l10n.vaultFolders),
        KkGroup(
          children: [
            for (final folder in folders)
              _LinkRow(
                icon: Icons.folder_rounded,
                title: folder,
                trailing: l10n.vaultFolderCount(
                  active.where((entry) => entry.folder == folder).length,
                ),
                onTap: () => _open(AppRoutes.folder(folder)),
              ),
          ],
        ),
        gap,
      ],
      if (trashed.isNotEmpty) ...[
        KkSectionHeader(title: l10n.trashTitle),
        KkGroup(
          children: [
            for (final kind in VaultKind.values)
              if (trashed.where((entry) => entry.kind == kind).length
                  case final count when count > 0)
                _LinkRow(
                  icon: Icons.delete_outline_rounded,
                  title: switch (kind) {
                    VaultKind.login => l10n.vaultTrashLogins,
                    VaultKind.card => l10n.vaultTrashCards,
                    VaultKind.note => l10n.vaultTrashNotes,
                  },
                  trailing: '$count',
                  onTap: () => _open(AppRoutes.trashOf(kind)),
                ),
          ],
        ),
      ],
    ];
  }
}

/// Klasör ve çöp kutusu satırı: simge kutusu, ad, sağda soluk sayı ve "›".
class _LinkRow extends StatelessWidget {
  const new({
    required this.icon,
    required this.title,
    required this.trailing,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return ListTile(
      minTileHeight: KkSection.rowHeight,
      leading: KkIconBox(icon: icon),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trailing, style: TextStyle(color: muted)),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: muted),
        ],
      ),
      onTap: onTap,
    );
  }
}
