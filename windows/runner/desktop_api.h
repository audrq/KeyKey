#ifndef RUNNER_DESKTOP_API_H_
#define RUNNER_DESKTOP_API_H_

#include <flutter/binary_messenger.h>
#include <windows.h>

#include <atomic>
#include <functional>
#include <memory>
#include <optional>
#include <string>
#include <thread>
#include <vector>

#include "focus_restorer.h"
#include "platform_api.g.h"
#include "tray_icon.h"
#include "window_geometry.h"
#include "window_messages.h"

namespace keykey {

// Kısayolla doldurma, bildirim alanı, başlangıç ve kurucu. Tasarım:
// resources/docs/masaustu-doldurma.md.
class DesktopApiImpl : public DesktopApi {
 public:
  DesktopApiImpl(HWND window, flutter::BinaryMessenger* messenger,
                 WindowGeometry* geometry);
  ~DesktopApiImpl() override;

  ErrorOr<bool> RegisterHotkey(int64_t modifiers, int64_t virtual_key) override;
  std::optional<FlutterError> UnregisterHotkey() override;
  std::optional<FlutterError> EnterQuickFill() override;
  std::optional<FlutterError> ExitQuickFill() override;
  void Type(const TypeRequest& request,
            std::function<void(ErrorOr<TypeResult> reply)> result) override;
  std::optional<FlutterError> SetTrayTexts(const std::string& open,
                                           const std::string& lock,
                                           const std::string& quit) override;
  std::optional<FlutterError> SetCloseToTray(bool enabled) override;
  std::optional<FlutterError> SetRunAtStartup(bool enabled) override;
  ErrorOr<bool> IsRunAtStartup() override;
  ErrorOr<bool> IsPackaged() override;
  std::optional<FlutterError> ShowMainWindow() override;
  ErrorOr<bool> IsWindowShown() override;
  ErrorOr<std::optional<std::vector<uint8_t>>> ProtectForUser(
      const std::vector<uint8_t>& data) override;
  ErrorOr<std::optional<std::vector<uint8_t>>> UnprotectForUser(
      const std::vector<uint8_t>& data) override;
  ErrorOr<int64_t> IdleMilliseconds() override;
  std::optional<FlutterError> LaunchInstallerAndExit(
      const std::string& path) override;
  std::optional<FlutterError> Quit() override;

  bool IsQuitting() const { return quitting_; }
  bool CanRestart() const { return !quitting_ && !type_reply_; }

  // Üst düzey pencerenin iletileri; işlenen iletinin sonucu döner.
  std::optional<LRESULT> OnMessage(UINT message, WPARAM wparam, LPARAM lparam);

 private:
  static constexpr int kHotkeyId = 0x4B4B;
  // İşçi iş parçacığından ana iş parçacığına: odak değiştirilsin, iş bitti.
  static constexpr UINT kFocusTargetMessage = window_message::kFocusTarget;
  static constexpr UINT kTypeDoneMessage = window_message::kTypeDone;

  // Yazılacak bir parça: metin ya da Tab.
  struct Piece {
    bool tab = false;
    std::wstring text;
  };

  void OnHotkey();
  void OnTrayCommand(TrayIcon::Command command);
  // "Aç": kasa kilitlenecekse önce Dart'a haber verilir, sonra pencere öne
  // gelir.
  void ShowMain();
  // Süreci gerçekten bitirir: X'in gizlemesi atlanır.
  void QuitNow();
  void RestoreWindow();
  bool FocusTarget();
  void RunTyping();
  bool TargetIsForeground() const;
  void FinishTyping(TypeResult result);
  void ClearPieces();

  HWND window_;
  DesktopEventsApi events_;
  WindowGeometry* geometry_;
  bool hotkey_registered_ = false;
  std::unique_ptr<TrayIcon> tray_;
  bool close_to_tray_ = false;
  bool quitting_ = false;
  bool quick_fill_ = false;
  // Kısayola basıldığında öndeki pencere; yazana kadar tutulur.
  HWND target_window_ = nullptr;
  DWORD target_process_ = 0;
  // Hedefte o an odaklı öğe; yazmadan önce odak ona geri verilir.
  FocusRestorer focus_;

  // Kip öncesi pencere durumu.
  WINDOWPLACEMENT placement_{sizeof(WINDOWPLACEMENT)};
  bool was_visible_ = true;
  // Pencere simge durumunda: geri açılınca OnShowRequested (kilitliyse
  // Hello sorulur).
  bool minimized_ = false;

  // Süren yazma işi; aynı anda tek iş.
  std::function<void(ErrorOr<TypeResult>)> type_reply_;
  std::vector<Piece> pieces_;
  DWORD char_delay_ms_ = 0;
  std::thread worker_;
  HANDLE focus_done_ = nullptr;
  std::atomic<bool> focus_ok_{false};
  // Esc ya da kilit (ExitQuickFill): işçi bir sonraki karakterden önce durur.
  std::atomic<bool> cancel_typing_{false};
};

}  // namespace keykey

#endif  // RUNNER_DESKTOP_API_H_
