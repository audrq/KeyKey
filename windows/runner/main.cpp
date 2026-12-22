#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <shellapi.h>
#include <windows.h>

#include <string>

#include "browser_pipe_name.h"
#include "desktop_api.h"
#include "flutter_window.h"
#include "single_instance.h"
#include "utils.h"

namespace {

constexpr wchar_t kMutexName[] = LR"(Local\KeyKey-io.github.aaudraa.keykey)";
HANDLE g_instance_mutex = nullptr;

// Tek örnek: KeyKey ikinci kez açılırsa açık olan pencere (bildirim
// alanında gizli olsa da) "Aç"ılır ve yeni süreç kapanır; aynı veritabanını
// iki süreç açmaz. Mutex süreç bitene kadar tutulur. Windows açılırken
// (--background) ikinci örnek bir şey göstermez.
bool FocusRunningInstance(bool background) {
  g_instance_mutex = ::CreateMutexW(nullptr, TRUE, kMutexName);
  if (::GetLastError() != ERROR_ALREADY_EXISTS) return false;
  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"KeyKey");
  if (existing != nullptr && !background) {
    // Öne gelme hakkı bu süreçte; var olan sürece devredilir.
    DWORD process_id = 0;
    ::GetWindowThreadProcessId(existing, &process_id);
    ::AllowSetForegroundWindow(process_id);
    ::PostMessageW(existing, keykey::DesktopApiImpl::kShowRequestMessage, 0,
                   0);
  }
  return true;
}

bool HasBackgroundFlag() {
  int argc = 0;
  wchar_t** argv = ::CommandLineToArgvW(::GetCommandLineW(), &argc);
  if (argv == nullptr) return false;
  bool found = false;
  for (int i = 1; i < argc; i++) {
    if (std::wstring(argv[i]) == L"--background") found = true;
  }
  ::LocalFree(argv);
  return found;
}

}  // namespace

namespace keykey {

void ReleaseSingleInstance() {
  if (g_instance_mutex == nullptr) return;
  ::ReleaseMutex(g_instance_mutex);
  ::CloseHandle(g_instance_mutex);
  g_instance_mutex = nullptr;
}

void ReacquireSingleInstance() {
  if (g_instance_mutex == nullptr) {
    g_instance_mutex = ::CreateMutexW(nullptr, TRUE, kMutexName);
  }
}

}  // namespace keykey

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  const bool background = HasBackgroundFlag();
  if (!keykey::TestInstanceAllowed() && FocusRunningInstance(background)) {
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  // --background: Windows açılırken başlar, pencere gösterilmez.
  FlutterWindow window(project, background);
  Win32Window::Point origin(10, 10);
  Win32Window::Size size(1100, 760);
  if (!window.Create(L"KeyKey", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
