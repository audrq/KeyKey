#ifndef RUNNER_TRAY_ICON_H_
#define RUNNER_TRAY_ICON_H_

#include <windows.h>

#include <optional>
#include <string>

#include "window_messages.h"

namespace keykey {

// Bildirim alanındaki KeyKey simgesi: sağ tık menüsü "Aç", "Kilitle",
// "Çık"; sol çift tık "Aç". Explorer yeniden başlarsa (TaskbarCreated)
// simge yeniden eklenir. Tasarım: resources/docs/masaustu-doldurma.md,
// "Bildirim alanı ve başlangıç".
class TrayIcon {
 public:
  enum class Command { kOpen, kLock, kQuit };

  explicit TrayIcon(HWND window);
  ~TrayIcon();

  // Menü metinleri Dart'tan gelir (uygulamanın dili); ilk çağrıda simge
  // eklenir.
  void SetTexts(std::wstring open, std::wstring lock, std::wstring quit);

  // Simge bildirim alanında mı; değilse bir kez daha eklemeyi dener.
  // Simgesi olmayan pencere gizlenmez.
  bool Ensure();

  // Simgeye ait iletiler; seçilen komut ya da işlenip komutsuz kalan ileti
  // için kNone döner. Simgeyle ilgisiz iletide nullopt.
  std::optional<std::optional<Command>> OnMessage(UINT message, WPARAM wparam,
                                                  LPARAM lparam);

 private:
  static constexpr UINT kCallbackMessage = window_message::kTrayCallback;
  static constexpr UINT kIconId = 1;
  // Ekleme başarısızsa (oturum açılırken Explorer hazır değil) yeniden
  // deneme.
  static constexpr UINT_PTR kRetryTimer = 0x4B4F;
  static constexpr UINT kRetryMs = 3000;
  static constexpr int kRetries = 10;

  void Add();
  std::optional<Command> ShowMenu();

  HWND window_;
  UINT taskbar_created_;
  bool added_ = false;
  int retries_ = 0;
  std::wstring open_;
  std::wstring lock_;
  std::wstring quit_;
};

}  // namespace keykey

#endif  // RUNNER_TRAY_ICON_H_
