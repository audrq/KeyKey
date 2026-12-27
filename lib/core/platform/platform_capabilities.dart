import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Uygulamanın çalıştığı platformda hangi özelliklerin bulunduğu.
///
/// Ekranlar neyi göstereceğine yalnızca buradan karar verir; platformun
/// adına kendileri bakmaz. Tasarım: `resources/docs/windows.md`, "Platform
/// ayrımı".
final class PlatformCapabilities {
  const new({
    required this.autofill,
    required this.passkeys,
    required this.cameraQr,
    required this.plainKeyboardSetting,
    required this.playServices,
    required this.windowsHello,
    required this.wideLayout,
    required this.clipboardImage,
    required this.desktopLockRules,
    required this.quickFill,
    required this.runAtStartup,
    required this.updateCheck,
  });

  static const android = PlatformCapabilities(
    autofill: true,
    passkeys: true,
    cameraQr: true,
    plainKeyboardSetting: true,
    playServices: true,
    windowsHello: false,
    wideLayout: false,
    clipboardImage: false,
    desktopLockRules: false,
    quickFill: false,
    runAtStartup: false,
    updateCheck: false,
  );

  static const windows = PlatformCapabilities(
    autofill: false,
    passkeys: false,
    cameraQr: false,
    plainKeyboardSetting: false,
    playServices: false,
    windowsHello: true,
    wideLayout: true,
    clipboardImage: true,
    desktopLockRules: true,
    quickFill: true,
    runAtStartup: true,
    updateCheck: true,
  );

  /// Android'in otomatik doldurma servisi.
  final bool autofill;

  /// Android 14+'ın passkey sağlayıcısı.
  final bool passkeys;

  /// Kameradan QR okuma.
  final bool cameraQr;

  /// "Gizli olmayan kutularda normal klavye" ayarı (Android klavyeleri).
  final bool plainKeyboardSetting;

  /// Google Play hizmetleri açıklamaları.
  final bool playServices;

  /// Parmak izi yerine Windows Hello metinleri.
  final bool windowsHello;

  /// Geniş pencerede liste ve ayrıntı yan yana.
  final bool wideLayout;

  /// Panodaki görselden QR okuma.
  final bool clipboardImage;

  /// Pencere kuralları: arka plan süresi yalnızca simge durumunda işler,
  /// başka pencereye geçmek kilitlemez (resources/docs/windows.md, "Kilit").
  final bool desktopLockRules;

  /// Kısayolla doldurma, bildirim alanı (resources/docs/masaustu-doldurma.md).
  final bool quickFill;

  /// "Windows açılınca başlat" (Run anahtarı; paketli uygulamada yok).
  final bool runAtStartup;

  /// Kurucu sürümü güncellemeleri KeyKey'in sitesinden denetler.
  final bool updateCheck;

  /// Store (MSIX) paketi: Run anahtarı ve kurucuyla güncelleme yok.
  PlatformCapabilities packaged() => PlatformCapabilities(
    autofill: autofill,
    passkeys: passkeys,
    cameraQr: cameraQr,
    plainKeyboardSetting: plainKeyboardSetting,
    playServices: playServices,
    windowsHello: windowsHello,
    wideLayout: wideLayout,
    clipboardImage: clipboardImage,
    desktopLockRules: desktopLockRules,
    quickFill: quickFill,
    runAtStartup: false,
    updateCheck: false,
  );
}

/// `bootstrap` platforma göre doldurur; varsayılan Android'dir.
final platformCapabilitiesProvider = Provider<PlatformCapabilities>(
  (ref) => PlatformCapabilities.android,
);
