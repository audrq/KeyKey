import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/domain/domain_name.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';

/// Uygulama ile sitenin eşleştirilmesi için saf yardımcılar. Tasarım:
/// `resources/docs/uygulama-site-eslestirme.md`.

/// Joker (`*.ornek.com`) baştaki `*.` atılmış alan adı.
String withoutWildcard(String host) =>
    host.startsWith('*.') ? host.substring(2) : host;

/// Android'in uygulama için doğruladığı alan adlarının kayıt edilebilir
/// alan adları. Doğrulanmamış (`SELECTED` dahil) alan adları alınmaz.
Set<String> verifiedSites(
  Iterable<AppDomain> domains,
  PublicSuffixList suffixes,
) => {
  for (final domain in domains)
    if (domain.verified)
      ?suffixes.registrableDomain(withoutWildcard(domain.host)),
};

/// Android'in uygulama için doğruladığı ana bilgisayar adları (joker atılmış
/// ve normalize edilmiş). Doğrulanmamış (`SELECTED` dahil), geçersiz, IP ya
/// da genel sonek olanlar alınmaz.
Set<String> verifiedHosts(
  Iterable<AppDomain> domains,
  PublicSuffixList suffixes,
) => {
  for (final domain in domains)
    if (domain.verified)
      if (DomainName.normalize(withoutWildcard(domain.host)) case final host?)
        if (suffixes.registrableDomain(host) != null) host,
};

/// Paket adından türetilen site: parçalar ters sırayla birleştirilir ve
/// kayıt edilebilir alan adı olan ilk (en kısa) önek alınır.
/// `com.github.android` → `github.com`, `tr.com.garanti.cep` →
/// `garanti.com.tr`.
///
/// Paket adını herkes seçebilir; bu yalnızca hangi siteye sorulacağını
/// bulur, kendisi hiçbir zaman eşleşme sayılmaz.
String? siteFromPackageName(String packageName, PublicSuffixList suffixes) {
  final labels = packageName.split('.');
  for (var count = 1; count <= labels.length; count++) {
    final candidate = DomainName.normalize(
      labels.take(count).toList().reversed.join('.'),
    );
    if (candidate == null) return null;
    if (suffixes.registrableDomain(candidate) == candidate) return candidate;
  }
  return null;
}

/// Yeni kaydedilen girişe eklenecek site için internetle sorulacak alan
/// adları: uygulamanın bildirdiği ama Android'in doğrulamadığı alan adları
/// (joker atılmış) ve paket adından türetilen site. Site başına bir alan
/// adı (bildirilen, yoksa türetilen; alfabetik ilk), site adına göre sıralı,
/// en fazla [limit].
///
/// Doldurmadaki adaylardan farkı kasaya göre süzülmemesidir: sorulan
/// yalnızca uygulamanın kendi sitesidir, kasadaki sitelerin listesi ağa
/// gitmez.
List<String> saveSiteCandidates({
  required String packageName,
  required Iterable<AppDomain> domains,
  required PublicSuffixList suffixes,
  int limit = 4,
}) {
  final declared = <String, String>{};
  void add(String host) {
    final name = DomainName.normalize(host);
    if (name == null || DomainName.isIpAddress(name)) return;
    final site = suffixes.registrableDomain(name);
    if (site == null) return;
    final current = declared[site];
    if (current == null || name.compareTo(current) < 0) declared[site] = name;
  }

  for (final domain in domains) {
    if (!domain.verified) add(withoutWildcard(domain.host));
  }
  final derived = siteFromPackageName(packageName, suffixes);
  if (derived != null) declared.putIfAbsent(derived, () => derived);
  final sites = declared.keys.toList()..sort();
  return [for (final site in sites.take(limit)) declared[site]!];
}

/// Birden çok doğrulanmış site arasından kayda eklenecek olan: paket
/// adından türetilen site aralarındaysa o, yoksa alfabetik ilk.
String? preferredSite(Set<String> sites, String? derived) {
  if (sites.isEmpty) return null;
  if (derived != null && sites.contains(derived)) return derived;
  return (sites.toList()..sort()).first;
}
