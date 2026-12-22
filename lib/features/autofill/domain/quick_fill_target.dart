import 'package:keykey/core/platform/platform_api.g.dart';
import 'package:keykey/features/autofill/domain/browser_frame.dart';
import 'package:keykey/features/vault/application/login_search.dart';

/// Windows'ta tarayıcı sayılan programlar (dosya adıyla, küçük harf).
/// Tasarım: `resources/docs/masaustu-doldurma.md`, "Kısayol ve hedef".
const browserExeNames = {
  'zen.exe',
  'firefox.exe',
  'chrome.exe',
  'msedge.exe',
  'brave.exe',
  'opera.exe',
  'vivaldi.exe',
};

/// Tarayıcıların pencere başlığının sonuna eklediği ad. Tire ya da uzun
/// çizgiyle ayrılır.
final _browserSuffix = RegExp(
  r'\s+[-—–]\s+(zen browser|zen|mozilla firefox|firefox|google chrome|'
  r'chrome|microsoft​? edge|edge|brave|opera|vivaldi)$',
  caseSensitive: false,
);

/// Kısayola basıldığında öndeki pencere.
final class QuickFillTarget {
  const new({
    required this.exeName,
    required this.title,
    required this.isBrowser,
    this.focusKnown = true,
    this.field = QuickFillField.unknown,
    this.frame,
  });

  /// Eklentinin bildirdiği çerçeve için hedef: site kesin bilinir, doldurma
  /// tuşla değil eklentiyle yapılır.
  factory forFrame(BrowserFrame frame, QuickFillField field) => QuickFillTarget(
    exeName: '',
    title: frame.origin.host,
    isBrowser: true,
    field: field,
    frame: frame,
  );

  /// Programın küçük harfli dosya adı (`steam.exe`).
  final String exeName;

  /// Pencerenin başlığı.
  final String title;

  final bool isBrowser;

  /// Kısayol anında odaklı kutu biliniyor mu. Bilinmiyorsa seçim yazılmaz,
  /// ikinci basışı bekler (`resources/docs/masaustu-doldurma.md`, "Kutuyu
  /// göremeyince: ikinci basış").
  final bool focusKnown;

  /// Odaklı kutunun türü: Enter neyi yazacağını buna göre seçer.
  final QuickFillField field;

  /// Zen eklentisi bağlıysa odaklı kutunun çerçevesi; `null` ise site
  /// başlıktan tahmin edilir ve tuşla yazılır.
  final BrowserFrame? frame;

  /// Başlığın tarayıcı eki atılmış hâli; tarayıcı değilse başlığın kendisi.
  String get siteTitle => switch (frame) {
    final frame? => frame.origin.host,
    null when isBrowser => title.trim().replaceFirst(_browserSuffix, ''),
    null => title.trim(),
  };

  /// Son seçim deposunun anahtarı: uygulamada dosya adı, tarayıcıda dosya
  /// adı ve sitenin başlığı.
  String get choiceKey => switch (frame) {
    final frame? => webChoiceKey(frame.origin),
    null when isBrowser => '$exeName|${foldForSearch(siteTitle)}',
    null => exeName,
  };

  /// Eklentinin kısayolda bildirdiği çerçeveyle aynı hedef.
  QuickFillTarget withFrame(BrowserFrame frame, QuickFillField field) =>
      QuickFillTarget(
        exeName: exeName,
        title: title,
        isBrowser: true,
        field: field,
        frame: frame,
      );
}

/// Eklentiyle doldurulan sitenin son seçim anahtarı.
String webChoiceKey(WebOrigin origin) => 'web|${origin.host}';
