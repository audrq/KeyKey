import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/features/autofill/application/autofill_bridge.dart';
import 'package:keykey/features/autofill/domain/fill_warnings.dart';
import 'package:keykey/features/autofill/domain/login_matcher.dart';
import 'package:keykey/features/vault/data/login_content.dart';
import 'package:keykey/features/vault/data/login_repository.dart';

void main() {
  LoginItem item(int id) => LoginItem(
    id: Uint8List.fromList([id]),
    content: const LoginContent(name: 'Kayıt', password: 'deneme'),
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );

  final matched = item(1);
  final other = item(2);
  final fake = item(3);
  final matches = LoginMatches(
    matches: [LoginMatch(matched, LoginMatchKind.app)],
    signatureMismatches: [fake],
  );
  const cert =
      'eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee';
  const app = AutofillTarget(
    packageName: 'com.banka.mobil',
    certsSha256: [cert],
  );

  Set<FillWarning> warn(AutofillTarget target, LoginItem chosen) =>
      fillWarnings(target: target, item: chosen, matches: matches);

  test('eşleşen kayıtta uyarı yok', () {
    expect(warn(app, matched), isEmpty);
  });

  test('eşleşmeyen kayıt bağlanabilir', () {
    final warnings = warn(app, other);
    expect(warnings, {FillWarning.noMatch});
    expect(canBindApp(target: app, warnings: warnings), isTrue);
  });

  test('imzası tutmayan kayıt bağlanamaz', () {
    final warnings = warn(app, fake);
    expect(warnings, {FillWarning.signatureMismatch});
    expect(canBindApp(target: app, warnings: warnings), isFalse);
  });

  test('imzası okunamayan uygulama bağlanamaz', () {
    const unknown = AutofillTarget(packageName: 'com.banka.mobil');
    final warnings = warn(unknown, other);
    expect(canBindApp(target: unknown, warnings: warnings), isFalse);
  });

  test('WebView eşleşmeyen kayıtta ek uyarı', () {
    const webView = AutofillTarget(
      packageName: 'com.banka.mobil',
      certsSha256: [cert],
      untrustedWebDomain: 'banka.com.tr',
    );
    expect(warn(webView, other), {FillWarning.noMatch, FillWarning.webView});
    // Uygulamaya bağlı kayıt, WebView'da da uyarısız eşleşir.
    expect(warn(webView, matched), isEmpty);
  });

  test('alan adı bildirmeyen WebView de uyarılıyor', () {
    // Android 14 emülatöründeki WebView alan adını bildirmedi.
    const webView = AutofillTarget(
      packageName: 'com.banka.mobil',
      certsSha256: [cert],
      inWebView: true,
    );
    expect(webView.showsWebPage, isTrue);
    expect(warn(webView, other), {FillWarning.noMatch, FillWarning.webView});
    expect(warn(webView, matched), isEmpty);
  });

  test('tarayıcıda bağlama yok, http uyarılıyor', () {
    const web = AutofillTarget(
      packageName: 'com.android.chrome',
      certsSha256: [cert],
      webDomain: 'banka.com.tr',
      webScheme: 'HTTP',
    );
    final warnings = warn(web, other);
    expect(warnings, {FillWarning.noMatch, FillWarning.insecure});
    expect(canBindApp(target: web, warnings: warnings), isFalse);
  });

  group('directFillCandidate', () {
    LoginMatches only(LoginItem single, LoginMatchKind kind) => LoginMatches(
      matches: [LoginMatch(single, kind)],
      signatureMismatches: const [],
    );
    const browser = AutofillTarget(
      packageName: 'com.android.chrome',
      certsSha256: [cert],
      webDomain: 'github.com',
      webScheme: 'https',
    );

    test('uygulama hedefinde imzası tutan tek kayıt doğrudan dolar', () {
      final result = directFillCandidate(
        target: app,
        matches: only(matched, LoginMatchKind.app),
      );
      expect(result, same(matched));
    });

    test('parola alanı olan formda parolasız kayıtla liste açılır', () {
      // Yalnızca passkey tutan kayıt: parola alanına yazacak bir şeyi yok.
      final passkeyOnly = LoginItem(
        id: matched.id,
        content: matched.content.copyWith(password: ''),
        createdAt: matched.createdAt,
        updatedAt: matched.updatedAt,
      );
      expect(
        directFillCandidate(
          target: app,
          matches: only(passkeyOnly, LoginMatchKind.app),
        ),
        isNull,
      );
    });

    test('yalnız kullanıcı adı istenen formda parolasız kayıt da dolar', () {
      final passkeyOnly = LoginItem(
        id: matched.id,
        content: matched.content.copyWith(password: ''),
        createdAt: matched.createdAt,
        updatedAt: matched.updatedAt,
      );
      const firstStep = AutofillTarget(
        packageName: 'io.github.aaudraa.ornekgiris',
        certsSha256: [cert],
        hasPasswordField: false,
      );
      expect(
        directFillCandidate(
          target: firstStep,
          matches: only(passkeyOnly, LoginMatchKind.app),
        ),
        same(passkeyOnly),
      );
    });

    test('doğrulanmış sitedeki tek kayıt doğrudan dolar', () {
      final result = directFillCandidate(
        target: app,
        matches: only(matched, LoginMatchKind.verifiedSite),
      );
      expect(result, same(matched));
    });

    test('doğrulanmış ilgili sitede liste açılır, uyarı çıkmaz', () {
      final related = only(matched, LoginMatchKind.verifiedRelated);
      expect(directFillCandidate(target: app, matches: related), isNull);
      expect(
        fillWarnings(target: app, item: matched, matches: related),
        isEmpty,
      );
    });

    test('güvenilen tarayıcıda https ve alan adı tutan tek kayıt '
        'doğrudan dolar', () {
      final result = directFillCandidate(
        target: browser,
        matches: only(matched, LoginMatchKind.exactHost),
      );
      expect(result, same(matched));
    });

    // Denetim (2026-12-13): kardeş alt alan adı başka birinin sitesi
    // olabilir; kullanıcı kaydı listede görüp seçer.
    LoginItem at(String url) => LoginItem(
      id: Uint8List.fromList([9]),
      content: LoginContent(name: 'Site', password: 'deneme', urls: [url]),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    AutofillTarget page(String host) => AutofillTarget(
      packageName: 'com.android.chrome',
      certsSha256: const [cert],
      webDomain: host,
      webScheme: 'https',
    );

    test('kardeş alt alan adındaki tek kayıtta liste açılır', () {
      final portal = at('https://portal.uni.edu');
      final result = directFillCandidate(
        target: page('saldirgan.uni.edu'),
        matches: only(portal, LoginMatchKind.sameSite),
      );
      expect(result, isNull);
    });

    test('kaydın alt alan adındaki tek kayıt sorulmadan dolar', () {
      final bank = at('https://banka.com');
      final result = directFillCandidate(
        target: page('giris.banka.com'),
        matches: only(bank, LoginMatchKind.sameSite),
      );
      expect(result, same(bank));
    });

    test('hedefin sondaki noktası yok sayılır, kayıt sorulmadan dolar', () {
      final bank = at('https://banka.com');
      final result = directFillCandidate(
        target: page('giris.banka.com.'),
        matches: only(bank, LoginMatchKind.sameSite),
      );
      expect(result, same(bank));
    });

    test('kaydın üst alan adındaki tek kayıtta liste açılır', () {
      final login = at('https://giris.banka.com');
      final result = directFillCandidate(
        target: page('banka.com'),
        matches: only(login, LoginMatchKind.sameSite),
      );
      expect(result, isNull);
    });

    test('iki eşleşmede liste açılır', () {
      final result = directFillCandidate(
        target: app,
        matches: LoginMatches(
          matches: [
            LoginMatch(matched, LoginMatchKind.app),
            LoginMatch(other, LoginMatchKind.app),
          ],
          signatureMismatches: const [],
        ),
      );
      expect(result, isNull);
    });

    test('http sayfada liste açılır', () {
      const insecure = AutofillTarget(
        packageName: 'com.android.chrome',
        certsSha256: [cert],
        webDomain: 'github.com',
        webScheme: 'http',
      );
      final result = directFillCandidate(
        target: insecure,
        matches: only(matched, LoginMatchKind.exactHost),
      );
      expect(result, isNull);
    });

    test('tarayıcı bağlantı türünü bildirmezse liste açılır', () {
      // Güvenlik tasarımı: yalnızca https olan kayıt sorulmadan doldurulur.
      const unknown = AutofillTarget(
        packageName: 'com.android.chrome',
        certsSha256: [cert],
        webDomain: 'github.com',
      );
      final result = directFillCandidate(
        target: unknown,
        matches: only(matched, LoginMatchKind.exactHost),
      );
      expect(result, isNull);
    });

    test('web sayfası gösteren uygulamada liste açılır', () {
      const webView = AutofillTarget(
        packageName: 'com.banka.mobil',
        certsSha256: [cert],
        inWebView: true,
      );
      final result = directFillCandidate(
        target: webView,
        matches: only(matched, LoginMatchKind.app),
      );
      expect(result, isNull);
    });

    test('başka bir kayıtta imza tutmuyorsa liste açılır', () {
      expect(directFillCandidate(target: app, matches: matches), isNull);
    });

    test('eşleşme yoksa liste açılır', () {
      expect(
        directFillCandidate(target: app, matches: LoginMatches.empty),
        isNull,
      );
    });
  });
}
