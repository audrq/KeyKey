import 'dart:async';
import 'dart:typed_data';

import 'package:keykey/core/platform/desktop_settings.dart';
import 'package:keykey/core/platform/platform_api.g.dart';

/// C++ köprüsünün sahtesi: çağrıları kaydeder.
final class FakeDesktopApi implements DesktopApi {
  final calls = <String>[];
  final typed = <TypeRequest>[];
  bool registerResult = true;
  bool packaged = false;
  bool runAtStartup = false;

  /// KeyKey'in penceresi ekranda mı (`isWindowShown`).
  bool windowShown = true;

  /// Verilirse `isWindowShown` yanıtı bu tamamlanana kadar gecikir.
  Completer<bool>? shownGate;
  TypeResult typeResult = TypeResult.ok;

  /// Bilgisayarın boşta kaldığı süre (`idleMilliseconds`).
  Duration idle = Duration.zero;

  /// Verilirse yazma bu tamamlanana kadar sürer (yazma sırasında kilit).
  Completer<TypeResult>? typeGate;

  @override
  Future<bool> registerHotkey(int modifiers, int virtualKey) async {
    calls.add('registerHotkey($modifiers,$virtualKey)');
    return registerResult;
  }

  @override
  Future<void> unregisterHotkey() async => calls.add('unregisterHotkey');

  @override
  Future<void> enterQuickFill() async => calls.add('enterQuickFill');

  @override
  Future<void> exitQuickFill() async => calls.add('exitQuickFill');

  @override
  Future<TypeResult> type(TypeRequest request) async {
    calls.add('type');
    typed.add(request);
    return await (typeGate?.future ?? Future.value(typeResult));
  }

  @override
  Future<void> setTrayTexts(String open, String lock, String quit) async =>
      calls.add('setTrayTexts');

  @override
  Future<void> setCloseToTray(bool enabled) async =>
      calls.add('setCloseToTray($enabled)');

  @override
  Future<void> setRunAtStartup(bool enabled) async {
    calls.add('setRunAtStartup($enabled)');
    runAtStartup = enabled;
  }

  @override
  Future<bool> isRunAtStartup() async => runAtStartup;

  @override
  Future<bool> isPackaged() async => packaged;

  @override
  Future<bool> isWindowShown() async =>
      await (shownGate?.future ?? Future.value(windowShown));

  @override
  Future<void> showMainWindow() async => calls.add('showMainWindow');

  /// DPAPI'nin sahtesi: baytları ters çevirir; [failProtect] ise `null`.
  bool failProtect = false;

  @override
  Future<Uint8List?> protectForUser(Uint8List data) async =>
      failProtect ? null : Uint8List.fromList(data.reversed.toList());

  @override
  Future<Uint8List?> unprotectForUser(Uint8List data) async =>
      Uint8List.fromList(data.reversed.toList());

  @override
  Future<void> launchInstallerAndExit(String path) async =>
      calls.add('launchInstallerAndExit($path)');

  @override
  Future<void> quit() async => calls.add('quit');

  @override
  Future<int> idleMilliseconds() async => idle.inMilliseconds;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Masaüstü ayarlarını dosyasız sabitler; `change` yalnızca bellekte.
final class FixedDesktopSettings extends DesktopSettingsController {
  new(this.initial);

  final DesktopSettings initial;

  @override
  Future<DesktopSettings> build() async => initial;
}
