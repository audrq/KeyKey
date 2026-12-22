import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/features/vault/data/card_content.dart';

export 'package:keykey/core/platform/platform_api.g.dart'
    show AppDomain, CardFieldChoice;

/// Kullanıcının forma yazıp kaydetmeyi onayladığı değerler.
@immutable
final class AutofillSave {
  const new({required this.username, required this.password});

  final String username;
  final String password;
}

/// Forma doldurulacak kart değerleri. PIN yok: hiçbir alana doldurulmaz.
@immutable
final class AutofillCard {
  const new({
    required this.number,
    required this.cardholder,
    required this.securityCode,
    this.expMonth,
    this.expYear,
  });

  factory of(CardContent content) => AutofillCard(
    number: content.number,
    cardholder: content.cardholder,
    securityCode: content.securityCode,
    expMonth: content.expiry?.month,
    expYear: content.expiry?.year,
  );

  final String number;
  final String cardholder;
  final String securityCode;
  final int? expMonth;

  /// Dört haneli yıl.
  final int? expYear;

  /// Değerler günlüğe ya da hata metnine düşmesin.
  @override
  String toString() => 'AutofillCard(…)';
}

/// Doldurulacak formun sahibi: uygulama ve varsa web sitesi.
///
/// Kasaya bakmadan bilinenlerdir. [webDomain] yalnızca güvenilen bir
/// tarayıcıdan geldiyse doludur. Kurallar güvenlik tasarımı belgesinin
/// Otomatik doldurma bölümündedir.
@immutable
final class AutofillTarget {
  const new({
    required this.packageName,
    this.appLabel,
    this.certsSha256 = const [],
    this.webDomain,
    this.webScheme,
    this.untrustedWebDomain,
    this.inWebView = false,
    this.hasUsernameField = true,
    this.hasPasswordField = true,
    this.forCard = false,
    this.cardFieldCount = 0,
    this.tappedCardField,
    this.save,
  });

  final String packageName;
  final String? appLabel;

  /// Uygulamanın imza sertifikalarının SHA-256 özetleri. Okunamadıysa boş.
  final List<String> certsSha256;

  final String? webDomain;
  final String? webScheme;

  /// Tarayıcı olmayan bir uygulamanın bildirdiği alan adı (WebView).
  /// Eşleştirmede kullanılmaz.
  final String? untrustedWebDomain;

  /// Tarayıcı olmayan bir uygulamanın formu bir web sayfasında (WebView).
  /// Alan adı bildirilmemiş olabilir.
  final bool inWebView;

  /// Tarayıcı olmayan bir uygulama bir web sayfası gösteriyor.
  bool get showsWebPage => inWebView || untrustedWebDomain != null;

  final bool hasUsernameField;
  final bool hasPasswordField;

  /// Ekran "KeyKey ile kart doldur" önerisinden açıldı: kart listesi
  /// gösterilir.
  final bool forCard;

  /// Adsız kart formundaki geniş kutu sayısı; adsız kart hedefi yoksa 0.
  final int cardFieldCount;

  /// Adsız kart formunda kullanıcının dokunduğu geniş kutunun yukarıdan
  /// 0'dan başlayan sırası; hedefsiz istekte `null`.
  final int? tappedCardField;

  /// Adsız kart formunda dokunulan kutunun türü sorulacak mı.
  bool get askCardField =>
      tappedCardField != null &&
      cardFieldCount >= 2 &&
      tappedCardField! >= 0 &&
      tappedCardField! < cardFieldCount;

  /// Ekran kaydetmek için açıldıysa formdaki değerler; doldurmada `null`.
  final AutofillSave? save;

  bool get isWeb => webDomain != null;
}

/// Doldurma ekranının Android tarafı. Testler kendi sahtesini verir.
abstract interface class AutofillBridge {
  /// Ekranı açan istek; ekran bir istekle açılmadıysa `null`.
  Future<AutofillTarget?> currentTarget();

  /// [packageName] verilen imza özetlerinin hepsiyle imzalanmış mı.
  Future<bool> hasSigningCertificates(String packageName, List<String> certs);

  /// [packageName]'in bildirdiği alan adları ve Android'in onları doğrulayıp
  /// doğrulamadığı (Android 12+). Daha eski sürümde ya da okunamazsa boş.
  Future<List<AppDomain>> appDomains(String packageName);

  /// Değerleri forma verir; Android [notice] bildirimini gösterir ve ekranı
  /// kapatır. Bildirim yalnızca kaydın adını taşır.
  Future<void> fill({
    required String username,
    required String password,
    required String notice,
  });

  /// Kartı forma verir; Android [notice] bildirimini gösterir ve ekranı
  /// kapatır. Bildirim yalnızca kartın adını ya da marka ve son dört haneyi
  /// taşır. Hedefli adsız kart isteğinde [field] kullanıcının seçimini,
  /// [otherField] ise öteki değerin yazılacağı 0'dan başlayan geniş kutu
  /// sırasını taşır (`null` ise yalnızca dokunulan kutu dolar).
  Future<void> fillCard({
    required AutofillCard card,
    required String notice,
    CardFieldChoice? field,
    int? otherField,
  });

  /// Hiçbir şey doldurmadan kapatır. Kaydetme bitince de kullanılır.
  Future<void> cancel();

  /// İsteğin uygulamasında KeyKey artık ne doldurmayı ne kaydetmeyi önerir;
  /// Android [notice] bildirimini gösterir ve ekranı kapatır.
  Future<void> blockCurrentApp({required String notice});
}

final class PigeonAutofillBridge implements AutofillBridge {
  final _api = AutofillApi();

  @override
  Future<AutofillTarget?> currentTarget() async {
    final request = await _api.currentRequest();
    if (request == null) return null;
    return AutofillTarget(
      packageName: request.packageName,
      appLabel: request.appLabel,
      certsSha256: List.unmodifiable(request.certsSha256),
      webDomain: request.webDomain,
      webScheme: request.webScheme,
      untrustedWebDomain: request.untrustedWebDomain,
      inWebView: request.inWebView,
      hasUsernameField: request.hasUsernameField,
      hasPasswordField: request.hasPasswordField,
      forCard: request.forCard,
      cardFieldCount: request.cardFieldCount,
      tappedCardField: request.tappedCardField,
      save: switch (request.save) {
        final save? => AutofillSave(
          username: save.username,
          password: save.password,
        ),
        null => null,
      },
    );
  }

  @override
  Future<bool> hasSigningCertificates(String packageName, List<String> certs) =>
      _api.hasSigningCertificates(packageName, certs);

  @override
  Future<List<AppDomain>> appDomains(String packageName) =>
      _api.appDomains(packageName);

  @override
  Future<void> fill({
    required String username,
    required String password,
    required String notice,
  }) => _api.fill(username, password, notice);

  @override
  Future<void> fillCard({
    required AutofillCard card,
    required String notice,
    CardFieldChoice? field,
    int? otherField,
  }) => _api.fillCard(
    CardFillValues(
      number: card.number,
      cardholder: card.cardholder,
      expMonth: card.expMonth,
      expYear: card.expYear,
      securityCode: card.securityCode,
    ),
    notice,
    field,
    otherField,
  );

  @override
  Future<void> cancel() => _api.cancel();

  @override
  Future<void> blockCurrentApp({required String notice}) =>
      _api.blockCurrentApp(notice);
}

final autofillBridgeProvider = Provider<AutofillBridge>(
  (ref) => throw UnimplementedError('Doldurma köprüsü sağlanmadı.'),
);

/// Ekranı açan istek, bir kez okunur.
final autofillTargetProvider = FutureProvider<AutofillTarget?>(
  (ref) => ref.watch(autofillBridgeProvider).currentTarget(),
);
