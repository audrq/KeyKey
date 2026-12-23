import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:keykey/app/router.dart';
import 'package:keykey/app/ui/kk_group.dart';
import 'package:keykey/app/ui/kk_section.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/vault/vault_session.dart';
import 'package:keykey/features/authenticator/application/otp_search.dart';
import 'package:keykey/features/authenticator/application/otp_visibility.dart';
import 'package:keykey/features/authenticator/application/otps_controller.dart';
import 'package:keykey/features/authenticator/data/otp_repository.dart';
import 'package:keykey/features/authenticator/presentation/otp_clock_builder.dart';
import 'package:keykey/features/authenticator/presentation/otp_code_tile.dart';
import 'package:keykey/features/authenticator/presentation/otp_display.dart';
import 'package:keykey/features/authenticator/presentation/otp_gate.dart';
import 'package:keykey/features/vault/application/logins_controller.dart';
import 'package:keykey/features/vault/application/recent_records.dart';
import 'package:keykey/features/vault/application/recent_records_controller.dart';
import 'package:keykey/features/vault/presentation/login_ids.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// Ana sayfada en çok bu kadar 2FA satırı durur.
const homeOtpLimit = 3;

/// Ana sayfanın 2FA satırları: önce son kullanılan hesaplar kullanım
/// sırasıyla, sonra 2FA listesinin sırasıyla tamamlanır. Çöptekiler ve
/// silinmişler yok.
List<OtpItem> homeOtps(OtpsLoaded state, RecentRecords recent) {
  final listed = visibleOtps(state.items, '');
  final byId = {for (final item in listed) otpIdHex(item): item};
  final shown = <String, OtpItem>{};
  for (final use in recent.otps) {
    if (shown.length == homeOtpLimit) break;
    final key = loginIdHex(use.id);
    if (byId[key] case final item?) shown[key] = item;
  }
  for (final item in listed) {
    if (shown.length == homeOtpLimit) break;
    shown.putIfAbsent(otpIdHex(item), () => item);
  }
  return shown.values.toList(growable: false);
}

/// 2FA satırları bir grup kutusunda: dokununca kod kopyalanır, hesap son
/// kullanılanlara girer. Ek onay açıkken kodların yerinde tek satırlık
/// "Kodlar gizli" ve "Göster" durur; izin 2FA sekmesiyle ortaktır.
class OtpRowsGroup extends ConsumerStatefulWidget {
  const new({required this.items, super.key});

  final List<OtpItem> items;

  @override
  ConsumerState<OtpRowsGroup> createState() => _OtpRowsGroupState();
}

class _OtpRowsGroupState extends ConsumerState<OtpRowsGroup> {
  /// HOTP'de bu ekranda üretilen kodlar.
  final _hotpCodes = <String, String>{};

  void _copy(OtpItem item, String code) {
    markUsed(ref, item.id, otp: true);
    unawaited(copySensitive(context, ref, code));
  }

  Future<void> _generate(OtpItem item) async {
    if (item.content.parameters.counterExhausted) {
      kkSnackFor(context)(AppLocalizations.of(context).otpCounterExhausted);
      return;
    }
    try {
      final code = await ref
          .read(otpsControllerProvider.notifier)
          .nextHotpCode(item);
      if (mounted) setState(() => _hotpCodes[otpIdHex(item)] = code);
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    } on OtpNotFoundException {
      // Hesap bu sırada silindi.
    }
  }

  Future<void> _onAction(OtpItem item, OtpTileAction action) async {
    final controller = ref.read(otpsControllerProvider.notifier);
    try {
      switch (action) {
        case OtpTileAction.edit:
          await context.push(AppRoutes.authenticatorItemEdit(otpIdHex(item)));
        case OtpTileAction.favorite:
          await controller.setFavorite(item, favorite: !item.content.favorite);
        case OtpTileAction.trash:
          final l10n = AppLocalizations.of(context);
          await controller.moveToTrash(item, DateTime.now().toUtc());
          if (!mounted) return;
          showKkSnack(
            context,
            l10n.loginMovedToTrash,
            action: KkSnackAction(
              label: l10n.loginUndo,
              onPressed: () => unawaited(controller.restoreById(item.id)),
            ),
          );
      }
    } on VaultLockedException {
      // Kasa kilitlendi, yönlendirme kilit ekranına gidiyor.
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = widget.items;
    switch (ref.watch(otpCodesVisibleProvider)) {
      case null:
        return const SliverToBoxAdapter(
          child: SizedBox(height: OtpCodeTile.height),
        );
      case false:
        return KkGroupSliver(
          itemCount: 1,
          itemBuilder: (context, index) => ListTile(
            minTileHeight: OtpCodeTile.height,
            leading: const KkIconBox(icon: Icons.visibility_off_rounded),
            title: Text(l10n.otpHiddenTitle),
            trailing: TextButton(
              onPressed: () => unawaited(revealOtpCodes(context, ref)),
              child: Text(l10n.homeOtpReveal),
            ),
          ),
        );
      case true:
        break;
    }
    return OtpClockBuilder(
      active: items.any((item) => item.content.parameters.isTimeBased),
      builder: (context, now) => KkGroupSliver(
        itemCount: items.length,
        keyBuilder: (index) => ValueKey(otpIdHex(items[index])),
        itemBuilder: (context, index) {
          final item = items[index];
          return Consumer(
            builder: (context, ref, _) {
              final loginId = item.content.loginId;
              return OtpCodeTile(
                item: item,
                now: now,
                linkedLogin: loginId == null
                    ? null
                    : findLogin(
                        ref.watch(loginsControllerProvider),
                        loginIdHex(loginId),
                      )?.content,
                hotpCode: _hotpCodes[otpIdHex(item)],
                onCopy: (code) => _copy(item, code),
                onGenerate: () => unawaited(_generate(item)),
                onAction: (action) => unawaited(_onAction(item, action)),
              );
            },
          );
        },
      ),
    );
  }
}
