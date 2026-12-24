#include "tray_icon.h"

#include <shellapi.h>

#include "resource.h"

namespace keykey {

namespace {

constexpr UINT kMenuOpen = 1;
constexpr UINT kMenuLock = 2;
constexpr UINT kMenuQuit = 3;

}  // namespace

TrayIcon::TrayIcon(HWND window)
    : window_(window),
      taskbar_created_(::RegisterWindowMessageW(L"TaskbarCreated")) {}

TrayIcon::~TrayIcon() {
  ::KillTimer(window_, kRetryTimer);
  if (!added_) return;
  NOTIFYICONDATAW data{sizeof(data)};
  data.hWnd = window_;
  data.uID = kIconId;
  ::Shell_NotifyIconW(NIM_DELETE, &data);
}

void TrayIcon::SetTexts(std::wstring open, std::wstring lock,
                        std::wstring quit) {
  open_ = std::move(open);
  lock_ = std::move(lock);
  quit_ = std::move(quit);
  if (!added_) Add();
}

bool TrayIcon::Ensure() {
  if (!added_ && !open_.empty()) Add();
  return added_;
}

void TrayIcon::Add() {
  NOTIFYICONDATAW data{sizeof(data)};
  data.hWnd = window_;
  data.uID = kIconId;
  data.uFlags = NIF_ICON | NIF_MESSAGE | NIF_TIP;
  data.uCallbackMessage = kCallbackMessage;
  data.hIcon = static_cast<HICON>(::LoadImageW(
      ::GetModuleHandleW(nullptr), MAKEINTRESOURCEW(IDI_APP_ICON), IMAGE_ICON,
      ::GetSystemMetrics(SM_CXSMICON), ::GetSystemMetrics(SM_CYSMICON),
      LR_DEFAULTCOLOR));
  wcscpy_s(data.szTip, L"KeyKey");
  // Ekleme reddedilse de simge durabilir (yinelenen TaskbarCreated ya da
  // zaman aşımına uğrayan ekleme): güncelleme başarılıysa vardır.
  added_ = ::Shell_NotifyIconW(NIM_ADD, &data) != FALSE ||
           ::Shell_NotifyIconW(NIM_MODIFY, &data) != FALSE;
  if (data.hIcon) ::DestroyIcon(data.hIcon);
  if (added_ || retries_ >= kRetries) {
    ::KillTimer(window_, kRetryTimer);
  } else {
    ::SetTimer(window_, kRetryTimer, kRetryMs, nullptr);
  }
}

std::optional<TrayIcon::Command> TrayIcon::ShowMenu() {
  HMENU menu = ::CreatePopupMenu();
  if (menu == nullptr) return std::nullopt;
  ::AppendMenuW(menu, MF_STRING, kMenuOpen, open_.c_str());
  ::AppendMenuW(menu, MF_STRING, kMenuLock, lock_.c_str());
  ::AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
  ::AppendMenuW(menu, MF_STRING, kMenuQuit, quit_.c_str());
  ::SetMenuDefaultItem(menu, kMenuOpen, FALSE);
  POINT cursor;
  ::GetCursorPos(&cursor);
  // Menü dışına tıklanınca kapanması için pencere önde olmalı.
  ::SetForegroundWindow(window_);
  const UINT chosen = static_cast<UINT>(::TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON, cursor.x, cursor.y,
      0, window_, nullptr));
  ::PostMessageW(window_, WM_NULL, 0, 0);
  ::DestroyMenu(menu);
  switch (chosen) {
    case kMenuOpen:
      return Command::kOpen;
    case kMenuLock:
      return Command::kLock;
    case kMenuQuit:
      return Command::kQuit;
  }
  return std::nullopt;
}

std::optional<std::optional<TrayIcon::Command>> TrayIcon::OnMessage(
    UINT message, WPARAM wparam, LPARAM lparam) {
  if (message == taskbar_created_ && taskbar_created_ != 0) {
    retries_ = 0;
    if (!open_.empty()) Add();
    return std::optional<Command>();
  }
  if (message == WM_TIMER && wparam == kRetryTimer) {
    retries_++;
    Add();
    return std::optional<Command>();
  }
  if (message != kCallbackMessage) return std::nullopt;
  switch (LOWORD(lparam)) {
    case WM_LBUTTONDBLCLK:
      return std::optional<Command>(Command::kOpen);
    case WM_RBUTTONUP:
    case WM_CONTEXTMENU:
      return ShowMenu();
  }
  return std::optional<Command>();
}

}  // namespace keykey
