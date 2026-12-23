import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/kk_split_view.dart';
import 'package:keykey/app/ui/kk_tile.dart';
import 'package:keykey/features/authenticator/application/otp_search.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/home/presentation/home_otp_section.dart';
import 'package:keykey/features/settings/application/settings_controller.dart';
import 'package:keykey/features/vault/application/login_search.dart';
import 'package:keykey/features/vault/application/vault_entries.dart';
import 'package:keykey/features/vault/data/card_number.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/features/vault/presentation/vault_entry_tiles.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Kasa listesinin seçili sıralaması (ada göre ya da son değişene göre).
LoginSort watchVaultSort(WidgetRef ref) =>
    ref.watch(
      settingsControllerProvider.select((settings) => settings?.vaultSort),
    ) ??
    LoginSort.name;

/// Bir türün başlığı: Parolalar, Kartlar ya da Notlar.
String vaultKindTitle(AppLocalizations l10n, VaultKind kind) => switch (kind) {
  VaultKind.login => l10n.navPasswords,
  VaultKind.card => l10n.navCards,
  VaultKind.note => l10n.navNotes,
};

/// Bir kaydın satırı: türüne göre parola, kart ya da not satırı.
Widget vaultEntryTile(VaultEntry entry) => switch (entry) {
  LoginEntry(:final item) => LoginTile(item: item),
  CardEntry(:final item) => CardTile(item: item),
  NoteEntry(:final item) => NoteTile(item: item),
};

/// Kayıtları türlerine göre başlıklı bölümlerde gösterir: Parolalar,
/// Kartlar, Notlar; satırlar grup kutusunda. Kaydı olmayan türün bölümü
/// yoktur; hiç kayıt yoksa "Eşleşen kayıt yok." yazar. Satırlar tembel
/// kurulur; bir kaydırma görünümünün sliver'ı olarak durur.
class VaultEntrySections extends StatelessWidget {
  const new({required this.entries, super.key});

  /// Sıralanmış kayıtlar; bölümler bu sırayı korur.
  final List<VaultEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (entries.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(l10n.vaultNoResults, textAlign: TextAlign.center),
        ),
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        for (final kind in VaultKind.values)
          if (entries.where((entry) => entry.kind == kind).toList()
              case final ofKind when ofKind.isNotEmpty) ...[
            SliverToBoxAdapter(
              child: KkSectionHeader(
                title: vaultKindTitle(l10n, kind),
                count: ofKind.length,
              ),
            ),
            KkGroupSliver(
              itemCount: ofKind.length,
              keyBuilder: (index) {
                final entry = ofKind[index];
                return ValueKey('${entry.kind.name}:${loginIdHex(entry.id)}');
              },
              itemBuilder: (context, index) => vaultEntryTile(ofKind[index]),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 8)),
          ],
      ],
    );
  }
}

/// Kaydın ayrıntısının Kasa sekmesindeki adresi.
String vaultEntryLocation(VaultEntry entry) {
  final idHex = loginIdHex(entry.id);
  return switch (entry) {
    LoginEntry() => AppRoutes.vaultItem(idHex),
    CardEntry() => AppRoutes.cardItem(idHex),
    NoteEntry() => AppRoutes.noteItem(idHex),
  };
}

/// Kaydın ayrıntısının Ana sayfa sekmesindeki adresi (telefonda ana
/// sayfadan açılınca geri ana sayfaya dönülür).
String homeEntryLocation(VaultEntry entry) {
  final idHex = loginIdHex(entry.id);
  return switch (entry) {
    LoginEntry() => AppRoutes.homeLogin(idHex),
    CardEntry() => AppRoutes.homeCard(idHex),
    NoteEntry() => AppRoutes.homeNote(idHex),
  };
}

/// Bir kaydın karosu (favoriler, son kullanılanlar): parolada kullanıcı
/// adı, kartta son dört hane alt satırda; kart ve notta türün simgesi.
class VaultEntryKkTile extends StatelessWidget {
  const new({required this.entry, required this.location, super.key});

  final VaultEntry entry;

  /// Dokununca açılan adres.
  final String location;

  @override
  Widget build(BuildContext context) {
    final (subtitle, icon) = switch (entry) {
      LoginEntry(:final item) => (item.content.username, null),
      CardEntry(:final item) => (
        item.content.number.isEmpty
            ? ''
            : '•••• ${lastFour(item.content.number)}',
        Icons.credit_card_rounded,
      ),
      NoteEntry() => ('', Icons.sticky_note_2_rounded),
    };
    return KkTile(
      id: entry.id,
      name: entry.title,
      subtitle: subtitle.isEmpty ? null : subtitle,
      icon: icon,
      onTap: () => unawaited(kkOpenItem(context, location)),
    );
  }
}

/// Kasa aramasının sonuçları: bütün türlerde, türlere göre gruplu
/// (tasarım belgesi, "Arama"). Eşleştirme listelerdeki aramayla aynıdır;
/// sır taşıyan alanlara bakılmaz, çöp kutusundakiler çıkmaz.
class VaultSearchResults extends ConsumerWidget {
  const new({required this.query, this.includeOtps = false, super.key});

  final String query;

  /// Ana sayfada 2FA hesapları da aranır.
  final bool includeOtps;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(vaultEntriesProvider);
    if (state is! VaultEntriesLoaded) {
      return const SliverToBoxAdapter(child: SizedBox.shrink());
    }
    final matches = filterEntries(
      state.indexed,
      LoginFilter(query: query, sort: watchVaultSort(ref)),
    );
    final otps = includeOtps
        ? switch (ref.watch(otpsControllerProvider)) {
            OtpsLoaded(:final items) => visibleOtps(items, query),
            OtpsLoading() || OtpsFailed() => const <OtpItem>[],
          }
        : const <OtpItem>[];
    if (otps.isEmpty) return VaultEntrySections(entries: matches);
    return SliverMainAxisGroup(
      slivers: [
        if (matches.isNotEmpty) VaultEntrySections(entries: matches),
        SliverToBoxAdapter(
          child: KkSectionHeader(title: l10n.homeOtps, count: otps.length),
        ),
        OtpRowsGroup(items: otps),
      ],
    );
  }
}
