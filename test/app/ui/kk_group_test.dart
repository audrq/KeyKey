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

class _StatefulRow extends StatefulWidget {
  const new(this.label);

  final String label;

  @override
  State<_StatefulRow> createState() => _StatefulRowState();
}

class _StatefulRowState extends State<_StatefulRow> {
  int taps = 0;

  @override
  Widget build(BuildContext context) =>
      ListTile(title: Text(widget.label), onTap: () => setState(() => taps++));
}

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
          keyBuilder: (index) => ValueKey('satır-$index'),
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
    expect(
      tester.widget(find.byKey(const ValueKey('satır-0'))),
      isA<ClipRRect>(),
    );
  });

  for (final showDividers in [true, false]) {
    final suffix = showDividers ? 'ayraçlı' : 'ayraçsız';
    testWidgets('tembel grupta satır durumu itemCount değişince korunuyor '
        '($suffix)', (tester) async {
      var labels = ['A', 'B'];
      late StateSetter setHostState;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return CustomScrollView(
                  slivers: [
                    KkGroupSliver(
                      itemCount: labels.length,
                      showDividers: showDividers,
                      keyBuilder: (index) => ValueKey(labels[index]),
                      itemBuilder: (context, index) =>
                          _StatefulRow(labels[index]),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      Finder rowOf(String label) => find.byWidgetPredicate(
        (widget) => widget is _StatefulRow && widget.label == label,
      );
      final rowB = rowOf('B');
      final stateB = tester.state<_StatefulRowState>(rowB);
      await tester.tap(rowB);
      await tester.pump();
      expect(stateB.taps, 1);

      setHostState(() => labels = ['A', 'B', 'C']);
      await tester.pump();
      expect(identical(tester.state<_StatefulRowState>(rowB), stateB), isTrue);
      expect(stateB.taps, 1);
    });

    testWidgets('tembel grupta satır durumu sıra değişince korunuyor '
        '($suffix)', (tester) async {
      var labels = ['A', 'B'];
      late StateSetter setHostState;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.dark,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setHostState = setState;
                return CustomScrollView(
                  slivers: [
                    KkGroupSliver(
                      itemCount: labels.length,
                      showDividers: showDividers,
                      keyBuilder: (index) => ValueKey(labels[index]),
                      itemBuilder: (context, index) =>
                          _StatefulRow(labels[index]),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
      Finder rowOf(String label) => find.byWidgetPredicate(
        (widget) => widget is _StatefulRow && widget.label == label,
      );
      final rowA = rowOf('A');
      final stateA = tester.state<_StatefulRowState>(rowA);
      await tester.tap(rowA);
      await tester.pump();
      expect(stateA.taps, 1);

      setHostState(() => labels = ['B', 'A']);
      await tester.pump();
      expect(identical(tester.state<_StatefulRowState>(rowA), stateA), isTrue);
      expect(stateA.taps, 1);

      setHostState(() => labels = ['A']);
      await tester.pump();
      expect(identical(tester.state<_StatefulRowState>(rowA), stateA), isTrue);
      expect(stateA.taps, 1);
    });
  }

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

    ClipRRect? clipOf(String text) {
      final row = find.widgetWithText(ListTile, text);
      return tester.element(row).findAncestorWidgetOfExactType<ClipRRect>();
    }

    final first = clipOf('Satır 0');
    final middle = clipOf('Satır 1');
    final last = clipOf('Satır 2');
    expect(
      first?.borderRadius,
      const BorderRadius.only(
        topLeft: Radius.circular(24),
        topRight: Radius.circular(24),
      ),
    );
    expect(first?.clipBehavior, Clip.antiAlias);
    expect(middle?.borderRadius, BorderRadius.zero);
    expect(middle?.clipBehavior, Clip.none);
    expect(
      last?.borderRadius,
      const BorderRadius.only(
        bottomLeft: Radius.circular(24),
        bottomRight: Radius.circular(24),
      ),
    );
    expect(last?.clipBehavior, Clip.antiAlias);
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
