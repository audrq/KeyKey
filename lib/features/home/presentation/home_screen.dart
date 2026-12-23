import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/desktop_shortcuts.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/secret_field.dart';
import 'package:keykey/app/ui/glass_nav_bar.dart';
import 'package:keykey/app/ui/keykey_logo.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/kk_load_failed.dart';
import 'package:keykey/app/ui/kk_metrics.dart';
import 'package:keykey/app/ui/kk_split_view.dart';
import 'package:keykey/app/ui/kk_status_card.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/backup/application/backup_service.dart';
import 'package:keykey/features/backup/presentation/backup_reminder_banner.dart';
import 'package:keykey/features/home/application/greeting.dart';
import 'package:keykey/features/home/presentation/home_otp_section.dart';
import 'package:keykey/features/home/presentation/update_banner.dart';
import 'package:keykey/features/lock/presentation/lock_button.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/application/vault_health.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/features/vault/presentation/vault_search_results.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Ana sayfa (tasarım belgesi, "Ana sayfa"): selamlama ve kasanın özeti,
/// arama, yedek hatırlatması, kasa sağlığı, son kullanılanlar ve 2FA
/// kodları. İnternete çıkmaz; sızıntı denetimi yalnızca parola raporunda.
class HomeScreen extends ConsumerStatefulWidget {
  const new({super.key});

  /// Son kullanılanlarda en çok bu kadar karo.
  static const recentLimit = 10;

  /// Geniş pencerede tek sütunun en büyük genişliği.
  static const maxWidth = 720.0;

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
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

  void _focusSearch() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    _searchFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final entries = ref.watch(vaultEntriesProvider);
    final otps = ref.watch(otpsControllerProvider);
    return DesktopCommandScope(
      commands: DesktopCommands(search: _focusSearch),
      child: KkScaffold(
        glow: KkGlass.of(context).glow,
        appBar: kkRootAppBar(
          context,
          title: 'KeyKey',
          logo: const ExcludeSemantics(child: KeyKeyLogo(size: 34)),
          actions: [
            KkBarSearchButton(
              tooltip: l10n.vaultSearch,
              scrollController: _scroll,
              focusNode: _searchFocus,
            ),
            const KkLockButton(),
          ],
        ),
        body: switch ((entries, otps)) {
          (VaultEntriesFailed(), _) || (_, OtpsFailed()) => KkLoadFailed(
            onRetry: () {
              retryVaultEntries(ref);
              unawaited(ref.read(otpsControllerProvider.notifier).retry());
            },
          ),
          (final VaultEntriesLoaded loaded, final OtpsLoaded otps) => _loaded(
            context,
            l10n,
            loaded,
            otps,
          ),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }

  Widget _loaded(
    BuildContext context,
    AppLocalizations l10n,
    VaultEntriesLoaded entries,
    OtpsLoaded otps,
  ) {
    final theme = Theme.of(context);
    final active = entries.entries.where((entry) => !entry.isTrashed).toList();
    final codes = otps.active.length;
    final empty = active.isEmpty && codes == 0;
    final query = _search.text;
    final now = ref.watch(backupClockProvider)().toLocal();
    final greeting = switch (greetingAt(now)) {
      Greeting.morning => l10n.greetingMorning,
      Greeting.day => l10n.greetingDay,
      Greeting.evening => l10n.greetingEvening,
      Greeting.night => l10n.greetingNight,
    };
    final records = l10n.homeRecordCount(active.length);
    final otpCount = l10n.homeCodeCount(codes);
    final summary = switch ((active.length, codes)) {
      (0, 0) => l10n.homeSummaryEmpty,
      (0, _) => l10n.homeSummary(otpCount),
      (_, 0) => l10n.homeSummary(records),
      _ => l10n.homeSummary(l10n.homeSummaryAnd(records, otpCount)),
    };
    final searching = query.trim().isNotEmpty;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  greeting,
                  style: theme.textTheme.headlineMedium?.copyWith(
                    fontSize: KkMetrics.rootTitle,
                    height: 40 / KkMetrics.rootTitle,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.4,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                summary,
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        if (!empty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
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
        const SizedBox(height: 8),
      ],
    );
    final scroll = CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: EdgeInsets.only(top: 4, bottom: navClearance(context)),
          sliver: SliverLayoutBuilder(
            builder: (context, constraints) {
              final overhang =
                  (constraints.crossAxisExtent - HomeScreen.maxWidth) / 2;
              final inset = overhang > 0 ? overhang : 0.0;
              return SliverPadding(
                padding: EdgeInsets.symmetric(horizontal: inset),
                sliver: SliverMainAxisGroup(
                  slivers: [
                    SliverToBoxAdapter(child: header),
                    if (searching)
                      VaultSearchResults(query: query, includeOtps: true)
                    else ...[
                      SliverToBoxAdapter(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const UpdateBanner(),
                            const BackupReminderBanner(),
                            if (empty)
                              const _Welcome()
                            else ...[
                              const _HealthCard(),
                              _Recents(active: active),
                            ],
                          ],
                        ),
                      ),
                      if (!empty) _HomeOtps(otps: otps),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
    return PopScope(
      canPop: !searching,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && searching) setState(_search.clear);
      },
      child: scroll,
    );
  }
}

/// Kasa sağlığı kartı; parola yoksa görünmez. Dokununca parola raporu.
class _HealthCard extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(vaultHealthProvider);
    if (health == null) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final problems = [
      if (health.weak > 0) l10n.healthWeak(health.weak),
      if (health.reused > 0) l10n.healthReused(health.reused),
    ];
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: KkStatusCard(
        tone: health.tone,
        icon: switch (health.tone) {
          KkTone.good => Icons.verified_user_rounded,
          KkTone.warn || KkTone.bad => Icons.health_and_safety_rounded,
        },
        title: switch (health.tone) {
          KkTone.good => l10n.healthGood,
          KkTone.warn => l10n.healthFair,
          KkTone.bad => l10n.healthPoor,
        },
        subtitle: problems.isEmpty ? l10n.healthClean : problems.join(' · '),
        trailing: Text(
          '${health.score}',
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: KkStatusCard.colorOf(context, health.tone),
          ),
        ),
        progress: health.score / 100,
        onTap: () => unawaited(kkOpenItem(context, AppRoutes.vaultReport)),
      ),
    );
  }
}

/// Son kullanılan parola, kart ve notların karoları. Telefonda ayrıntı ana
/// sayfanın üstünde açılır; geniş pencerede Kasa'daki ayrıntıya gidilir.
class _Recents extends ConsumerWidget {
  const new({required this.active});

  final List<VaultEntry> active;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final recents = ref.watch(recentRecordsProvider);
    final byId = {for (final entry in active) loginIdHex(entry.id): entry};
    final shown = [
      for (final RecentUse(:id) in recents.vault) ?byId[loginIdHex(id)],
    ].take(HomeScreen.recentLimit).toList();
    if (shown.isEmpty) return const SizedBox.shrink();
    final wide = kkIsWide(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KkSectionHeader(title: AppLocalizations.of(context).homeRecent),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final (i, entry) in shown.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                VaultEntryKkTile(
                  entry: entry,
                  location: wide
                      ? vaultEntryLocation(entry)
                      : homeEntryLocation(entry),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

/// En çok 3 2FA satırı; başlıktaki "›" 2FA sekmesine götürür.
class _HomeOtps extends ConsumerWidget {
  const new({required this.otps});

  final OtpsLoaded otps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = homeOtps(otps, ref.watch(recentRecordsProvider));
    if (items.isEmpty) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final l10n = AppLocalizations.of(context);
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: KkSectionHeader(
            title: l10n.homeOtps,
            onMore: () => context.go(AppRoutes.authenticator),
            moreLabel: l10n.vaultSeeAll,
          ),
        ),
        OtpRowsGroup(items: items),
      ],
    );
  }
}

/// Boş kasa: parola ekleme ve başka uygulamadan aktarma.
class _Welcome extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return KkStatusCard(
      tone: KkTone.good,
      icon: Icons.waving_hand_rounded,
      title: l10n.homeWelcomeTitle,
      subtitle: l10n.homeWelcomeBody,
      action: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Simgesiz: alttaki "+" menüsüyle karışmasın.
          FilledButton(
            child: Text(l10n.vaultAddPassword),
            onPressed: () => unawaited(context.push(AppRoutes.vaultNew)),
          ),
          TextButton(
            onPressed: () => context.go(AppRoutes.loginImport),
            child: Text(l10n.homeWelcomeImport),
          ),
        ],
      ),
    );
  }
}
