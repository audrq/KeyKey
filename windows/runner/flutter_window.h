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
#include "surface_recovery.h"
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

  bool CanProbe();
  void StartProbe(bool activation = false);
  void StopProbe();
  void ScheduleProbe(UINT delay);
  void NudgeSurface();
  bool MeasureFrame(HWND child, LONG width, LONG height);
  void RecoverSurface();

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
  bool sizing_ = false;
  enum class Probe { kIdle, kWaiting, kMeasuring, kRecovering };
  Probe probe_ = Probe::kIdle;
  // StopProbe çağrılsa bile MoveWindow dönene kadar kapanış bekler.
  bool in_move_ = false;
  MSG deferred_close_{};
  // Son yoklamada motor kare çizdi mi; çizmediyse ekran suçlanmaz.
  bool frame_drawn_ = false;
  bool frame_missed_ = false;
  // Motorun tek geri çağrı yeri var: bekleyenin üstüne yazılırsa sarmalayıcı
  // boş işlevi çağırıp süreci düşürür.
  bool frame_callback_pending_ = false;
  bool waited_for_frame_ = false;
  keykey::recovery::FrameFailures failures_;
  uint64_t probe_started_ = 0;
  uint64_t cooldown_until_ = 0;

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
