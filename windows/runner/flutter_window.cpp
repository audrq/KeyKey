#include "flutter_window.h"

#include <chrono>
#include <optional>
#include <utility>

#include "app_packages_api.h"
#include "clipboard_api.h"
#include "flutter/generated_plugin_registrant.h"
#include "single_instance.h"
#include "web_link_api.h"
#include "window_messages.h"
#include "window_protection.h"

namespace {

constexpr UINT_PTR kNudgeTimer = 0x4B4E;
constexpr UINT kNudgeRetryMs = 200;
constexpr uint64_t kActivationIntervalMs = 30000;
constexpr uint64_t kProbeLimitMs = 30000;

bool IsButtonDown(WORD event) {
  return event == WM_LBUTTONDOWN || event == WM_RBUTTONDOWN ||
         event == WM_MBUTTONDOWN || event == WM_XBUTTONDOWN;
}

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

  frame_callback_pending_ = true;
  flutter_controller_->engine()->SetNextFrameCallback([this]() {
    frame_callback_pending_ = false;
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
  StopProbe();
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

bool FlutterWindow::CanProbe() {
  return flutter_controller_ && GetHandle() && !sizing_ &&
         desktop_ && !desktop_->IsQuitting() &&
         window_protection_ && window_protection_->CanProbe() &&
         ::IsWindowVisible(GetHandle()) && !::IsIconic(GetHandle());
}

void FlutterWindow::StartProbe(bool activation) {
  if (probe_ != Probe::kIdle || !CanProbe()) return;
  const uint64_t now = ::GetTickCount64();
  if (now < cooldown_until_) return;
  if (activation && probe_started_ &&
      now - probe_started_ < kActivationIntervalMs) {
    return;
  }
  probe_started_ = now;
  // ShowWindow ve ilk kare geri çağrısından çıkınca boyutlandır.
  ScheduleProbe(USER_TIMER_MINIMUM);
}

void FlutterWindow::ScheduleProbe(UINT delay) {
  probe_ = Probe::kWaiting;
  if (!::SetTimer(GetHandle(), kNudgeTimer, delay, nullptr)) StopProbe();
}

void FlutterWindow::StopProbe() {
  if (GetHandle()) ::KillTimer(GetHandle(), kNudgeTimer);
  failures_ = {};
  frame_missed_ = false;
  // İleti kutusunun iç döngüsü de gizleme ve etkinleşme gönderebilir.
  if (probe_ != Probe::kRecovering) probe_ = Probe::kIdle;
}

void FlutterWindow::RecoverSurface() {
  StopProbe();
  probe_ = Probe::kRecovering;
  if (keykey::RestartForRecovery()) {
    clipboard_->ClearIfOurs();
    desktop_->Quit();
    return;
  }
  const bool turkish =
      PRIMARYLANGID(::GetUserDefaultUILanguage()) == LANG_TURKISH;
  const wchar_t* text =
      turkish
          ? L"KeyKey ekrana çizemiyor. Ekran kartı sürücüsü sıfırlanmış "
            L"olabilir. Bilgisayarını yeniden başlat; sürerse ekran kartı "
            L"sürücünü güncelle."
          : L"KeyKey can't draw on the screen. Your graphics driver may "
            L"have reset. Restart your computer. If the problem persists, "
            L"update your graphics driver.";
  ::MessageBoxW(GetHandle(), text, L"KeyKey", MB_OK | MB_ICONWARNING);
  cooldown_until_ = ::GetTickCount64() + keykey::recovery::kWindowMs;
  probe_ = Probe::kIdle;
}

bool FlutterWindow::MeasureFrame(HWND child, LONG width, LONG height) {
  in_move_ = true;
  const auto start = std::chrono::steady_clock::now();
  const BOOL moved = ::MoveWindow(child, 0, 0, width, height, FALSE);
  const auto elapsed = std::chrono::steady_clock::now() - start;
  in_move_ = false;
  const auto frame = keykey::recovery::ClassifyFrame(
      std::chrono::duration_cast<std::chrono::milliseconds>(elapsed).count(),
      waited_for_frame_);
  waited_for_frame_ = frame.waited;

  if (deferred_close_.message) {
    const MSG close = std::exchange(deferred_close_, MSG{});
    StopProbe();
    ::SendMessageW(close.hwnd, close.message, close.wParam, close.lParam);
    return false;
  }
  // Beklerken pencere gizlenip yeniden açılmış olabilir.
  if (probe_ != Probe::kMeasuring) return false;
  if (!CanProbe()) {
    StopProbe();
    return false;
  }
  return moved && frame.presented;
}

// Takılan yüzeyi farklı bir boyut çözer. Kare gelmeden geri alınmaz.
void FlutterWindow::NudgeSurface() {
  // KillTimer kuyruktaki WM_TIMER iletisini geri çekmez.
  if (probe_ != Probe::kWaiting || in_move_) return;
  ::KillTimer(GetHandle(), kNudgeTimer);
  if (!CanProbe()) {
    StopProbe();
    return;
  }
  // Yüzey ölüyken motor kareyi çizer ama ekrana koyamaz; geri çağrı yine
  // gelir. Hiç gelmediyse Dart meşgul ya da çizecek bir şey yok demektir.
  if (std::exchange(frame_missed_, false)) {
    const uint64_t now = ::GetTickCount64();
    // Uzak oturumda ve çizmeyen motorda yoklama bir yerde bitsin.
    const bool expired = now - probe_started_ >= kProbeLimitMs;
    if (!frame_drawn_) {
      failures_ = {};
      if (expired) {
        StopProbe();
        return;
      }
    } else {
      const bool dead = failures_.Record(now, false);
      if (::GetSystemMetrics(SM_REMOTESESSION) != 0) {
        if (dead || expired) {
          StopProbe();
          return;
        }
      } else if (dead && desktop_->CanRestart() && !biometric_->IsBusy()) {
        RecoverSurface();
        return;
      }
    }
  }
  probe_ = Probe::kMeasuring;
  frame_drawn_ = false;
  if (!frame_callback_pending_) {
    frame_callback_pending_ = true;
    flutter_controller_->engine()->SetNextFrameCallback([this]() {
      frame_callback_pending_ = false;
      frame_drawn_ = true;
    });
  }
  HWND child = flutter_controller_->view()->GetNativeWindow();
  RECT area = GetClientArea();
  RECT current{};
  if (area.right <= 0 || area.bottom <= 0 ||
      !::GetClientRect(child, &current)) {
    StopProbe();
    return;
  }
  // Gizlenmeden önceki son denemeyle aynı boyut WM_SIZE üretmez.
  const LONG previous = current.bottom - area.bottom;
  const LONG extra = previous == 1 || previous == 2 ? previous + 1 : 1;
  if (MeasureFrame(child, area.right, area.bottom + extra)) {
    // Bir kare geldi: yüzey sağlam. Beklerken asıl boyut değişebilir.
    failures_ = {};
    area = GetClientArea();
    const bool restored = MeasureFrame(child, area.right, area.bottom);
    if (probe_ != Probe::kMeasuring) return;
    if (restored || ::GetTickCount64() - probe_started_ >= kProbeLimitMs) {
      StopProbe();
    } else {
      ScheduleProbe(kNudgeRetryMs);
    }
    return;
  }
  if (probe_ != Probe::kMeasuring) return;
  // Sonuç bir sonraki yoklamada, geri çağrı kuyruktan geçince sayılır.
  frame_missed_ = true;
  ScheduleProbe(kNudgeRetryMs);
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Motor GetMessage içinde beklerken yıkılmasın. Oturum sonu öncelikli.
  if (in_move_ &&
      (message == WM_CLOSE || (message == WM_ENDSESSION && wparam))) {
    if (deferred_close_.message != WM_ENDSESSION) {
      deferred_close_ = {hwnd, message, wparam, lparam};
    }
    return 0;
  }
  if (message == WM_TIMER && wparam == kNudgeTimer) {
    NudgeSurface();
    return 0;
  }
  if (message == keykey::window_message::kSurfaceNudge) {
    StartProbe();
    return 0;
  }
  if (message == WM_ENTERSIZEMOVE) {
    sizing_ = true;
    StopProbe();
  } else if (message == WM_EXITSIZEMOVE) {
    sizing_ = false;
    StartProbe();
  } else if ((message == WM_SHOWWINDOW && !wparam) ||
             message == WM_QUERYENDSESSION) {
    StopProbe();
  } else if (message == WM_WINDOWPOSCHANGED) {
    const UINT flags = reinterpret_cast<const WINDOWPOS*>(lparam)->flags;
    if (flags & SWP_HIDEWINDOW) StopProbe();
    if (flags & SWP_SHOWWINDOW) StartProbe();
  } else if (message == WM_SIZE) {
    if (wparam == SIZE_MINIMIZED) {
      minimized_ = true;
      StopProbe();
    } else if (minimized_ &&
               (wparam == SIZE_RESTORED || wparam == SIZE_MAXIMIZED)) {
      minimized_ = false;
      StartProbe();
    }
  } else if ((message == WM_ACTIVATE && LOWORD(wparam) != WA_INACTIVE) ||
             (message == WM_PARENTNOTIFY && IsButtonDown(LOWORD(wparam)))) {
    StartProbe(true);
  } else if (message == WM_DISPLAYCHANGE) {
    StartProbe();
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
  if (window_protection_ &&
      window_protection_->OnMessage(message, wparam, lparam)) {
    if (window_protection_->CanProbe()) {
      StartProbe();
    } else {
      StopProbe();
    }
  }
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
