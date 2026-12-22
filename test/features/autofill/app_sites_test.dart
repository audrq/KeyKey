import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/domain/app_sites.dart';
import 'package:keykey/features/autofill/domain/public_suffix_list.dart';

const pslPath = 'resources/assets/autofill/public_suffix_list.dat';

void main() {
  late PublicSuffixList psl;

  setUpAll(() {
    psl = PublicSuffixList.parse(File(pslPath).readAsStringSync());
  });

  group('doğrulanmış siteler', () {
    test('yalnızca doğrulanmış alan adları, kayıt edilebilir alan adı', () {
      expect(
        verifiedSites([
          AppDomain(host: 'login.github.com', verified: true),
          AppDomain(host: '*.ornek.com', verified: true),
          AppDomain(host: 'gitlab.com', verified: false),
          AppDomain(host: '*.github.io', verified: true),
          AppDomain(host: 'com.tr', verified: true),
          AppDomain(host: '192.168.1.1', verified: true),
        ], psl),
        {'github.com', 'ornek.com'},
      );
    });

    test('boş liste', () {
      expect(verifiedSites(const [], psl), isEmpty);
    });

    test('tam ana bilgisayar adları: joker atılır, normalize edilir', () {
      expect(
        verifiedHosts([
          AppDomain(host: 'login.github.com', verified: true),
          AppDomain(host: '*.ornek.com', verified: true),
          AppDomain(host: '*.alt.uni.edu', verified: true),
          AppDomain(host: 'WWW.Ornek.COM.', verified: true),
          AppDomain(host: 'gitlab.com', verified: false),
          AppDomain(host: '*.github.io', verified: true),
          AppDomain(host: 'com.tr', verified: true),
          AppDomain(host: '192.168.1.1', verified: true),
        ], psl),
        {'login.github.com', 'ornek.com', 'alt.uni.edu', 'www.ornek.com'},
      );
      expect(verifiedHosts(const [], psl), isEmpty);
    });
  });

  group('paket adından site', () {
    test('ters parçalardan kayıt edilebilir ilk önek', () {
      expect(siteFromPackageName('com.github.android', psl), 'github.com');
      expect(siteFromPackageName('tr.com.garanti.cep', psl), 'garanti.com.tr');
      expect(
        siteFromPackageName('com.google.android.apps.foo', psl),
        'google.com',
      );
      expect(
        siteFromPackageName('com.amazon.mShop.android.shopping', psl),
        'amazon.com',
      );
    });

    test('kayıt edilebilir önek yoksa null', () {
      expect(siteFromPackageName('tek', psl), isNull);
      expect(siteFromPackageName('com', psl), isNull);
      expect(siteFromPackageName('tr.com', psl), isNull);
      expect(siteFromPackageName('', psl), isNull);
      expect(siteFromPackageName('com.kötü_ad!', psl), isNull);
    });
  });

  group('saveSiteCandidates', () {
    test('bildirilen doğrulanmamış alan adları ve türetilen site', () {
      expect(
        saveSiteCandidates(
          packageName: 'com.github.android',
          domains: [
            AppDomain(host: '*.github.com', verified: false),
            AppDomain(host: 'gist.github.com', verified: false),
            AppDomain(host: 'githubusercontent.com', verified: true),
          ],
          suffixes: psl,
        ),
        ['gist.github.com'],
      );
    });

    test('bildirilen yoksa türetilen site; IP ve geçersiz atılır', () {
      expect(
        saveSiteCandidates(
          packageName: 'tr.com.garanti.cep',
          domains: [
            AppDomain(host: '10.0.0.1', verified: false),
            AppDomain(host: 'com', verified: false),
          ],
          suffixes: psl,
        ),
        ['garanti.com.tr'],
      );
    });

    test('en fazla dört site, site adına göre sıralı', () {
      expect(
        saveSiteCandidates(
          packageName: 'x.y',
          domains: [
            for (final name in ['e', 'd', 'c', 'b', 'a'])
              AppDomain(host: '$name.com', verified: false),
          ],
          suffixes: psl,
        ),
        ['a.com', 'b.com', 'c.com', 'd.com'],
      );
    });
  });

  group('preferredSite', () {
    test('türetilen site aralarındaysa o, yoksa alfabetik ilk', () {
      expect(
        preferredSite({'b.com', 'github.com'}, 'github.com'),
        'github.com',
      );
      expect(preferredSite({'b.com', 'a.com'}, 'github.com'), 'a.com');
      expect(preferredSite(const {}, 'github.com'), isNull);
    });
  });
}
