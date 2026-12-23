#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>

#include "app_packages_api.h"
#include "biometric_api.h"
#include "browser_pipe.h"
#include "clipboard_api.h"
#include "desktop_api.h"
#include "web_link_api.h"
#include "window_geometry.h"
#include "window_protection.h"

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // |start_hidden|: ilk karede pencere gösterilmez (--background).
  FlutterWindow(const flutter::DartProject& project, bool start_hidden);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // KeyKey'in Pigeon köprülerinin Windows karşılıklarını kaydeder.
  void RegisterPlatformApis();

  // Motorun takılı kalan boyutlandırmasını çözer: Flutter penceresine hiç
  // çizilmemiş bir boyut verir, kare gelince asıl boyuta döndürür.
  void NudgeSurface();

  std::unique_ptr<keykey::WindowsBiometric> biometric_;
  std::unique_ptr<keykey::WindowsClipboard> clipboard_;
  std::unique_ptr<keykey::WindowsWebLinks> web_links_;
  std::unique_ptr<keykey::WindowsAppPackages> app_packages_;
  std::unique_ptr<keykey::WindowProtection> window_protection_;
  std::unique_ptr<keykey::DesktopApiImpl> desktop_;
  std::unique_ptr<keykey::BrowserPipeServer> browser_;
  std::unique_ptr<keykey::WindowGeometry> geometry_;

  bool start_hidden_;

  // Simge durumundan dönüş de bir göstermedir.
  bool minimized_ = false;
  // Süren dürtmenin deneme sayısı; yoksa 0.
  int nudge_ = 0;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
