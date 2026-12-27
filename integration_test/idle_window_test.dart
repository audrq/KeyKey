import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

/// Windows: ekran sağlamken uzun süre kare çizilmemesi "yüzey öldü" sayılıp
/// süreç yeniden başlatılmamalı (windows/runner/surface_recovery.h). Süreç
/// kapanırsa test tamamlanamaz.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('kare çizmeyen pencere yeniden başlatılmaz', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Text('KeyKey')));
    // Kurtarma eşiği 10 sn. Test bağlaması pump olmadan kare çizmez.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(seconds: 14)),
    );
    await tester.pump();
    expect(find.text('KeyKey'), findsOneWidget);
  }, skip: !Platform.isWindows);
}
