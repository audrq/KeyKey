import 'package:flutter/material.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_metrics.dart';

/// Satırların durduğu grup kutusu: yüzey renginde, köşesi 24. Satırlar
/// arasında, avatarın sağından başlayan ince ayraç (tasarım belgesi, "Kayıt
/// satırı ve grup kutusu"). İçindeki `KkCard`'lar kendi kutularını çizmez.
class KkGroup extends StatelessWidget {
  const new({
    required this.children,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
    this.dividerIndent = defaultIndent,
    super.key,
  });

  /// Kutunun kendisi (testler için).
  static const Key surfaceKey = ValueKey('kk-group-surface');

  final List<Widget> children;
  final EdgeInsetsGeometry margin;

  /// Ayracın soldan boşluğu: 16 kenar + 44 avatar + 12 ara.
  final double dividerIndent;

  /// Ayracın varsayılan boşluğu: 16 kenar + 44 avatar + 12 ara.
  static const double defaultIndent = 72;

  /// [child] satırları grup kutusundaymış gibi çizilir (kutuyu başkası,
  /// örneğin gruplu bir liste çiziyor).
  static Widget scope({required Widget child}) => _KkGroupScope(child: child);

  /// [context] bir grup kutusunun içinde mi?
  static bool contains(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_KkGroupScope>() != null;

  @override
  Widget build(BuildContext context) {
    final glass = KkGlass.of(context);
    final radius = BorderRadius.circular(glass.cardRadius);
    return Padding(
      padding: margin,
      child: DecoratedBox(
        key: surfaceKey,
        decoration: BoxDecoration(
          color: glass.fill,
          borderRadius: radius,
          // Windows'un kartı: ince çizgi.
          border: glass.fluent ? Border.all(color: glass.border) : null,
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: Material(
            type: MaterialType.transparency,
            child: _KkGroupScope(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < children.length; i++) ...[
                    if (i > 0) Divider(height: 1, indent: dividerIndent),
                    children[i],
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [KkGroup]'in tembel liste karşılığı: satırları kendisi kurar, ayraçları
/// koyar; her satırın kendi saydam [Material]'ı vardır ve ilk/son satır
/// grubun köşe yarıçapıyla kırpılır.
class KkGroupSliver extends StatelessWidget {
  const new({
    required this.itemCount,
    required this.itemBuilder,
    this.keyBuilder,
    this.margin = const EdgeInsets.symmetric(horizontal: 16),
    this.dividerIndent = KkGroup.defaultIndent,
    this.showDividers = true,
    this.decoration,
    super.key,
  });

  final int itemCount;
  final IndexedWidgetBuilder itemBuilder;

  /// Satırın kalıcı kimliği; sıra değişince elemanı yerinde tutar.
  final Key? Function(int index)? keyBuilder;
  final EdgeInsetsGeometry margin;
  final double dividerIndent;
  final bool showDividers;

  /// Verilmezse [KkGroup] yüzeyi; parola raporu cam yüzeyi buradan verir.
  final Decoration? decoration;

  @override
  Widget build(BuildContext context) {
    final glass = KkGlass.of(context);
    final corner = Radius.circular(glass.cardRadius);
    final radius = BorderRadius.circular(glass.cardRadius);
    final surface =
        decoration ??
        BoxDecoration(
          color: glass.fill,
          borderRadius: radius,
          // Windows'un kartı: ince çizgi.
          border: glass.fluent ? Border.all(color: glass.border) : null,
        );
    final keys = keyBuilder == null
        ? null
        : [for (var i = 0; i < itemCount; i++) keyBuilder!(i)];
    Map<Key, int>? keyToIndex;
    if (keys != null) {
      keyToIndex = {};
      for (var i = 0; i < itemCount; i++) {
        final key = keys[i];
        if (key != null) keyToIndex[key] = i;
      }
    }
    BorderRadius rowRadius(int index) {
      if (itemCount == 1) return BorderRadius.all(corner);
      if (index == 0) {
        return BorderRadius.only(topLeft: corner, topRight: corner);
      }
      if (index == itemCount - 1) {
        return BorderRadius.only(bottomLeft: corner, bottomRight: corner);
      }
      return BorderRadius.zero;
    }

    Widget rowBuilder(BuildContext context, int index) {
      final border = rowRadius(index);
      return ClipRRect(
        key: keys?[index],
        borderRadius: border,
        clipBehavior: border == BorderRadius.zero ? Clip.none : Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: itemBuilder(context, index),
        ),
      );
    }

    final rows = showDividers
        ? SliverList.separated(
            itemCount: itemCount,
            separatorBuilder: (_, _) =>
                Divider(height: 1, indent: dividerIndent),
            itemBuilder: rowBuilder,
            findItemIndexCallback: keyToIndex == null
                ? null
                : (key) => keyToIndex?[key],
          )
        : SliverList.builder(
            itemCount: itemCount,
            itemBuilder: rowBuilder,
            findChildIndexCallback: keyToIndex == null
                ? null
                : (key) => keyToIndex?[key],
          );
    return SliverPadding(
      padding: margin,
      sliver: DecoratedSliver(
        key: KkGroup.surfaceKey,
        decoration: surface,
        sliver: KkGroup.scope(child: rows),
      ),
    );
  }
}

class _KkGroupScope extends InheritedWidget {
  const new({required super.child});

  @override
  bool updateShouldNotify(_KkGroupScope old) => false;
}

/// Bölüm başlığı: 20/26, w700; yanında soluk sayı. [onMore] verilirse
/// sağda "›" durur, satırın tamamı dokunulur ve [moreLabel] ile okunur.
class KkSectionHeader extends StatelessWidget {
  const new({
    required this.title,
    this.count,
    this.onMore,
    this.moreLabel,
    super.key,
  });

  final String title;
  final int? count;
  final VoidCallback? onMore;
  final String? moreLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.titleLarge?.copyWith(
      fontSize: KkMetrics.sectionTitle,
      height: 26 / KkMetrics.sectionTitle,
      fontWeight: FontWeight.w700,
      color: theme.colorScheme.onSurface,
    );
    final row = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(20, 8, 12, 8),
      child: Row(
        children: [
          // Başlık ve sayı kalan genişliği alır; "›" hep sağ kenarda.
          // (Flexible ile Spacer boş alanı paylaşınca "›" ortaya kayıyordu.)
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: style,
                  ),
                ),
                if (count != null) ...[
                  const SizedBox(width: 8),
                  Text(
                    '$count',
                    style: style?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (this.onMore != null)
            Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            ),
        ],
      ),
    );
    final onMore = this.onMore;
    if (onMore == null) return Semantics(header: true, child: row);
    return Semantics(
      button: true,
      header: true,
      label: moreLabel,
      child: InkWell(
        onTap: onMore,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: KkMetrics.minTouch),
          child: row,
        ),
      ),
    );
  }
}
