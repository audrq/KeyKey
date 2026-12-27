import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/platform/web_links.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

/// KeyKey'in kaynak kodu ve sorun listesi.
const keyKeyRepository = 'https://github.com/audrq/KeyKey';

const keyKeyExtensionPage =
    'https://addons.mozilla.org/firefox/addon/keykey-password-manager/';

/// KeyKey'in sitesi (GitHub Pages): gizlilik bildirimi ve kullanım koşulları.
/// Kaynağı `resources/site`.
const keyKeySite = 'https://audrq.github.io/KeyKey';

/// Gizlilik bildirimi arayüz dilinde; Türkçe dışında İngilizcesi.
Uri privacyPage(BuildContext context) {
  final page = Localizations.localeOf(context).languageCode == 'tr'
      ? 'gizlilik'
      : 'privacy';
  return Uri.parse('$keyKeySite/$page/');
}

/// Sayfayı tarayıcıda açar; açacak uygulama yoksa kullanıcıya söyler.
/// KeyKey arka plana geçtiği için kasa her zamanki gibi kilitlenir.
Future<void> openWebPage(BuildContext context, WidgetRef ref, Uri page) async {
  final show = kkSnackFor(context);
  final l10n = AppLocalizations.of(context);
  final bool opened;
  try {
    opened = await ref.read(webLinksProvider).open(page);
  } on Exception {
    show(l10n.webPageNoBrowser);
    return;
  }
  if (!opened) show(l10n.webPageNoBrowser);
}
