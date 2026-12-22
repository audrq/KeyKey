import 'package:flutter/foundation.dart' show listEquals;
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/domain/app_sites.dart';
import 'package:keykey/features/autofill/domain/domain_name.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

/// Kaydın hedefle nasıl eşleştiği; sıralama da bu sıradadır.
enum LoginMatchKind {
  /// Kayda bağlı uygulama: paket adı ve imza tutuyor.
  app,

  /// Kayıttaki adreslerden biri uygulamanın doğrulanmış bir alan adıyla
  /// aynı ya da onun altında: Android doğrulamış ya da sitenin
  /// `assetlinks.json` dosyası uygulamanın imzasını listeliyor. Yalnızca
  /// uygulama hedefinde.
  verifiedSite,

  /// Kayıttaki adresin kayıt edilebilir alan adı uygulamanın doğrulanmış
  /// sitesiyle aynı, ama doğrulanan adla aynı ya da onun altında değil
  /// (kardeş alt alan ya da üst alan adı). Yalnızca uygulama hedefinde.
  verifiedRelated,

  /// Kayıttaki adresin alan adı formunkiyle aynı.
  exactHost,

  /// Kayıt edilebilir alan adı aynı: `giris.banka.com.tr` ile `banka.com.tr`.
  sameSite,
}

final class LoginMatch {
  const new(this.item, this.kind);

  final LoginItem item;
  final LoginMatchKind kind;
}

final class LoginMatches {
  const new({required this.matches, required this.signatureMismatches});

  static const empty = LoginMatches(matches: [], signatureMismatches: []);

  /// Eşleşen kayıtlar; önce türe, sonra ada göre sıralı.
  final List<LoginMatch> matches;

  /// Bağlı uygulamanın paket adı aynı ama imzası tutmayan kayıtlar. Bunlar
  /// eşleşmiş sayılmaz; seçilirse uygulamanın sahte olabileceği söylenir.
  final List<LoginItem> signatureMismatches;

  /// [item]'ın eşleşme türü; eşleşmediyse `null`.
  LoginMatchKind? kindOf(LoginItem item) {
    for (final match in matches) {
      if (listEquals(match.item.id, item.id)) return match.kind;
    }
    return null;
  }
}

/// İmza denetimi; Android'de `PackageManager.hasSigningCertificate`.
typedef SignatureCheck = Future<bool> Function(
  String packageName,
  List<String> certsSha256,
);

/// Kayıtları doldurulacak hedefle eşleştirir. Kurallar güvenlik tasarımı
/// belgesinin Eşleştirme bölümünde:
///
/// - Tarayıcı olmayan uygulamada yalnızca o uygulamaya bağlı kayıtlar
///   eşleşir; WebView'ın bildirdiği alan adı kullanılmaz.
/// - Uygulamada, bağlı olmayan kayıt, adreslerinden biri [verifiedHosts]
///   (uygulamanın doğrulanmış ana bilgisayar adları) içindeki bir adla aynı
///   ya da onun altındaysa [LoginMatchKind.verifiedSite], yalnızca kayıt
///   edilebilir alan adı aynıysa [LoginMatchKind.verifiedRelated] olarak
///   eşleşir. Eşitlikte iki tarafta da baştaki tek `www.` yok sayılır.
///   İmzası tutmayan kayıt bu yolla eşleşmez. Uygulama web sayfası
///   gösteriyorsa bu yol kullanılmaz: uygulamanın kendi tarayıcısında açılan
///   başka bir sitenin sahte giriş sayfası, uygulamanın sitesinin kaydını
///   uyarısız almasın.
/// - Güvenilen tarayıcıda yalnızca adresler karşılaştırılır.
///
/// [suffixes] web hedefinde ve [verifiedHosts] doluyken gerekir; uygulama
/// hedefinde liste hiç yüklenmesin diye boş bırakılabilir.
Future<LoginMatches> matchLogins({
  required AutofillTarget target,
  required Iterable<LoginItem> items,
  required PublicSuffixList? suffixes,
  required SignatureCheck hasSigningCertificates,
  Set<String> verifiedHosts = const {},
}) async {
  final matches = <LoginMatch>[];
  final mismatches = <LoginItem>[];
  final webDomain = target.webDomain;
  if (webDomain != null) {
    final list = suffixes ?? (throw ArgumentError.notNull('suffixes'));
    final host = DomainName.normalize(webDomain);
    if (host == null) return LoginMatches.empty;
    final site = list.registrableDomain(host);
    for (final item in items) {
      final kind = _webMatch(item, host, site, list);
      if (kind != null) matches.add(LoginMatch(item, kind));
    }
  } else {
    final verifiedBySite = <String, List<String>>{};
    PublicSuffixList? list;
    if (verifiedHosts.isNotEmpty && !target.showsWebPage) {
      list = suffixes ?? (throw ArgumentError.notNull('suffixes'));
      for (final raw in verifiedHosts) {
        final host = DomainName.normalize(withoutWildcard(raw));
        if (host == null) continue;
        final site = list.registrableDomain(host);
        if (site == null) continue;
        verifiedBySite.putIfAbsent(site, () => []).add(host);
      }
    }
    for (final item in items) {
      final bound = item.content.apps.where(
        (app) => app.packageName == target.packageName,
      );
      if (bound.isEmpty) {
        if (verifiedBySite.isNotEmpty) {
          final kind = _verifiedMatch(item, verifiedBySite, list!);
          if (kind != null) matches.add(LoginMatch(item, kind));
        }
        continue;
      }
      var verified = false;
      for (final app in bound) {
        if (await hasSigningCertificates(app.packageName, app.certsSha256)) {
          verified = true;
          break;
        }
      }
      if (verified) {
        matches.add(LoginMatch(item, LoginMatchKind.app));
      } else {
        mismatches.add(item);
      }
    }
  }
  matches.sort((a, b) {
    final byKind = a.kind.index.compareTo(b.kind.index);
    if (byKind != 0) return byKind;
    return a.item.content.name.toLowerCase().compareTo(
      b.item.content.name.toLowerCase(),
    );
  });
  return LoginMatches(matches: matches, signatureMismatches: mismatches);
}

/// Web hedefinde [item]'ın [host] ile eşleşme türü; eşleşmezse `null`.
/// Windows'taki Zen eklentisi de bunu kullanır (aynı kurallar).
LoginMatchKind? webMatchKind(
  LoginItem item,
  String host,
  PublicSuffixList suffixes,
) => _webMatch(item, host, suffixes.registrableDomain(host), suffixes);

/// Baştaki tek `www.` önekini atar; alan adının kendisi kayıt edilebilir
/// alan adıysa (`www.com` gibi) dokunmaz.
String _withoutWww(String host, String site) =>
    host != site && host.startsWith('www.') ? host.substring(4) : host;

LoginMatchKind? _verifiedMatch(
  LoginItem item,
  Map<String, List<String>> verifiedBySite,
  PublicSuffixList suffixes,
) {
  LoginMatchKind? best;
  for (final url in item.content.urls) {
    final host = DomainName.hostOfUrl(url);
    if (host == null) continue;
    final site = suffixes.registrableDomain(host);
    if (site == null) continue;
    final allowed = verifiedBySite[site];
    if (allowed == null) continue;
    final stripped = _withoutWww(host, site);
    for (final verified in allowed) {
      // `www.` farkı yalnızca eşitlikte yok sayılır: `www.ornek.com`'u
      // doğrulatmak `giris.ornek.com`'un sahibi olmak demek değildir.
      if (stripped == _withoutWww(verified, site) ||
          host.endsWith('.$verified')) {
        return LoginMatchKind.verifiedSite;
      }
    }
    best = LoginMatchKind.verifiedRelated;
  }
  return best;
}

LoginMatchKind? _webMatch(
  LoginItem item,
  String host,
  String? site,
  PublicSuffixList suffixes,
) {
  LoginMatchKind? best;
  for (final url in item.content.urls) {
    final urlHost = DomainName.hostOfUrl(url);
    if (urlHost == null) continue;
    if (urlHost == host) return LoginMatchKind.exactHost;
    if (site != null && suffixes.registrableDomain(urlHost) == site) {
      best = LoginMatchKind.sameSite;
    }
  }
  return best;
}
