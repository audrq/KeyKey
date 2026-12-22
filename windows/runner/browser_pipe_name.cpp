#include "runner/browser_pipe_name.h"

#include <sddl.h>

#include <iterator>
#include <string>
#include <vector>

namespace keykey {

bool TestInstanceAllowed() {
#ifdef _DEBUG
  wchar_t value[2] = {};
  return ::GetEnvironmentVariableW(L"KEYKEY_TEST_INSTANCE", value, 2) == 1 &&
         value[0] == L'1';
#else
  return false;
#endif
}

std::wstring BrowserPipeName() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return {};
  }
  DWORD size = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &size);
  std::vector<BYTE> buffer(size);
  std::wstring name;
  if (size > 0 && ::GetTokenInformation(token, TokenUser, buffer.data(), size,
                                        &size)) {
    LPWSTR sid = nullptr;
    auto* user = reinterpret_cast<TOKEN_USER*>(buffer.data());
    if (::ConvertSidToStringSidW(user->User.Sid, &sid)) {
      name = std::wstring(LR"(\\.\pipe\keykey-tarayici-)") + sid;
      ::LocalFree(sid);
      // Aynı kullanıcının başka bir Windows oturumu (uzak masaüstü) kendi
      // borusunu açabilsin: ad oturum numarasını da taşır.
      DWORD session = 0;
      if (::ProcessIdToSessionId(::GetCurrentProcessId(), &session)) {
        name += L"-" + std::to_wstring(session);
#ifdef _DEBUG
        if (TestInstanceAllowed()) name += L"-deneme";
#endif
      } else {
        name.clear();
      }
    }
  }
  ::CloseHandle(token);
  return name;
}

std::wstring ProcessImagePath(DWORD process_id) {
  HANDLE process =
      ::OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, process_id);
  if (!process) return {};
  wchar_t path[MAX_PATH * 2];
  DWORD size = static_cast<DWORD>(std::size(path));
  std::wstring result;
  if (::QueryFullProcessImageNameW(process, 0, path, &size)) {
    result.assign(path, size);
  }
  ::CloseHandle(process);
  return result;
}

std::wstring ModuleDirectory() {
  wchar_t own[MAX_PATH * 2];
  const DWORD length =
      ::GetModuleFileNameW(nullptr, own, static_cast<DWORD>(std::size(own)));
  if (length == 0 || length >= std::size(own)) return {};
  std::wstring path(own, length);
  const size_t slash = path.find_last_of(L'\\');
  if (slash == std::wstring::npos) return {};
  return path.substr(0, slash + 1);
}

bool SamePath(const std::wstring& a, const std::wstring& b) {
  return !a.empty() && ::CompareStringOrdinal(a.c_str(), -1, b.c_str(), -1,
                                              TRUE) == CSTR_EQUAL;
}

}  // namespace keykey
