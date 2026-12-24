import 'package:flutter/foundation.dart' show listEquals;
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/domain/domain_name.dart';
import 'package:keykey/features/autofill/domain/login_matcher.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

/// Doldurmadan önce kullanıcıya söylenmesi gerekenler. Kurallar güvenlik
/// tasarımı belgesinin "Şüpheli durumlar" bölümünde.
enum FillWarning {
  /// Kayıt bu uygulama veya siteyle eşleşmiyor; kullanıcı kendisi seçti.
  noMatch,

  /// Tarayıcı olmayan bir uygulama bir web sayfası gösteriyor.
  webView,

  /// Sayfa şifresiz bağlantıyla (`http`) açılmış.
  insecure,

  /// Kayda bağlı uygulamanın paket adı aynı, imzası farklı.
  signatureMismatch,
}

/// [host], kayıttaki adreslerden birinin alt alan adı mı.
bool _underRecordHost(LoginItem item, String? host) {
  if (host == null) return false;
  final target = DomainName.normalize(host);
  if (target == null) return false;
  return item.content.urls.any((url) {
    final recorded = DomainName.hostOfUrl(url);
    return recorded != null && target.endsWith('.$recorded');
  });
}

bool _contains(Iterable<LoginItem> items, LoginItem item) =>
    items.any((other) => listEquals(other.id, item.id));

/// [item] seçilince gösterilecek uyarılar; boşsa doğrudan doldurulur.
Set<FillWarning> fillWarnings({
  required AutofillTarget target,
  required LoginItem item,
  required LoginMatches matches,
}) {
  final warnings = <FillWarning>{};
  final matched = _contains([for (final m in matches.matches) m.item], item);
  if (_contains(matches.signatureMismatches, item)) {
    warnings.add(FillWarning.signatureMismatch);
  } else if (!matched) {
    warnings.add(FillWarning.noMatch);
  }
  if (!matched && target.showsWebPage) {
    warnings.add(FillWarning.webView);
  }
  if (target.isWeb && target.webScheme?.toLowerCase() == 'http') {
    warnings.add(FillWarning.insecure);
  }
  return warnings;
}

/// Uygulama bu kayda bağlanabilir mi. Yalnızca imzası okunabilen, tarayıcı
/// olmayan bir uygulama, eşleşmeyen bir kayda bağlanır. İmzası tutmayan
/// kayda bağlama önerilmez: sahte uygulamanın imzası kayda girerdi.
bool canBindApp({
  required AutofillTarget target,
  required Set<FillWarning> warnings,
}) =>
    !target.isWeb &&
    target.certsSha256.isNotEmpty &&
    warnings.contains(FillWarning.noMatch) &&
    !warnings.contains(FillWarning.signatureMismatch);

/// Seçme penceresi açılmadan doğrudan doldurulacak kayıt; yoksa `null`.
///
/// Yalnızca tek bir kesin eşleşme varsa ve hiçbir uyarı yoksa: başka bir
/// kayıtta imza tutmuyor olmamalı, sayfa WebView'da ya da `http` ile
/// açılmamış olmalı, formda parola alanı varsa kayıtta parola bulunmalı.
/// Kurallar güvenlik tasarımı belgesinin "Akış" bölümünde.
LoginItem? directFillCandidate({
  required AutofillTarget target,
  required LoginMatches matches,
}) {
  if (matches.matches.length != 1) return null;
  // Kardeş alt alan adı (`baska.uni.edu`'da `portal.uni.edu` kaydı) başka
  // birinin sitesi olabilir: liste açılır, kullanıcı kaydın adresini görüp
  // seçer (denetim, 2026-12-13). Sayfa kayıttaki adresin alt alan adıysa
  // (`giris.banka.com`'da `banka.com` kaydı) sorulmaz: üst alan adının
  // çerezleri de alt alan adlarına gider, yeni bir güven eklenmez. Bu
  // istisna bilinçlidir: üst alan adına (ör. `uni.edu`) kaydedilen hesap o
  // alan adının her alt alan adında sorulmadan dolar; kullanıcı üst alan
  // adını kaydettiyse alt alan adlarına güveniyor sayılır. Yalnızca kendi
  // konağına ait ve `__Host-` çerezleri buna girmez.
  final match = matches.matches.single;
  if (match.kind == LoginMatchKind.verifiedRelated) return null;
  if (match.kind == LoginMatchKind.sameSite &&
      !_underRecordHost(match.item, target.webDomain)) {
    return null;
  }
  if (matches.signatureMismatches.isNotEmpty) return null;
  if (target.showsWebPage) return null;
  // Sitede yalnızca https sorulmadan doldurulur; bildirilmeyen bağlantı türü
  // http sayılmaz ama kesin de değildir, liste açılır.
  if (target.isWeb && target.webScheme?.toLowerCase() != 'https') return null;
  final single = matches.matches.single.item;
  // Yalnızca passkey tutan kayıt parola alanını dolduramaz; kullanıcı ne
  // olduğunu listede görsün.
  if (target.hasPasswordField && single.content.password.isEmpty) return null;
  final warnings = fillWarnings(target: target, item: single, matches: matches);
  return warnings.isEmpty ? single : null;
}
