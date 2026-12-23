import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:keykey/app/theme.dart';
import 'package:keykey/app/ui/kk_card.dart';
import 'package:keykey/app/ui/kk_glass.dart';
import 'package:keykey/app/ui/kk_group.dart';

Widget _host(Widget child, {double textScale = 1}) => MaterialApp(
  theme: AppTheme.dark,
  home: MediaQuery(
    data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
    child: Scaffold(body: ListView(children: [child])),
  ),
);

Widget _sliverHost(Widget sliver) => MaterialApp(
  theme: AppTheme.dark,
  home: Scaffold(body: CustomScrollView(slivers: [sliver])),
);

void main() {
  testWidgets('grup kutusu yüzey renginde, köşe 24, satır aralarında ayraç', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const KkGroup(
          children: [
            KkCard(title: Text('Banka')),
            KkCard(title: Text('Posta')),
            KkCard(title: Text('Oyun')),
          ],
        ),
      ),
    );
    final glass = AppTheme.dark.extension<KkGlass>()!;
    final box = tester.widget<DecoratedBox>(find.byKey(KkGroup.surfaceKey));
    final decoration = box.decoration as BoxDecoration;
    expect(decoration.color, glass.fill);
    expect(decoration.borderRadius, BorderRadius.circular(24));
    expect(find.byType(Divider), findsNWidgets(2));
    // Gruptaki satır kendi kutusunu çizmez.
    expect(
      find.descendant(
        of: find.byType(KkCard),
        matching: find.byType(GlassSurface),
      ),
      findsNothing,
    );
  });

  testWidgets("tembel grup satırının saydam Material'ı grup yüzeyinin "
      'içinde', (tester) async {
    await tester.pumpWidget(
      _sliverHost(
        KkGroupSliver(
          itemCount: 3,
          itemBuilder: (context, index) =>
              ListTile(title: Text('Satır $index'), onTap: () {}),
        ),
      ),
    );

    final row = find.widgetWithText(ListTile, 'Satır 0');
    final material = tester
        .element(row)
        .findAncestorWidgetOfExactType<Material>();
    expect(material, isNotNull);
    expect(material!.type, MaterialType.transparency);
    final surface = find.ancestor(
      of: find.byWidget(material),
      matching: find.byKey(KkGroup.surfaceKey),
    );
    expect(surface, findsOneWidget);
  });

  testWidgets('tembel grupta ilk ve son satır köşeleri kırpılıyor', (
    tester,
  ) async {
    await tester.pumpWidget(
      _sliverHost(
        KkGroupSliver(
          itemCount: 3,
          itemBuilder: (context, index) =>
              ListTile(title: Text('Satır $index'), onTap: () {}),
        ),
      ),
    );

    BorderRadius? clipOf(String text) {
      final row = find.widgetWithText(ListTile, text);
      final clip = tester
          .element(row)
          .findAncestorWidgetOfExactType<ClipRRect>();
      return clip?.borderRadius as BorderRadius?;
    }

    expect(
      clipOf('Satır 0'),
      const BorderRadius.only(
        topLeft: Radius.circular(24),
        topRight: Radius.circular(24),
      ),
    );
    expect(clipOf('Satır 1'), isNull);
    expect(
      clipOf('Satır 2'),
      const BorderRadius.only(
        bottomLeft: Radius.circular(24),
        bottomRight: Radius.circular(24),
      ),
    );
  });

  testWidgets('tembel grupta tek satır dört köşeden kırpılıyor', (
    tester,
  ) async {
    await tester.pumpWidget(
      _sliverHost(
        KkGroupSliver(
          itemCount: 1,
          itemBuilder: (context, index) =>
              ListTile(title: Text('Satır $index'), onTap: () {}),
        ),
      ),
    );

    final row = find.widgetWithText(ListTile, 'Satır 0');
    final clip = tester.element(row).findAncestorWidgetOfExactType<ClipRRect>();
    expect(clip?.borderRadius, BorderRadius.circular(24));
  });

  testWidgets('tembel grupta ayraçlar ve özel yüzey', (tester) async {
    final glass = AppTheme.dark.extension<KkGlass>()!;
    await tester.pumpWidget(
      _sliverHost(
        KkGroupSliver(
          itemCount: 2,
          showDividers: false,
          decoration: GlassSurfaceDecoration(glass),
          itemBuilder: (context, index) =>
              ListTile(title: Text('Satır $index')),
        ),
      ),
    );

    expect(find.byType(Divider), findsNothing);
    final surface = tester.widget<DecoratedSliver>(
      find.byKey(KkGroup.surfaceKey),
    );
    expect(surface.decoration, isA<GlassSurfaceDecoration>());
  });

  testWidgets('ayraç avatarın sağından başlar', (tester) async {
    await tester.pumpWidget(
      _host(
        const KkGroup(
          children: [
            KkCard(title: Text('A')),
            KkCard(title: Text('B')),
          ],
        ),
      ),
    );
    expect(tester.widget<Divider>(find.byType(Divider)).indent, 72);
  });

  testWidgets('bölüm başlığı: sayı soluk, › ile tek düğme', (tester) async {
    final handle = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      _host(
        KkSectionHeader(
          title: 'Parolalar',
          count: 8,
          onMore: () => taps++,
          moreLabel: 'Tümünü gör',
        ),
      ),
    );
    final title = tester.widget<Text>(find.text('Parolalar'));
    expect(title.style?.fontSize, 20);
    expect(title.style?.fontWeight, FontWeight.w700);
    final count = tester.widget<Text>(find.text('8'));
    expect(count.style?.color, AppTheme.dark.colorScheme.onSurfaceVariant);
    await tester.tap(find.text('Parolalar'));
    expect(taps, 1);
    expect(
      tester.getSize(find.byType(KkSectionHeader)).height,
      greaterThanOrEqualTo(48),
    );
    expect(find.bySemanticsLabel(RegExp('Tümünü gör')), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  testWidgets('› olmayan başlık dokunulmaz, yalnızca başlık okunur', (
    tester,
  ) async {
    await tester.pumpWidget(_host(const KkSectionHeader(title: 'Notlar')));
    expect(find.byType(InkWell), findsNothing);
    expect(find.byIcon(Icons.chevron_right_rounded), findsNothing);
  });

  testWidgets('kısa başlıkta da › sağ kenarda', (tester) async {
    // Flexible başlık ile Spacer boş alanı paylaşınca "›" ortaya kayıyordu
    // (emülatör, Görev 9).
    await tester.pumpWidget(
      _host(KkSectionHeader(title: 'A', count: 1, onMore: () {})),
    );
    final width = tester.getSize(find.byType(ListView)).width;
    expect(
      tester.getRect(find.byIcon(Icons.chevron_right_rounded)).right,
      width - 12,
    );
  });
}
