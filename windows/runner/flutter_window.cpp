#include "flutter_window.h"

#include <chrono>
#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "app_packages_api.h"
#include "clipboard_api.h"
#include "web_link_api.h"
#include "window_messages.h"
#include "window_protection.h"

namespace {

constexpr UINT_PTR kNudgeTimer = 0x4B4E;
constexpr UINT kNudgeRetryMs = 200;
constexpr int kNudgeAttempts = 10;
// Motor yeni boyutun karesini en çok 100 ms bekler
// (flutter_windows_view.cc, kWindowResizeTimeout). Bundan kısa süren
// boyutlandırmanın karesi gelmiştir.
constexpr std::chrono::milliseconds kFramePresented{90};

}  // namespace

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_hidden)
    : start_hidden_(start_hidden), project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  // Kayıtlı boyut ve konum, Flutter görünümü kurulmadan önce: yüzey ilk
  // boyutla açılır.
  geometry_ = std::make_unique<keykey::WindowGeometry>(GetHandle());
  geometry_->Restore();

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  RegisterPlatformApis();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    if (!start_hidden_) this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::RegisterPlatformApis() {
  flutter::BinaryMessenger* messenger =
      flutter_controller_->engine()->messenger();
  biometric_ = std::make_unique<keykey::WindowsBiometric>(GetHandle());
  keykey::BiometricApi::SetUp(messenger, biometric_.get());
  clipboard_ = std::make_unique<keykey::WindowsClipboard>(GetHandle());
  web_links_ = std::make_unique<keykey::WindowsWebLinks>();
  app_packages_ = std::make_unique<keykey::WindowsAppPackages>();
  keykey::ClipboardApi::SetUp(messenger, clipboard_.get());
  keykey::WebLinkApi::SetUp(messenger, web_links_.get());
  keykey::AppPackagesApi::SetUp(messenger, app_packages_.get());
  window_protection_ =
      std::make_unique<keykey::WindowProtection>(GetHandle(), messenger);
  keykey::WindowApi::SetUp(messenger, window_protection_.get());
  desktop_ = std::make_unique<keykey::DesktopApiImpl>(GetHandle(), messenger,
                                                      geometry_.get());
  keykey::DesktopApi::SetUp(messenger, desktop_.get());
  browser_ =
      std::make_unique<keykey::BrowserPipeServer>(GetHandle(), messenger);
  keykey::BrowserApi::SetUp(messenger, browser_.get());
}

void FlutterWindow::OnDestroy() {
  // Kapanırken pano hâlâ bizim kopyamızı taşıyorsa silinir.
  if (clipboard_) clipboard_->ClearIfOurs();
  window_protection_ = nullptr;
  desktop_ = nullptr;
  browser_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

// Motor, boyutlandırmanın karesi 100 ms'de gelmezse o boyutu beklemeye
// devam eder. Kare çizilmeden pencere eski boyuta dönerse yüzey zaten o
// boyuttadır: beklenen boyut sıfırlanmaz, sonraki her kare reddedilir ve
// pencere donar ya da beyaz kalır (gizle-göster ve ForceRedraw çözmez).
// Yalnızca yüzeyden farklı yeni bir boyut çözer. Flutter penceresi büyütülür
// (fazlası üst pencerede kırpılır, görünmez); kare gelmeden geri alınmaz,
// yoksa aynı takılma yeniden oluşurdu.
void FlutterWindow::NudgeSurface() {
  ::KillTimer(GetHandle(), kNudgeTimer);
  if (!flutter_controller_) return;
  HWND child = flutter_controller_->view()->GetNativeWindow();
  RECT area = GetClientArea();
  // Simge durumunda istemci alanı yok; geri açılınca yeniden denenir.
  if (area.right <= 0 || area.bottom <= 0) {
    nudge_ = 0;
    return;
  }
  // Her denemede bir öncekinden farklı bir boyut (1-3 piksel fazla).
  const int extra = 1 + nudge_++ % 3;
  const auto start = std::chrono::steady_clock::now();
  ::MoveWindow(child, 0, 0, area.right, area.bottom + extra, FALSE);
  const bool presented =
      std::chrono::steady_clock::now() - start < kFramePresented;
  if (!presented && nudge_ < kNudgeAttempts) {
    ::SetTimer(GetHandle(), kNudgeTimer, kNudgeRetryMs, nullptr);
    return;
  }
  nudge_ = 0;
  // Beklerken pencere boyutu değişmiş olabilir: o anki boyut.
  area = GetClientArea();
  ::MoveWindow(child, 0, 0, area.right, area.bottom, FALSE);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Gizliyken ya da simge durumundan gösterilen pencere dürtülür. İleti
  // sıraya girer: ShowWindow'un (ve ilk kare geri çağrısının) içinden
  // boyutlandırılmaz.
  if (message == keykey::window_message::kSurfaceNudge ||
      (message == WM_TIMER && wparam == kNudgeTimer)) {
    NudgeSurface();
    return 0;
  }
  if (message == WM_WINDOWPOSCHANGED &&
      (reinterpret_cast<const WINDOWPOS*>(lparam)->flags & SWP_SHOWWINDOW)) {
    ::PostMessageW(hwnd, keykey::window_message::kSurfaceNudge, 0, 0);
  }
  if (message == WM_SIZE) {
    if (wparam == SIZE_MINIMIZED) {
      minimized_ = true;
    } else if (minimized_) {
      minimized_ = false;
      ::PostMessageW(hwnd, keykey::window_message::kSurfaceNudge, 0, 0);
    }
  }
  // Pencere boyutu ve konumu: en küçük boyut yanıtlanır, kapanışta yazılır.
  if (geometry_) {
    if (auto result = geometry_->OnMessage(message, wparam, lparam)) {
      return *result;
    }
  }
  // Uygulamanın teması sistemden farklı olabilir: Windows renkleri
  // değişince sistemin teması değil, uygulamanın çerçeve renkleri uygulanır.
  if (message == WM_DWMCOLORIZATIONCOLORCHANGED && window_protection_ &&
      window_protection_->ReapplyFrame()) {
    return 0;
  }
  // Kilit olayları (oturum kilidi, ekran, uyku) yalnızca izlenir.
  if (window_protection_) window_protection_->OnMessage(message, wparam, lparam);
  // Kısayol, hızlı doldurma kipi, bildirim alanı.
  if (desktop_) {
    if (auto result = desktop_->OnMessage(message, wparam, lparam)) {
      return *result;
    }
  }
  // Zen köprüsünden gelen olaylar.
  if (browser_) {
    if (auto result = browser_->OnMessage(message, wparam, lparam)) {
      return *result;
    }
  }
  // Windows Hello işinin sonucu Flutter'ın iş parçacığına döner.
  if (biometric_ && biometric_->OnMessage(message, lparam)) return 0;

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
