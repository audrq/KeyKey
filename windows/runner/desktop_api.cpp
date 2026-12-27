#include "desktop_api.h"

#include <appmodel.h>
#include <dpapi.h>

#include <algorithm>
#include <any>
#include <cwctype>

#include "single_instance.h"
#include "utf8.h"

namespace keykey {

namespace {

void Ignore() {}
void IgnoreError(const FlutterError&) {}

// Hedef olamayacak pencereler: masaüstü ve görev çubuğu.
bool IsShellWindow(HWND window) {
  if (window == nullptr || window == ::GetShellWindow()) return true;
  wchar_t name[64] = {};
  ::GetClassNameW(window, name, 64);
  const std::wstring cls(name);
  return cls == L"Progman" || cls == L"WorkerW" || cls == L"Shell_TrayWnd" ||
         cls == L"Shell_SecondaryTrayWnd";
}

std::wstring ProcessFileName(DWORD process_id) {
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  if (process == nullptr) return std::wstring();
  wchar_t path[MAX_PATH * 2] = {};
  DWORD size = MAX_PATH * 2;
  std::wstring name;
  if (::QueryFullProcessImageNameW(process, 0, path, &size)) {
    std::wstring full(path, size);
    const size_t slash = full.find_last_of(L"\\/");
    name = slash == std::wstring::npos ? full : full.substr(slash + 1);
    std::transform(name.begin(), name.end(), name.begin(),
                   [](wchar_t c) { return std::towlower(c); });
  }
  ::CloseHandle(process);
  return name;
}

// Sürecin bütünlük düzeyi (SECURITY_MANDATORY_*_RID); okunamazsa 0.
DWORD IntegrityLevel(HANDLE process) {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(process, TOKEN_QUERY, &token)) return 0;
  DWORD size = 0;
  ::GetTokenInformation(token, TokenIntegrityLevel, nullptr, 0, &size);
  std::vector<BYTE> buffer(size);
  DWORD level = 0;
  if (size > 0 && ::GetTokenInformation(token, TokenIntegrityLevel,
                                        buffer.data(), size, &size)) {
    auto* label = reinterpret_cast<TOKEN_MANDATORY_LABEL*>(buffer.data());
    const DWORD count = *::GetSidSubAuthorityCount(label->Label.Sid);
    level = *::GetSidSubAuthority(label->Label.Sid, count - 1);
  }
  ::CloseHandle(token);
  return level;
}

// Hedef KeyKey'den yüksek bütünlükte (yönetici) çalışıyor mu. Windows
// bu durumda SendInput'u sessizce düşürür ve dönüş değeri bunu göstermez.
bool IsMoreTrusted(DWORD process_id) {
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  // Açılamayan süreç korunan bir süreçtir; yazılmaz.
  if (process == nullptr) return true;
  const DWORD target = IntegrityLevel(process);
  ::CloseHandle(process);
  return target > IntegrityLevel(::GetCurrentProcess());
}

bool ModifiersHeld() {
  for (int key : {VK_CONTROL, VK_SHIFT, VK_MENU, VK_LWIN, VK_RWIN}) {
    if (::GetAsyncKeyState(key) & 0x8000) return true;
  }
  return false;
}

std::optional<QuickFillStep> StepOf(const flutter::EncodableValue& value) {
  if (const auto* custom = std::get_if<flutter::CustomEncodableValue>(&value)) {
    const std::any& any = *custom;
    if (const auto* step = std::any_cast<QuickFillStep>(&any)) return *step;
  }
  if (const auto* index = std::get_if<int32_t>(&value)) {
    return static_cast<QuickFillStep>(*index);
  }
  return std::nullopt;
}

void ZeroWide(std::wstring& text) {
  if (!text.empty()) {
    ::SecureZeroMemory(text.data(), text.size() * sizeof(wchar_t));
  }
  text.clear();
}

}  // namespace

DesktopApiImpl::DesktopApiImpl(HWND window,
                               flutter::BinaryMessenger* messenger,
                               WindowGeometry* geometry)
    : window_(window), events_(messenger), geometry_(geometry) {
  focus_done_ = ::CreateEventW(nullptr, FALSE, FALSE, nullptr);
}

DesktopApiImpl::~DesktopApiImpl() {
  if (hotkey_registered_) ::UnregisterHotKey(window_, kHotkeyId);
  if (worker_.joinable()) {
    focus_ok_ = false;
    ::SetEvent(focus_done_);
    worker_.join();
  }
  ClearPieces();
  if (focus_done_) ::CloseHandle(focus_done_);
}

ErrorOr<bool> DesktopApiImpl::RegisterHotkey(int64_t modifiers,
                                             int64_t virtual_key) {
  if (hotkey_registered_) {
    ::UnregisterHotKey(window_, kHotkeyId);
    hotkey_registered_ = false;
  }
  hotkey_registered_ =
      ::RegisterHotKey(window_, kHotkeyId,
                       static_cast<UINT>(modifiers) | MOD_NOREPEAT,
                       static_cast<UINT>(virtual_key)) != FALSE;
  return hotkey_registered_;
}

std::optional<FlutterError> DesktopApiImpl::UnregisterHotkey() {
  if (hotkey_registered_) ::UnregisterHotKey(window_, kHotkeyId);
  hotkey_registered_ = false;
  return std::nullopt;
}

std::optional<FlutterError> DesktopApiImpl::EnterQuickFill() {
  if (quick_fill_) return std::nullopt;
  placement_.length = sizeof(WINDOWPLACEMENT);
  ::GetWindowPlacement(window_, &placement_);
  was_visible_ = ::IsWindowVisible(window_) != FALSE;
  quick_fill_ = true;
  if (geometry_) geometry_->SetSuspended(true);

  // İmlecin bulunduğu ekranın ortası; en küçük pencere boyutuna uyar.
  POINT cursor{};
  ::GetCursorPos(&cursor);
  MONITORINFO monitor{sizeof(MONITORINFO)};
  ::GetMonitorInfoW(::MonitorFromPoint(cursor, MONITOR_DEFAULTTONEAREST),
                    &monitor);
  const UINT dpi = ::GetDpiForWindow(window_);
  RECT frame{0, 0, ::MulDiv(460, dpi, 96), ::MulDiv(600, dpi, 96)};
  ::AdjustWindowRectExForDpi(
      &frame, static_cast<DWORD>(::GetWindowLongW(window_, GWL_STYLE)), FALSE,
      static_cast<DWORD>(::GetWindowLongW(window_, GWL_EXSTYLE)), dpi);
  const int width = frame.right - frame.left;
  const int height = frame.bottom - frame.top;
  const RECT& work = monitor.rcWork;
  const int x = work.left + (work.right - work.left - width) / 2;
  const int y = work.top + (work.bottom - work.top - height) / 2;
  if (::IsIconic(window_) || ::IsZoomed(window_)) {
    ::ShowWindow(window_, SW_RESTORE);
  }
  ::SetWindowPos(window_, HWND_TOPMOST, x, y, width, height, SWP_SHOWWINDOW);
  ::SetForegroundWindow(window_);
  return std::nullopt;
}

std::optional<FlutterError> DesktopApiImpl::ExitQuickFill() {
  // Süren yazma kesilir; yazma yoksa hedef unutulur (sonra gelen bir Type
  // eski hedefe yazmasın).
  if (type_reply_) {
    cancel_typing_ = true;
  } else {
    target_window_ = nullptr;
    target_process_ = 0;
    focus_.Clear();
  }
  RestoreWindow();
  return std::nullopt;
}

void DesktopApiImpl::RestoreWindow() {
  if (!quick_fill_) return;
  quick_fill_ = false;
  ::SetWindowPos(window_, HWND_NOTOPMOST, 0, 0, 0, 0,
                 SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
  WINDOWPLACEMENT placement = placement_;
  if (!was_visible_) {
    placement.showCmd = SW_HIDE;
  } else if (placement.showCmd == SW_SHOWMINIMIZED) {
    placement.showCmd = SW_SHOWMINNOACTIVE;
  }
  ::SetWindowPlacement(window_, &placement);
  if (geometry_) geometry_->SetSuspended(false);
  // Simge durumuna dönüş WM_SIZE'da bildirilir.
  if (!was_visible_) events_.OnWindowHidden(Ignore, IgnoreError);
}

void DesktopApiImpl::Type(
    const TypeRequest& request,
    std::function<void(ErrorOr<TypeResult> reply)> result) {
  if (type_reply_ || target_window_ == nullptr) {
    result(TypeResult::kBlocked);
    return;
  }
  if (IsMoreTrusted(target_process_)) {
    result(TypeResult::kElevated);
    return;
  }
  for (const auto& value : request.steps()) {
    const auto step = StepOf(value);
    if (!step) continue;
    switch (*step) {
      case QuickFillStep::kTab:
        pieces_.push_back({true, std::wstring()});
        break;
      case QuickFillStep::kUsername:
        pieces_.push_back({false, Utf8ToWide(request.username())});
        break;
      case QuickFillStep::kPassword:
        pieces_.push_back({false, Utf8ToWide(request.password())});
        break;
      case QuickFillStep::kText:
        pieces_.push_back({false, Utf8ToWide(request.text())});
        break;
    }
  }
  char_delay_ms_ = static_cast<DWORD>(
      std::clamp<int64_t>(request.char_delay_millis(), 0, 200));
  type_reply_ = std::move(result);
  cancel_typing_ = false;
  if (worker_.joinable()) worker_.join();
  worker_ = std::thread([this] { RunTyping(); });
}

bool DesktopApiImpl::TargetIsForeground() const {
  HWND foreground = ::GetForegroundWindow();
  if (foreground != target_window_) return false;
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(foreground, &process_id);
  return process_id == target_process_;
}

// Ana iş parçacığında: KeyKey çekilir, hedef öne gelir.
bool DesktopApiImpl::FocusTarget() {
  RestoreWindow();
  if (!::IsWindow(target_window_)) return false;
  if (!::SetForegroundWindow(target_window_)) {
    const DWORD self = ::GetCurrentThreadId();
    const DWORD other = ::GetWindowThreadProcessId(target_window_, nullptr);
    ::AttachThreadInput(self, other, TRUE);
    ::SetForegroundWindow(target_window_);
    ::AttachThreadInput(self, other, FALSE);
  }
  return true;
}

// İşçi iş parçacığı. Sıra tasarımdaki gibi: önce tuşların bırakılması
// (odak değişmeden: tek başına bırakılan Alt hedefin menüsünü açardı),
// sonra odak, sonra karakter karakter yazma.
void DesktopApiImpl::RunTyping() {
  TypeResult result = TypeResult::kOk;
  const ULONGLONG deadline = ::GetTickCount64() + 2000;
  while (ModifiersHeld() && ::GetTickCount64() < deadline) ::Sleep(10);
  if (cancel_typing_) {
    result = TypeResult::kWindowChanged;
  } else if (ModifiersHeld()) {
    result = TypeResult::kKeysHeld;
  } else {
    ::PostMessageW(window_, kFocusTargetMessage, 0, 0);
    ::WaitForSingleObject(focus_done_, 2000);
    if (!focus_ok_) {
      result = TypeResult::kWindowChanged;
    } else {
      const ULONGLONG focus_deadline = ::GetTickCount64() + 300;
      while (!TargetIsForeground() && ::GetTickCount64() < focus_deadline) {
        ::Sleep(10);
      }
      // Pencere odağı gidince kutuyu bırakan uygulamalar (Discord, Steam)
      // için.
      if (!cancel_typing_ && TargetIsForeground()) {
        focus_.Restore(target_window_);
      }
    }
  }
  if (result == TypeResult::kOk) {
    for (const auto& piece : pieces_) {
      std::vector<INPUT> inputs;
      if (piece.tab) {
        INPUT down{};
        down.type = INPUT_KEYBOARD;
        down.ki.wVk = VK_TAB;
        INPUT up = down;
        up.ki.dwFlags = KEYEVENTF_KEYUP;
        inputs = {down, up};
      } else {
        for (wchar_t unit : piece.text) {
          INPUT down{};
          down.type = INPUT_KEYBOARD;
          down.ki.wScan = unit;
          down.ki.dwFlags = KEYEVENTF_UNICODE;
          INPUT up = down;
          up.ki.dwFlags = KEYEVENTF_UNICODE | KEYEVENTF_KEYUP;
          inputs.push_back(down);
          inputs.push_back(up);
        }
      }
      // Her karakter (iniş ve çıkış) ayrı gönderilir; arada ön pencere
      // denetlenir.
      for (size_t i = 0; i < inputs.size(); i += 2) {
        if (cancel_typing_ || !TargetIsForeground()) {
          result = TypeResult::kWindowChanged;
          break;
        }
        if (::SendInput(2, &inputs[i], sizeof(INPUT)) != 2) {
          result = TypeResult::kBlocked;
          break;
        }
        if (char_delay_ms_ > 0) ::Sleep(char_delay_ms_);
      }
      ::SecureZeroMemory(inputs.data(), inputs.size() * sizeof(INPUT));
      if (result != TypeResult::kOk) break;
    }
  }
  ::PostMessageW(window_, kTypeDoneMessage, static_cast<WPARAM>(result), 0);
}

void DesktopApiImpl::FinishTyping(TypeResult result) {
  if (worker_.joinable()) worker_.join();
  ClearPieces();
  focus_.Clear();
  target_window_ = nullptr;
  target_process_ = 0;
  auto reply = std::move(type_reply_);
  type_reply_ = nullptr;
  if (reply) reply(result);
}

void DesktopApiImpl::ClearPieces() {
  for (auto& piece : pieces_) ZeroWide(piece.text);
  pieces_.clear();
}

std::optional<FlutterError> DesktopApiImpl::SetTrayTexts(
    const std::string& open, const std::string& lock, const std::string& quit) {
  if (!tray_) tray_ = std::make_unique<TrayIcon>(window_);
  tray_->SetTexts(Utf8ToWide(open), Utf8ToWide(lock), Utf8ToWide(quit));
  return std::nullopt;
}

std::optional<FlutterError> DesktopApiImpl::SetCloseToTray(bool enabled) {
  close_to_tray_ = enabled;
  return std::nullopt;
}

namespace {

constexpr wchar_t kRunKey[] =
    LR"(Software\Microsoft\Windows\CurrentVersion\Run)";
constexpr wchar_t kRunValue[] = L"KeyKey";

bool Packaged() {
  UINT32 length = 0;
  return ::GetCurrentPackageFullName(&length, nullptr) !=
         APPMODEL_ERROR_NO_PACKAGE;
}

}  // namespace

std::optional<FlutterError> DesktopApiImpl::SetRunAtStartup(bool enabled) {
  // Paketli uygulama Run anahtarını kullanamaz (tasarım belgesi).
  if (Packaged()) return std::nullopt;
  if (!enabled) {
    const LSTATUS status =
        ::RegDeleteKeyValueW(HKEY_CURRENT_USER, kRunKey, kRunValue);
    if (status != ERROR_SUCCESS && status != ERROR_FILE_NOT_FOUND) {
      return FlutterError("registry", "Run değeri silinemedi");
    }
    return std::nullopt;
  }
  wchar_t path[MAX_PATH * 2] = {};
  const DWORD length = ::GetModuleFileNameW(nullptr, path, MAX_PATH * 2);
  if (length == 0 || length >= MAX_PATH * 2) {
    return FlutterError("registry", "Uygulama yolu okunamadı");
  }
  const std::wstring command =
      L"\"" + std::wstring(path, length) + L"\" --background";
  const LSTATUS status = ::RegSetKeyValueW(
      HKEY_CURRENT_USER, kRunKey, kRunValue, REG_SZ, command.c_str(),
      static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  if (status != ERROR_SUCCESS) {
    return FlutterError("registry", "Run değeri yazılamadı");
  }
  return std::nullopt;
}

ErrorOr<bool> DesktopApiImpl::IsRunAtStartup() {
  if (Packaged()) return false;
  return ::RegGetValueW(HKEY_CURRENT_USER, kRunKey, kRunValue, RRF_RT_REG_SZ,
                        nullptr, nullptr, nullptr) == ERROR_SUCCESS;
}

ErrorOr<bool> DesktopApiImpl::IsPackaged() { return Packaged(); }

std::optional<FlutterError> DesktopApiImpl::ShowMainWindow() {
  ShowMain();
  return std::nullopt;
}

ErrorOr<bool> DesktopApiImpl::IsWindowShown() {
  return ::IsWindowVisible(window_) && !::IsIconic(window_);
}

namespace {

// Site listesine özgü ek anahtar: başka bir programın DPAPI verisiyle
// karışmaz.
constexpr char kSiteIndexEntropy[] = "KeyKey kilitli oneriler v1";

std::optional<std::vector<uint8_t>> RunDpapi(const std::vector<uint8_t>& data,
                                             bool protect) {
  DATA_BLOB input{static_cast<DWORD>(data.size()),
                  const_cast<BYTE*>(data.data())};
  DATA_BLOB entropy{static_cast<DWORD>(sizeof(kSiteIndexEntropy) - 1),
                    reinterpret_cast<BYTE*>(
                        const_cast<char*>(kSiteIndexEntropy))};
  DATA_BLOB output{};
  const BOOL ok =
      protect ? ::CryptProtectData(&input, L"KeyKey", &entropy, nullptr,
                                   nullptr, CRYPTPROTECT_UI_FORBIDDEN, &output)
              : ::CryptUnprotectData(&input, nullptr, &entropy, nullptr,
                                     nullptr, CRYPTPROTECT_UI_FORBIDDEN,
                                     &output);
  if (!ok) return std::nullopt;
  std::vector<uint8_t> result(output.pbData, output.pbData + output.cbData);
  ::SecureZeroMemory(output.pbData, output.cbData);
  ::LocalFree(output.pbData);
  return result;
}

}  // namespace

ErrorOr<std::optional<std::vector<uint8_t>>> DesktopApiImpl::ProtectForUser(
    const std::vector<uint8_t>& data) {
  return RunDpapi(data, true);
}

ErrorOr<std::optional<std::vector<uint8_t>>> DesktopApiImpl::UnprotectForUser(
    const std::vector<uint8_t>& data) {
  return RunDpapi(data, false);
}

ErrorOr<int64_t> DesktopApiImpl::IdleMilliseconds() {
  LASTINPUTINFO info{};
  info.cbSize = sizeof(info);
  if (!::GetLastInputInfo(&info)) return int64_t{0};
  // İkisi de 32 bitlik sayaç; işaretsiz çıkarma 49 günlük taşmada da doğru.
  return static_cast<int64_t>(static_cast<DWORD>(::GetTickCount() - info.dwTime));
}

namespace {

std::wstring LowerLongPath(const std::wstring& path) {
  wchar_t full[MAX_PATH * 2] = {};
  DWORD length = ::GetFullPathNameW(path.c_str(), MAX_PATH * 2, full, nullptr);
  if (length == 0 || length >= MAX_PATH * 2) return std::wstring();
  wchar_t long_path[MAX_PATH * 2] = {};
  // %TEMP% kısa adla (AAUDR~1) gelebilir; karşılaştırma uzun adla.
  length = ::GetLongPathNameW(full, long_path, MAX_PATH * 2);
  std::wstring result = length == 0 || length >= MAX_PATH * 2
                            ? std::wstring(full)
                            : std::wstring(long_path, length);
  std::transform(result.begin(), result.end(), result.begin(),
                 [](wchar_t c) { return std::towlower(c); });
  return result;
}

bool EndsWith(const std::wstring& text, const std::wstring& suffix) {
  return text.size() >= suffix.size() &&
         text.compare(text.size() - suffix.size(), suffix.size(), suffix) == 0;
}

}  // namespace

std::optional<FlutterError> DesktopApiImpl::LaunchInstallerAndExit(
    const std::string& path) {
  if (Packaged()) return FlutterError("packaged");
  // Yalnızca Dart'ın indirip doğruladığı yerdeki kurucu:
  // %TEMP%\keykey-guncelleme<rastgele>\KeyKey-<sürüm>-windows-x64-kurulum.exe
  const std::wstring file = LowerLongPath(Utf8ToWide(path));
  wchar_t temp[MAX_PATH + 1] = {};
  const DWORD temp_length = ::GetTempPathW(MAX_PATH + 1, temp);
  const std::wstring root =
      temp_length == 0 ? std::wstring()
                       : LowerLongPath(std::wstring(temp, temp_length));
  const std::wstring prefix =
      (EndsWith(root, L"\\") ? root : root + L"\\") + L"keykey-guncelleme";
  const size_t slash = file.find_last_of(L'\\');
  if (root.empty() || file.empty() || file.rfind(prefix, 0) != 0 ||
      slash == std::wstring::npos || slash < prefix.size() ||
      file.find(L'\\', prefix.size()) != slash ||
      !EndsWith(file, L"-windows-x64-kurulum.exe") ||
      ::GetFileAttributesW(file.c_str()) == INVALID_FILE_ATTRIBUTES) {
    return FlutterError("path", "Kurucu beklenen yerde değil");
  }

  std::wstring command = L"\"" + file +
                         L"\" /SILENT /SUPPRESSMSGBOXES /NORESTART /relaunch";
  STARTUPINFOW startup{sizeof(startup)};
  PROCESS_INFORMATION process{};
  ReleaseSingleInstance();
  if (!::CreateProcessW(nullptr, command.data(), nullptr, nullptr, FALSE, 0,
                        nullptr, nullptr, &startup, &process)) {
    ReacquireSingleInstance();
    return FlutterError("launch", "Kurucu başlatılamadı");
  }
  ::CloseHandle(process.hThread);
  ::CloseHandle(process.hProcess);
  QuitNow();
  return std::nullopt;
}

std::optional<FlutterError> DesktopApiImpl::Quit() {
  QuitNow();
  return std::nullopt;
}

void DesktopApiImpl::QuitNow() {
  quitting_ = true;
  // Kanal yanıtı içinden motoru yıkmamak için kapanış iletiyle sıraya
  // girer; WM_CLOSE bu kez gizlemez.
  ::PostMessageW(window_, WM_CLOSE, 0, 0);
}

void DesktopApiImpl::ShowMain() {
  if (quick_fill_) {
    ::SetForegroundWindow(window_);
    return;
  }
  events_.OnShowRequested(Ignore, IgnoreError);
  // Zaten ekrandaki pencerede gösterme iletisi oluşmaz; donmuşsa "Aç" da
  // çözsün.
  if (::IsWindowVisible(window_) && !::IsIconic(window_)) {
    ::PostMessageW(window_, window_message::kSurfaceNudge, 0, 0);
  }
  ::ShowWindow(window_, ::IsIconic(window_) ? SW_RESTORE : SW_SHOW);
  ::SetForegroundWindow(window_);
}

void DesktopApiImpl::OnTrayCommand(TrayIcon::Command command) {
  switch (command) {
    case TrayIcon::Command::kOpen:
      ShowMain();
      break;
    case TrayIcon::Command::kLock:
      events_.OnLockRequested(Ignore, IgnoreError);
      break;
    case TrayIcon::Command::kQuit:
      QuitNow();
      break;
  }
}

std::optional<LRESULT> DesktopApiImpl::OnMessage(UINT message, WPARAM wparam,
                                                 LPARAM lparam) {
  if (tray_) {
    if (auto handled = tray_->OnMessage(message, wparam, lparam)) {
      if (*handled) OnTrayCommand(**handled);
      return 0;
    }
  }
  switch (message) {
    case window_message::kShowRequest:
      // Devir sırasında elle açılan kopya eski süreçte Hello başlatmasın.
      if (!quitting_) ShowMain();
      return 0;
    case WM_CLOSE:
      // Kullanıcının X'i ya da Alt+F4: ayar açıksa ve simge gerçekten
      // eklendiyse pencere gizlenir. Kip açıkken X kipi kapatır.
      if (quitting_ || !close_to_tray_ || !tray_ || !tray_->Ensure()) break;
      if (quick_fill_) {
        events_.OnQuickFillFocusLost(Ignore, IgnoreError);
        return 0;
      }
      ::ShowWindow(window_, SW_HIDE);
      // Flutter'ın motoru SW_HIDE'ı `hidden` olarak bildirmez; arka plan
      // kilidi bu olaya bağlıdır.
      events_.OnWindowHidden(Ignore, IgnoreError);
      return 0;
    case WM_SIZE:
      // Küçültme: motor bunu bildirir, ama gizlemeyle aynı yoldan da
      // bildirilir ki kilit motorun pencere sayımına bağlı kalmasın.
      if (wparam == SIZE_MINIMIZED) {
        minimized_ = true;
        events_.OnWindowHidden(Ignore, IgnoreError);
      } else if (minimized_ &&
                 (wparam == SIZE_RESTORED || wparam == SIZE_MAXIMIZED)) {
        // Simge durumundan geri açıldı: kullanıcı KeyKey'i kullanmak
        // istiyor, kilitliyse Hello sorulur. Kısayol kipinin kendi geri
        // açması sayılmaz (kip kendi isteğini açar).
        minimized_ = false;
        if (!quick_fill_) events_.OnShowRequested(Ignore, IgnoreError);
      }
      break;
    case WM_QUERYENDSESSION:
      // Oturum kapanıyor, bilgisayar kapanıyor ya da kurucu (Restart
      // Manager) kapatmak istiyor: bekletilmez.
      quitting_ = true;
      break;
    case WM_ENDSESSION:
      if (wparam) {
        quitting_ = true;
        ::DestroyWindow(window_);
        return 0;
      }
      quitting_ = false;
      break;
    case WM_HOTKEY:
      if (wparam != kHotkeyId) break;
      if (!quitting_) OnHotkey();
      return 0;
    case kFocusTargetMessage:
      focus_ok_ = FocusTarget();
      ::SetEvent(focus_done_);
      return 0;
    case kTypeDoneMessage:
      FinishTyping(static_cast<TypeResult>(wparam));
      return 0;
    case WM_ACTIVATE:
      // Kip açıkken odak başka bir programa geçtiyse kip kapanır. KeyKey'in
      // kendi pencereleri ve Windows Hello penceresi kipi kapatmaz.
      if (quick_fill_ && !type_reply_ && LOWORD(wparam) == WA_INACTIVE) {
        HWND next = reinterpret_cast<HWND>(lparam);
        DWORD process_id = 0;
        if (next) ::GetWindowThreadProcessId(next, &process_id);
        wchar_t name[64] = {};
        if (next) ::GetClassNameW(next, name, 64);
        const bool ours = process_id == ::GetCurrentProcessId();
        const bool hello =
            std::wstring(name) == L"Credential Dialog Xaml Host";
        if (next != nullptr && !ours && !hello) {
          events_.OnQuickFillFocusLost(Ignore, IgnoreError);
        }
      }
      break;
  }
  return std::nullopt;
}

void DesktopApiImpl::OnHotkey() {
  // Kip açıksa hedef değişmez; KeyKey yalnızca öne gelir.
  if (quick_fill_) {
    ::SetForegroundWindow(window_);
    return;
  }
  // Yazma sürerken hedef değişmez (işçi onu okuyor); kısayol yok sayılır.
  if (type_reply_) return;
  HWND foreground = ::GetForegroundWindow();
  if (foreground == nullptr || IsShellWindow(foreground)) return;
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(foreground, &process_id);
  if (foreground == window_ || process_id == ::GetCurrentProcessId()) return;
  wchar_t title[512] = {};
  ::GetWindowTextW(foreground, title, 512);
  target_window_ = foreground;
  target_process_ = process_id;
  // KeyKey öne gelmeden: o an odaklı öğe (pencere değişince kaybolabilir).
  const FocusRestorer::Capture focus = focus_.CaptureFocus(foreground, process_id);
  QuickFillField field = QuickFillField::kUnknown;
  switch (focus.field) {
    case FocusRestorer::Field::kPassword:
      field = QuickFillField::kPassword;
      break;
    case FocusRestorer::Field::kUsernameOnly:
      field = QuickFillField::kUsernameOnly;
      break;
    case FocusRestorer::Field::kUsernameAndPassword:
      field = QuickFillField::kUsernameAndPassword;
      break;
    case FocusRestorer::Field::kUnknown:
      break;
  }
  events_.OnHotkey(QuickFillTargetInfo(WideToUtf8(ProcessFileName(process_id)),
                                       WideToUtf8(title), focus.known, field),
                   Ignore, IgnoreError);
}

}  // namespace keykey
