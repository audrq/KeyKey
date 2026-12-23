import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:keykey/app/theme.dart';
import 'package:keykey/app/ui/kk_metrics.dart';

/// Yüzeylerin, camın ve zeminin renkleri (tasarım belgesi, "Renkler").
@immutable
class KkGlass extends ThemeExtension<KkGlass> {
  const new({
    required this.ground,
    required this.fill,
    required this.surface2,
    required this.raised,
    required this.accent,
    required this.muted,
    required this.hairline,
    required this.border,
    required this.highlight,
    required this.shadow,
    required this.scrim,
    required this.tint,
    required this.lens,
    required this.navFill,
    required this.panelFill,
    required this.brand,
    required this.onBrand,
    required this.brandStroke,
    required this.glow,
    required this.good,
    required this.warn,
    this._layer,
    this.fluent = false,
  });

  /// Windows görünümü (`resources/docs/windows-gorunumu.md`): zemin düz,
  /// ışık ve cam yok; parçalar Fluent ölçülerine geçer.
  final bool fluent;

  /// Zeminin düz rengi: ekranın arkası.
  final Color ground;

  /// Windows'ta içerik katmanı: gezinme bölmesinin yanındaki, zeminden bir
  /// ton açık yüzey (Fluent'in "layer"ı). Telefonda zeminle aynı.
  Color get layer => _layer ?? ground;

  /// Kartların ve grupların köşesi: telefonda 24, Windows'ta 8.
  double get cardRadius => fluent ? 8 : KkMetrics.cardRadius;
  final Color? _layer;

  /// Yüzey: grup kutusu, durum kartı ve düz alt pencereler. Saydam değil.
  final Color fill;

  /// Yüzey 2: arama ve metin kutusu, ikincil düğme, yuvarlak eylem.
  final Color surface2;

  /// Ekranın üstüne açılan dolu yüzeyler: ⋮ menüsü, bildirim. Koyu temada
  /// yüzeyden bir ton açık, altındaki gruplardan ayrılsın.
  final Color raised;

  /// Mürekkep: yazı, simge ve ana düğmenin dolgusu.
  final Color accent;

  /// Soluk: alt satır, etiket, etkin olmayan sekme.
  final Color muted;

  /// Satır ayracı.
  final Color hairline;

  /// Cam yüzeyin 1 px iç çizgisi.
  final Color border;

  /// Cam yüzeyin üst kenarındaki 1 px parlaklık.
  final Color highlight;

  /// Cam yüzeyin gölgesi.
  final Color shadow;

  /// + paneli ve alt pencerelerin arkasındaki karartma.
  final Color scrim;

  /// Seçim örtüsü: üst çubuk düğmeleri, basılı zemin.
  final Color tint;

  /// Alt menüde etkin sekmenin arkasındaki mercek.
  final Color lens;

  /// Alt menünün cam dolgusu.
  final Color navFill;

  /// + panelinin cam dolgusu.
  final Color panelFill;

  /// Marka turuncusu: yalnızca K logosu, "+" ve 2FA halkası.
  final Color brand;

  /// Turuncunun üstündeki simge.
  final Color onBrand;

  /// İnce turuncu çizgi (2FA halkası): zeminde 3:1 görünsün diye açık
  /// temada daha koyu.
  final Color brandStroke;

  /// Kök ekranların tepesindeki sıcak ışık; zeminin parçası.
  final Color glow;

  /// Durum kartında "iyi" rengi.
  final Color good;

  /// Durum kartında ve uyarılarda "dikkat" rengi.
  final Color warn;

  /// Temada yoksa (ör. temasız test uygulaması) parlaklığa uyan KeyKey
  /// değerleri.
  static KkGlass of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<KkGlass>() ??
        (theme.brightness == Brightness.dark ? AppTheme.dark : AppTheme.light)
            .extension<KkGlass>()!;
  }

  @override
  KkGlass copyWith() => this;

  @override
  KkGlass lerp(KkGlass? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return KkGlass(
      ground: c(ground, other.ground),
      layer: c(layer, other.layer),
      fill: c(fill, other.fill),
      surface2: c(surface2, other.surface2),
      raised: c(raised, other.raised),
      accent: c(accent, other.accent),
      muted: c(muted, other.muted),
      hairline: c(hairline, other.hairline),
      border: c(border, other.border),
      highlight: c(highlight, other.highlight),
      shadow: c(shadow, other.shadow),
      scrim: c(scrim, other.scrim),
      tint: c(tint, other.tint),
      lens: c(lens, other.lens),
      navFill: c(navFill, other.navFill),
      panelFill: c(panelFill, other.panelFill),
      brand: c(brand, other.brand),
      onBrand: c(onBrand, other.onBrand),
      brandStroke: c(brandStroke, other.brandStroke),
      glow: c(glow, other.glow),
      good: c(good, other.good),
      warn: c(warn, other.warn),
      fluent: t < 0.5 ? fluent : other.fluent,
    );
  }
}

/// Yarı saydam cam yüzey: dolgu, ince kenar ve yumuşak gölge; [sheen] ile
/// üstten sönen parıltı. Gerçek bulanıklaştırma ([blur]) pahalıdır; yalnızca
/// içeriğin altından kaydığı ya da üstüne açıldığı yüzeylerde kullanılır.
class GlassSurface extends StatelessWidget {
  const new({
    required this.child,
    this.borderRadius,
    this.blur = false,
    this.strong = false,
    this.padding,
    this.fill,
    this.vibrant = false,
    this.sheen = false,
    super.key,
  });

  static const double blurSigma = 20;

  /// Alt menünün buzlu camı: arkadaki şekiller dağılır ama seçilir; yazı
  /// okunmaz.
  static const double navBlurSigma = 10;

  /// Bulanık arkaplanın renk doygunluğu artışı ([vibrant]).
  static const double vibrance = 2.1;

  /// Temadaki dolgu yerine kullanılacak renk (ör. alt menü).
  final Color? fill;

  /// Arkadaki içeriği daha güçlü bulanıklaştırıp renklerini canlandırır
  /// (yalnızca [blur] ile).
  final bool vibrant;

  /// Üstten aşağı sönen beyaz parıltı: buzlu camın ışığı (alt menü).
  ///
  /// Tepede ince parlak şerit yok: kartlarda (telefon denemesi 6) ve alt
  /// menüde iki temada da beyaz çizgi olarak göze batıyordu (telefon
  /// denemesi 17).
  final bool sheen;

  final Widget child;

  /// Verilmezse kart köşesi ([KkGlass.cardRadius]).
  final BorderRadius? borderRadius;
  final bool blur;

  /// "+" kutusu gibi bulanık yüzeyler için daha dolgun cam.
  final bool strong;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    final glass = KkGlass.of(context);
    final borderRadius =
        this.borderRadius ?? BorderRadius.circular(glass.cardRadius);
    Widget surface = DecoratedBox(
      decoration: BoxDecoration(
        color: fill ?? (strong ? glass.panelFill : glass.fill),
        borderRadius: borderRadius,
        border: Border.all(color: glass.border),
      ),
      child: Stack(
        fit: StackFit.passthrough,
        children: [
          // İçteki ListTile ve InkWell'in dalgası cam dolgunun üstünde
          // görünsün; dalga köşelerden taşmasın.
          Material(
            type: MaterialType.transparency,
            borderRadius: borderRadius,
            clipBehavior: Clip.antiAlias,
            child: padding == null
                ? child
                : Padding(padding: padding!, child: child),
          ),
          if (sheen)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        glass.highlight.withValues(
                          alpha: glass.highlight.a * 0.4,
                        ),
                        glass.highlight.withValues(alpha: 0),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    if (blur) {
      surface = ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: vibrant
              ? ui.ImageFilter.compose(
                  outer: kkSaturation(vibrance),
                  inner: ui.ImageFilter.blur(
                    sigmaX: navBlurSigma,
                    sigmaY: navBlurSigma,
                  ),
                )
              : ui.ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
          child: surface,
        ),
      );
    }
    // Windows'un katmanları gölgesiz; yalnızca ince çizgi.
    if (glass.fluent) return surface;
    return CustomPaint(
      painter: _OuterShadowPainter(glass.shadow, borderRadius),
      child: surface,
    );
  }
}

/// Renk doygunluğunu [amount] katına çıkaran süzgeç (1 değişmez, 0 gri
/// tonlama).
ColorFilter kkSaturation(double amount) {
  const r = 0.2126;
  const g = 0.7152;
  const b = 0.0722;
  final s = amount;
  return ColorFilter.matrix([
    r * (1 - s) + s, g * (1 - s), b * (1 - s), 0, 0, //
    r * (1 - s), g * (1 - s) + s, b * (1 - s), 0, 0, //
    r * (1 - s), g * (1 - s), b * (1 - s) + s, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);
}

/// [GlassSurface] görünümünün sliver karşılığı için dolgu, kenar ve gölge.
/// [DecoratedSliver] kutusuz yüzeylerde kullanılır.
class GlassSurfaceDecoration extends Decoration {
  const new(this.glass, {this.borderRadius});

  final KkGlass glass;
  final BorderRadius? borderRadius;

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _GlassSurfaceBoxPainter(
        glass,
        borderRadius ?? BorderRadius.circular(glass.cardRadius),
        onChanged,
      );

  @override
  bool operator ==(Object other) =>
      other is GlassSurfaceDecoration &&
      identical(other.glass, glass) &&
      other.borderRadius == borderRadius;

  @override
  int get hashCode => Object.hash(identityHashCode(glass), borderRadius);
}

class _GlassSurfaceBoxPainter extends BoxPainter {
  new(this.glass, this.radius, VoidCallback? onChanged) : super(onChanged) {
    _surface = BoxDecoration(
      color: glass.fill,
      borderRadius: radius,
      border: Border.all(color: glass.border),
    ).createBoxPainter(onChanged);
  }

  final KkGlass glass;
  final BorderRadius radius;
  late final BoxPainter _surface;

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size!;
    if (!glass.fluent) {
      canvas
        ..save()
        ..translate(offset.dx, offset.dy);
      _OuterShadowPainter(glass.shadow, radius).paint(canvas, size);
      canvas.restore();
    }
    _surface.paint(canvas, offset, configuration);
  }

  @override
  void dispose() {
    _surface.dispose();
    super.dispose();
  }
}

/// Gölgeyi yalnızca yüzeyin dışına çizer. `BoxShadow` yarı saydam kartın
/// altını da karartır ve yazının kontrastını düşürürdü.
class _OuterShadowPainter extends CustomPainter {
  new(this.color, this.radius);

  final Color color;
  final BorderRadius radius;

  @override
  void paint(Canvas canvas, Size size) {
    if (color.a == 0) return;
    final rrect = radius.toRRect(Offset.zero & size);
    canvas
      ..save()
      ..clipPath(
        Path.combine(
          PathOperation.difference,
          Path()..addRect((Offset.zero & size).inflate(60)),
          Path()..addRRect(rrect),
        ),
      )
      ..drawRRect(
        rrect.shift(const Offset(0, 8)),
        Paint()
          ..color = color
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_OuterShadowPainter old) =>
      old.color != color || old.radius != radius;
}
