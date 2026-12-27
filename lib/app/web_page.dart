import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/app/ui/kk_snack.dart';
import 'package:keykey/core/keykey_site.dart';
import 'package:keykey/core/platform/web_links.dart';
import 'package:keykey/l10n/generated/app_localizations.dart';

const keyKeyExtensionPage =
    'https://addons.mozilla.org/firefox/addon/keykey-password-manager/';

/// Site bağlantıları arayüz dilinde açılır. Türkçe dışında İngilizcesi açılır.
bool _isTurkish(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'tr';

Uri homePage(BuildContext context) =>
    Uri.parse(_isTurkish(context) ? '$keyKeySite/' : '$keyKeySite/en/');

Uri contactPage(BuildContext context) =>
    homePage(context).replace(fragment: 'iletisim');

Uri whatsNewPage(BuildContext context, Uri page) =>
    _isTurkish(context) ? page : Uri.parse('$keyKeySite/en/whats-new/');

Uri privacyPage(BuildContext context) {
  final page = _isTurkish(context) ? 'gizlilik' : 'privacy';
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
