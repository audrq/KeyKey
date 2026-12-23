import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_backdrop.dart';
import 'package:keykey/app/ui/kk_bars.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/record_avatar.dart';
import 'package:keykey/app/web_page.dart';
import 'package:keykey/core/vault/password_policy.dart';
import 'package:keykey/features/vault/application/breach_check.dart';
import 'package:keykey/features/vault/application/breach_check_controller.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/password_report.dart';
import 'package:keykey/features/vault/data/login_repository.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Pwned Passwords verisinin sayfası; atıf bağlantısı.
final Uri _pwnedPasswordsPage = Uri.parse(
  'https://haveibeenpwned.com/Passwords',
);

/// Zayıf, tekrar eden ve (kullanıcı isterse) sızıntılarda görülen
/// parolalar. Parolaların kendisi gösterilmez; kayda dokununca düzenleme
/// ekranı açılır.
class PasswordReportScreen extends ConsumerWidget {
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final report = ref.watch(passwordReportProvider);
    return KkScaffold(
      appBar: kkAppBar(context, title: l10n.reportTitle),
      body: report == null
          ? const Center(child: CircularProgressIndicator())
          : CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 16),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverPadding(
                        padding: const EdgeInsets.all(16),
                        sliver: SliverToBoxAdapter(
                          child: Text(l10n.reportInfo),
                        ),
                      ),
                      const _BreachSection(),
                      if (report.isClean)
                        SliverToBoxAdapter(
                          child: _Group(
                            children: [
                              ListTile(
                                leading: Icon(
                                  Icons.check_circle_rounded,
                                  color: KkGlass.of(context).accent,
                                ),
                                title: Text(l10n.reportClean),
                              ),
                            ],
                          ),
                        )
                      else ...[
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          sliver: SliverToBoxAdapter(
                            child: Text(l10n.reportOpenHint),
                          ),
                        ),
                        if (report.weak.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: _SectionHeader(
                              l10n.reportWeakTitle(report.weak.length),
                            ),
                          ),
                          KkGroupSliver(
                            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                            decoration: GlassSurfaceDecoration(
                              KkGlass.of(context),
                            ),
                            showDividers: false,
                            itemCount: report.weak.length,
                            keyBuilder: (index) => ValueKey(
                              'weak:${loginIdHex(report.weak[index].item.id)}',
                            ),
                            itemBuilder: (context, index) {
                              final weak = report.weak[index];
                              return _LoginTile(
                                item: weak.item,
                                detail:
                                    weak.strength == PasswordStrength.tooShort
                                    ? l10n.reportWeakShort
                                    : l10n.reportWeakGuessable,
                              );
                            },
                          ),
                        ],
                        if (report.reused.isNotEmpty) ...[
                          SliverToBoxAdapter(
                            child: _SectionHeader(
                              l10n.reportReusedTitle(report.reused.length),
                            ),
                          ),
                          for (final group in report.reused)
                            KkGroupSliver(
                              margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                              decoration: GlassSurfaceDecoration(
                                KkGlass.of(context),
                              ),
                              showDividers: false,
                              itemCount: group.length + 1,
                              keyBuilder: (index) {
                                if (index == 0) {
                                  return const ValueKey('reused-header');
                                }
                                final item = group[index - 1];
                                return ValueKey(
                                  'reused:${loginIdHex(item.id)}',
                                );
                              },
                              itemBuilder: (context, index) {
                                if (index == 0) {
                                  return Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      16,
                                      12,
                                      16,
                                      0,
                                    ),
                                    child: Text(
                                      l10n.reportReusedGroup(group.length),
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelLarge,
                                    ),
                                  );
                                }
                                return _LoginTile(item: group[index - 1]);
                              },
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Sızıntı kontrolü: ne gönderildiğini anlatan kart, düğme, ilerleme ve
/// sonuç. Ağa yalnızca düğmeyle çıkılır.
class _BreachSection extends ConsumerWidget {
  const new();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(breachCheckProvider);
    final logins = ref.watch(loginsControllerProvider);
    final items = logins is LoginsLoaded
        ? logins.items.toList(growable: false)
        : const <LoginItem>[];
    final hasPasswords = items.any(
      (item) => !item.content.isTrashed && item.content.password.isNotEmpty,
    );
    final controller = ref.read(breachCheckProvider.notifier);
    final start = hasPasswords ? () => unawaited(controller.start()) : null;
    final leaked = state is BreachDone
        ? leakedLogins(items, state.result)
        : const <(LoginItem, int)>[];
    // Denetimden sonra değişen parolalar denetlenmedi; "temiz" denmez.
    final unchecked = state is BreachDone
        ? uncheckedLoginCount(items, state.result)
        : 0;

    Widget action(String label) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: FilledButton.tonal(onPressed: start, child: Text(label)),
    );

    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: _Group(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.breachTitle,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(l10n.breachIntro),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        onPressed: () =>
                            openWebPage(context, ref, _pwnedPasswordsPage),
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: Text(l10n.breachSource),
                      ),
                    ),
                    const SizedBox(height: 4),
                    ...switch (state) {
                      BreachIdle() => [action(l10n.breachCheck)],
                      BreachRunning(:final done, :final total) => [
                        LinearProgressIndicator(
                          value: total == 0 ? null : done / total,
                        ),
                        const SizedBox(height: 8),
                        Text(l10n.breachProgress(done, total)),
                      ],
                      BreachFailed() => [
                        Text(
                          l10n.breachFailed,
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                        const SizedBox(height: 8),
                        action(l10n.breachRetry),
                      ],
                      BreachDone() => [
                        if (unchecked > 0)
                          Row(
                            children: [
                              Icon(
                                Icons.info_outline_rounded,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(l10n.breachUnchecked(unchecked)),
                              ),
                            ],
                          )
                        else if (leaked.isEmpty)
                          Row(
                            children: [
                              Icon(
                                Icons.check_circle_rounded,
                                color: KkGlass.of(context).accent,
                              ),
                              const SizedBox(width: 12),
                              Expanded(child: Text(l10n.breachClean)),
                            ],
                          ),
                        Align(
                          alignment: AlignmentDirectional.centerEnd,
                          child: TextButton(
                            onPressed: start,
                            child: Text(l10n.breachRecheck),
                          ),
                        ),
                      ],
                    },
                  ],
                ),
              ),
            ],
          ),
        ),
        if (leaked.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: _SectionHeader(l10n.breachFoundTitle(leaked.length)),
          ),
          SliverPadding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            sliver: SliverToBoxAdapter(child: Text(l10n.breachFoundHint)),
          ),
          KkGroupSliver(
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            decoration: GlassSurfaceDecoration(KkGlass.of(context)),
            showDividers: false,
            itemCount: leaked.length,
            keyBuilder: (index) {
              final (item, _) = leaked[index];
              return ValueKey('leak:${loginIdHex(item.id)}');
            },
            itemBuilder: (context, index) {
              final (item, count) = leaked[index];
              return _LoginTile(item: item, detail: l10n.breachSeen(count));
            },
          ),
        ],
      ],
    );
  }
}

/// Satırları tek cam kartta toplar.
class _Group extends StatelessWidget {
  const new({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
    child: GlassSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

class _SectionHeader extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

class _LoginTile extends StatelessWidget {
  const new({required this.item, this.detail});

  final LoginItem item;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final username = item.content.username;
    final subtitle = [?detail, if (username.isNotEmpty) username].join(' · ');
    return ListTile(
      minTileHeight: 64,
      leading: RecordAvatar(
        id: item.id,
        login: item.content,
        name: item.content.name,
      ),
      title: Text(item.content.name),
      subtitle: subtitle.isEmpty ? null : Text(subtitle),
      trailing: const Icon(Icons.chevron_right_rounded),
      onTap: () => context.push(AppRoutes.vaultItemEdit(loginIdHex(item.id))),
    );
  }
}
