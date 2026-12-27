#include "single_instance.h"

#include <windows.h>

#include <cstdlib>
#include <memory>
#include <string>

#include "browser_pipe_name.h"
#include "window_messages.h"

namespace keykey {
namespace {

constexpr wchar_t kMutexName[] = LR"(Local\KeyKey-io.github.aaudraa.keykey)";
constexpr DWORD kReadyMs = 5000;
constexpr DWORD kShutdownMs = 15000;

// Tutamaç süreç bitene dek açık kalır. Elle açılan kopya kilidin
// sahipliğine değil, nesnenin varlığına bakar.
HANDLE g_instance_mutex = nullptr;
recovery::History g_history;

struct CloseHandleOnExit {
  void operator()(HANDLE handle) const { ::CloseHandle(handle); }
};
using Handle = std::unique_ptr<void, CloseHandleOnExit>;

void FocusRunningInstance() {
  HWND existing = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", L"KeyKey");
  if (!existing) return;
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(existing, &process_id);
  ::AllowSetForegroundWindow(process_id);
  ::PostMessageW(existing, window_message::kShowRequest, 0, 0);
}

uint64_t CreationTime(HANDLE process) {
  FILETIME created{}, exited{}, kernel{}, user{};
  if (!::GetProcessTimes(process, &created, &exited, &kernel, &user)) return 0;
  return (static_cast<uint64_t>(created.dwHighDateTime) << 32) |
         created.dwLowDateTime;
}

std::wstring ReadyName(DWORD parent) {
  return std::wstring(kMutexName) + L"-ready-" + std::to_wstring(parent);
}

std::wstring ApprovalName(DWORD child) {
  return std::wstring(kMutexName) + L"-approve-" + std::to_wstring(child);
}

Handle NewEvent(const std::wstring& name) {
  Handle event(::CreateEventW(nullptr, TRUE, FALSE, name.c_str()));
  if (::GetLastError() == ERROR_ALREADY_EXISTS) return {};
  return event;
}

bool WaitForExit(HANDLE parent, HANDLE approval) {
  const uint64_t start = ::GetTickCount64();
  if (::WaitForSingleObject(approval, kShutdownMs) != WAIT_OBJECT_0) {
    return false;
  }
  // Onayı beklerken geçen süre de 15 saniyeye dahil.
  const uint64_t elapsed = ::GetTickCount64() - start;
  const DWORD remaining =
      elapsed < kShutdownMs ? kShutdownMs - static_cast<DWORD>(elapsed) : 0;
  const DWORD result = ::WaitForSingleObject(parent, remaining);
  if (result != WAIT_TIMEOUT) return result == WAIT_OBJECT_0;
  // ANGLE yıkılırken takılabilir. Sonlandırma da eşzamansızdır.
  const BOOL terminated = ::TerminateProcess(parent, EXIT_FAILURE);
  return ::WaitForSingleObject(parent, terminated ? kReadyMs : 0) ==
         WAIT_OBJECT_0;
}

bool TakeOver(const recovery::Request& request) {
  constexpr DWORD access =
      PROCESS_QUERY_LIMITED_INFORMATION | SYNCHRONIZE | PROCESS_TERMINATE;
  Handle parent(::OpenProcess(access, FALSE, request.pid));
  if (!parent || CreationTime(parent.get()) != request.created ||
      !SamePath(ProcessImagePath(parent.get()),
                ProcessImagePath(::GetCurrentProcess()))) {
    return false;
  }

  // Eski süreç kapanmadan nesneyi açık tut. Arada elle açılan kopya
  // pencereyi artık bulamasa bile ikinci bir kasa açamaz.
  if (!TestInstanceAllowed()) {
    g_instance_mutex = ::OpenMutexW(SYNCHRONIZE | MUTEX_MODIFY_STATE, FALSE,
                                    kMutexName);
    if (!g_instance_mutex) return false;
  }
  Handle ready(::OpenEventW(EVENT_MODIFY_STATE, FALSE,
                            ReadyName(request.pid).c_str()));
  Handle approval = NewEvent(ApprovalName(::GetCurrentProcessId()));
  // Komut satırı yetki vermez. Eski süreç yalnızca kendi açtığı kopyanın
  // olayını işaretler. Onay gelmezse sonlandırma da yapılmaz.
  if (!ready || !approval || !::SetEvent(ready.get()) ||
      !WaitForExit(parent.get(), approval.get())) {
    return false;
  }
  if (g_instance_mutex &&
      ::WaitForSingleObject(g_instance_mutex, 0) != WAIT_OBJECT_0) {
    return false;
  }
  g_history = request.history;
  return true;
}

bool Launch(const std::wstring& path, std::wstring& command, HANDLE ready) {
  STARTUPINFOW startup{sizeof(startup)};
  PROCESS_INFORMATION process{};
  if (!::CreateProcessW(path.c_str(), command.data(), nullptr, nullptr, FALSE,
                        0, nullptr, nullptr, &startup, &process)) {
    return false;
  }
  ::CloseHandle(process.hThread);
  Handle child(process.hProcess);
  HANDLE waits[] = {child.get(), ready};
  const DWORD result = ::WaitForMultipleObjects(2, waits, FALSE, kReadyMs);
  if (result != WAIT_OBJECT_0 + 1) return false;
  Handle approval(::OpenEventW(EVENT_MODIFY_STATE, FALSE,
                               ApprovalName(process.dwProcessId).c_str()));
  if (!approval || !::SetEvent(approval.get())) return false;
  ::AllowSetForegroundWindow(process.dwProcessId);
  return true;
}

}  // namespace

bool StartSingleInstance(bool background,
                         const std::optional<recovery::Request>& request) {
  if (request) {
    const DWORD self = ::GetCurrentProcessId();
    const DWORD parent = ParentProcessId(self);
    if (!parent) return false;
    if (parent != self && parent == request->pid) return TakeOver(*request);
  }
  if (TestInstanceAllowed()) return true;
  g_instance_mutex = ::CreateMutexW(nullptr, TRUE, kMutexName);
  if (!g_instance_mutex) return false;
  if (::GetLastError() != ERROR_ALREADY_EXISTS) return true;
  if (!background) FocusRunningInstance();
  return false;
}

bool RestartForRecovery() {
  const auto next = g_history.Next(::GetTickCount64());
  if (!next) return false;
  const auto path = ProcessImagePath(::GetCurrentProcess());
  if (path.empty()) return false;
  const DWORD pid = ::GetCurrentProcessId();
  const uint64_t created = CreationTime(::GetCurrentProcess());
  Handle ready = NewEvent(ReadyName(pid));
  if (!created || !ready) return false;
  std::wstring command = L"\"" + path + L"\" --keykey-recover=" +
                         std::to_wstring(pid) + L"," +
                         std::to_wstring(created) + L"," +
                         std::to_wstring(next->older) + L"," +
                         std::to_wstring(next->latest);

  // Kurucudan farklı olarak tutamacı kapatmıyoruz. Sahiplik boşta
  // kalsa bile nesnenin adı tüm devir boyunca ayrılmış kalır.
  if (g_instance_mutex && !::ReleaseMutex(g_instance_mutex)) return false;
  g_history = *next;
  if (Launch(path, command, ready.get())) return true;
  if (g_instance_mutex) ::WaitForSingleObject(g_instance_mutex, 0);
  return false;
}

void ReleaseSingleInstance() {
  if (g_instance_mutex == nullptr) return;
  ::ReleaseMutex(g_instance_mutex);
  ::CloseHandle(g_instance_mutex);
  g_instance_mutex = nullptr;
}

void ReacquireSingleInstance() {
  if (!g_instance_mutex && !TestInstanceAllowed()) {
    g_instance_mutex = ::CreateMutexW(nullptr, TRUE, kMutexName);
  }
}

}  // namespace keykey
