#include "browser_pipe.h"

#include <appmodel.h>
#include <sddl.h>
#include <tlhelp32.h>

#include <cstring>
#include <utility>

#include "runner/browser_pipe_name.h"
#include "utf8.h"

namespace keykey {
namespace {

constexpr wchar_t kHostName[] = L"io.github.aaudraa.keykey";
constexpr wchar_t kExtensionId[] = L"keykey@aaudraa.github.io";
constexpr wchar_t kHostExe[] = L"keykey-tarayici.exe";
constexpr DWORD kWriteTimeoutMs = 2000;

// Çakışmalı G/Ç: işlem biter, [stop] işaretlenir ya da süre dolarsa döner.
bool PipeIo(HANDLE pipe, bool write, BYTE* buffer, DWORD size, HANDLE stop,
            DWORD timeout) {
  OVERLAPPED overlapped{};
  overlapped.hEvent = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!overlapped.hEvent) return false;
  DWORD total = 0;
  bool ok = true;
  while (ok && total < size) {
    ::ResetEvent(overlapped.hEvent);
    const BOOL started =
        write ? ::WriteFile(pipe, buffer + total, size - total, nullptr,
                            &overlapped)
              : ::ReadFile(pipe, buffer + total, size - total, nullptr,
                           &overlapped);
    if (!started && ::GetLastError() != ERROR_IO_PENDING) {
      ok = false;
      break;
    }
    HANDLE waits[] = {overlapped.hEvent, stop};
    const DWORD waited = ::WaitForMultipleObjects(2, waits, FALSE, timeout);
    DWORD done = 0;
    if (waited != WAIT_OBJECT_0) {
      ::CancelIoEx(pipe, &overlapped);
      ::GetOverlappedResult(pipe, &overlapped, &done, TRUE);
      ok = false;
      break;
    }
    if (!::GetOverlappedResult(pipe, &overlapped, &done, FALSE) || done == 0) {
      ok = false;
      break;
    }
    total += done;
  }
  ::CloseHandle(overlapped.hEvent);
  return ok;
}

bool Packaged() {
  UINT32 length = 0;
  return ::GetCurrentPackageFullName(&length, nullptr) !=
         APPMODEL_ERROR_NO_PACKAGE;
}

std::wstring JsonEscape(const std::wstring& text) {
  std::wstring out;
  for (wchar_t c : text) {
    if (c == L'\\' || c == L'"') out += L'\\';
    out += c;
  }
  return out;
}

std::wstring BaseName(const std::wstring& path) {
  const size_t slash = path.find_last_of(L'\\');
  return slash == std::wstring::npos ? path : path.substr(slash + 1);
}

DWORD ParentProcessId(DWORD process_id) {
  HANDLE snapshot = ::CreateToolhelp32Snapshot(TH32CS_SNAPPROCESS, 0);
  if (snapshot == INVALID_HANDLE_VALUE) return 0;
  PROCESSENTRY32W entry{};
  entry.dwSize = sizeof(entry);
  DWORD parent = 0;
  for (BOOL more = ::Process32FirstW(snapshot, &entry); more;
       more = ::Process32NextW(snapshot, &entry)) {
    if (entry.th32ProcessID == process_id) {
      parent = entry.th32ParentProcessID;
      break;
    }
  }
  ::CloseHandle(snapshot);
  return parent;
}

// Boru yalnızca bu kullanıcıya açık.
std::wstring UserOnlyDescriptor() {
  HANDLE token = nullptr;
  if (!::OpenProcessToken(::GetCurrentProcess(), TOKEN_QUERY, &token)) {
    return {};
  }
  DWORD size = 0;
  ::GetTokenInformation(token, TokenUser, nullptr, 0, &size);
  std::vector<BYTE> buffer(size);
  std::wstring sddl;
  if (size > 0 && ::GetTokenInformation(token, TokenUser, buffer.data(), size,
                                        &size)) {
    LPWSTR sid = nullptr;
    if (::ConvertSidToStringSidW(
            reinterpret_cast<TOKEN_USER*>(buffer.data())->User.Sid, &sid)) {
      sddl = std::wstring(L"D:P(A;;GA;;;") + sid + L")";
      ::LocalFree(sid);
    }
  }
  ::CloseHandle(token);
  return sddl;
}

}  // namespace

BrowserPipeServer::BrowserPipeServer(HWND window,
                                     flutter::BinaryMessenger* messenger)
    : window_(window), events_(messenger) {}

BrowserPipeServer::~BrowserPipeServer() {
  if (stop_) ::SetEvent(stop_);
  {
    std::lock_guard<std::mutex> lock(mutex_);
    for (auto& [id, connection] : connections_) {
      ::CancelIoEx(connection->pipe, nullptr);
    }
  }
  if (listener_.joinable()) listener_.join();
  std::vector<std::thread> readers;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    readers.swap(readers_);
  }
  for (auto& reader : readers) {
    if (reader.joinable()) reader.join();
  }
  if (stop_) ::CloseHandle(stop_);
}

ErrorOr<bool> BrowserPipeServer::Start() {
  if (started_) return true;
  if (Packaged()) return false;
  directory_ = ModuleDirectory();
  name_ = BrowserPipeName();
  if (directory_.empty() || name_.empty()) return false;
  if (::GetFileAttributesW((directory_ + kHostExe).c_str()) ==
      INVALID_FILE_ATTRIBUTES) {
    return false;
  }
  if (!RegisterHost()) return false;
  stop_ = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
  if (!stop_) return false;
  started_ = true;
  listener_ = std::thread([this] { Listen(); });
  return true;
}

bool BrowserPipeServer::RegisterHost() {
  wchar_t local[MAX_PATH];
  const DWORD length = ::GetEnvironmentVariableW(L"LOCALAPPDATA", local,
                                                 MAX_PATH);
  if (length == 0 || length >= MAX_PATH) return false;
  std::wstring folder = std::wstring(local) + L"\\aaudraa";
  ::CreateDirectoryW(folder.c_str(), nullptr);
  folder += L"\\KeyKey";
  ::CreateDirectoryW(folder.c_str(), nullptr);
  folder += L"\\tarayici";
  ::CreateDirectoryW(folder.c_str(), nullptr);
  const std::wstring manifest = folder + L"\\" + kHostName + L".json";
  const std::wstring json =
      std::wstring(L"{\"name\":\"") + kHostName +
      L"\",\"description\":\"KeyKey\",\"path\":\"" +
      JsonEscape(directory_ + kHostExe) +
      L"\",\"type\":\"stdio\",\"allowed_extensions\":[\"" + kExtensionId +
      L"\"]}";
  const std::string bytes = WideToUtf8(json);
  HANDLE file = ::CreateFileW(manifest.c_str(), GENERIC_WRITE, 0, nullptr,
                              CREATE_ALWAYS, FILE_ATTRIBUTE_NORMAL, nullptr);
  if (file == INVALID_HANDLE_VALUE) return false;
  DWORD written = 0;
  const bool wrote =
      ::WriteFile(file, bytes.data(), static_cast<DWORD>(bytes.size()),
                  &written, nullptr) &&
      written == bytes.size();
  ::CloseHandle(file);
  if (!wrote) return false;
  const std::wstring key =
      std::wstring(L"Software\\Mozilla\\NativeMessagingHosts\\") + kHostName;
  return ::RegSetKeyValueW(
             HKEY_CURRENT_USER, key.c_str(), nullptr, REG_SZ,
             manifest.c_str(),
             static_cast<DWORD>((manifest.size() + 1) * sizeof(wchar_t))) ==
         ERROR_SUCCESS;
}

bool BrowserPipeServer::ClientAllowed(HANDLE pipe, DWORD& browser) const {
  ULONG client = 0;
  if (!::GetNamedPipeClientProcessId(pipe, &client)) return false;
  if (!SamePath(ProcessImagePath(client), directory_ + kHostExe)) return false;
  const DWORD parent_id = ParentProcessId(client);
  browser = parent_id;
#ifdef _DEBUG
  // Windows entegrasyon testi köprüyü KeyKey'in içinden başlatır.
  if (parent_id == ::GetCurrentProcessId()) return true;
#endif
  const std::wstring parent = BaseName(ProcessImagePath(parent_id));
  return SamePath(parent, L"zen.exe") || SamePath(parent, L"firefox.exe");
}

void BrowserPipeServer::Listen() {
  const std::wstring sddl = UserOnlyDescriptor();
  PSECURITY_DESCRIPTOR descriptor = nullptr;
  if (sddl.empty() ||
      !::ConvertStringSecurityDescriptorToSecurityDescriptorW(
          sddl.c_str(), SDDL_REVISION_1, &descriptor, nullptr)) {
    return;
  }
  SECURITY_ATTRIBUTES attributes{sizeof(attributes), descriptor, FALSE};
  bool first = true;
  while (::WaitForSingleObject(stop_, 0) == WAIT_TIMEOUT) {
    // İlk örnek FILE_FLAG_FIRST_PIPE_INSTANCE ile: aynı adı önceden açmış
    // başka bir program varsa köprü hiç çalışmaz.
    HANDLE pipe = ::CreateNamedPipeW(
        name_.c_str(),
        PIPE_ACCESS_DUPLEX | FILE_FLAG_OVERLAPPED |
            (first ? FILE_FLAG_FIRST_PIPE_INSTANCE : 0),
        PIPE_TYPE_BYTE | PIPE_READMODE_BYTE | PIPE_WAIT |
            PIPE_REJECT_REMOTE_CLIENTS,
        PIPE_UNLIMITED_INSTANCES, kBrowserMessageLimit, kBrowserMessageLimit,
        0, &attributes);
    if (pipe == INVALID_HANDLE_VALUE) {
      if (first) break;
      if (::WaitForSingleObject(stop_, 1000) != WAIT_TIMEOUT) break;
      continue;
    }
    first = false;
    OVERLAPPED overlapped{};
    overlapped.hEvent = ::CreateEventW(nullptr, TRUE, FALSE, nullptr);
    bool connected = false;
    if (::ConnectNamedPipe(pipe, &overlapped)) {
      connected = true;
    } else if (::GetLastError() == ERROR_PIPE_CONNECTED) {
      connected = true;
    } else if (::GetLastError() == ERROR_IO_PENDING) {
      HANDLE waits[] = {overlapped.hEvent, stop_};
      if (::WaitForMultipleObjects(2, waits, FALSE, INFINITE) ==
          WAIT_OBJECT_0) {
        DWORD ignored = 0;
        connected =
            ::GetOverlappedResult(pipe, &overlapped, &ignored, FALSE) != 0;
      } else {
        ::CancelIoEx(pipe, &overlapped);
        DWORD ignored = 0;
        ::GetOverlappedResult(pipe, &overlapped, &ignored, TRUE);
      }
    }
    ::CloseHandle(overlapped.hEvent);
    DWORD browser = 0;
    if (!connected || !ClientAllowed(pipe, browser)) {
      ::DisconnectNamedPipe(pipe);
      ::CloseHandle(pipe);
      continue;
    }
    auto connection = std::make_shared<Connection>();
    connection->pipe = pipe;
    connection->browser = browser;
    {
      std::lock_guard<std::mutex> lock(mutex_);
      connection->id = next_id_++;
      connections_[connection->id] = connection;
      // "Açıldı" okuyucudan önce sıraya girer: ilk mesaj onun önüne
      // geçemez. Post da mutex_'i alır; burada doğrudan eklenir.
      inbox_.push_back({connection->id, Event::Kind::kOpened, {}});
      readers_.emplace_back([this, connection] { Serve(connection); });
    }
    ::PostMessageW(window_, kInboxMessage, 0, 0);
  }
  ::LocalFree(descriptor);
}

ErrorOr<bool> BrowserPipeServer::IsForeground(int64_t connection) {
  DWORD browser = 0;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    const auto found = connections_.find(connection);
    if (found == connections_.end()) return false;
    browser = found->second->browser;
  }
  HWND foreground = ::GetForegroundWindow();
  if (!foreground || browser == 0) return false;
  DWORD owner = 0;
  ::GetWindowThreadProcessId(foreground, &owner);
  return owner == browser;
}

void BrowserPipeServer::Serve(std::shared_ptr<Connection> connection) {
  std::vector<BYTE> buffer;
  while (true) {
    uint32_t length = 0;
    if (!PipeIo(connection->pipe, false, reinterpret_cast<BYTE*>(&length),
                sizeof(length), stop_, INFINITE) ||
        length == 0 || length > kBrowserMessageLimit) {
      break;
    }
    buffer.resize(length);
    if (!PipeIo(connection->pipe, false, buffer.data(), length, stop_,
                INFINITE)) {
      break;
    }
    Post({connection->id, Event::Kind::kMessage,
          std::string(buffer.begin(), buffer.end())});
    ::SecureZeroMemory(buffer.data(), buffer.size());
  }
  ::SecureZeroMemory(buffer.data(), buffer.size());
  {
    std::lock_guard<std::mutex> lock(mutex_);
    connections_.erase(connection->id);
  }
  {
    std::lock_guard<std::mutex> lock(connection->write_mutex);
    ::DisconnectNamedPipe(connection->pipe);
    ::CloseHandle(connection->pipe);
    connection->pipe = INVALID_HANDLE_VALUE;
  }
  Post({connection->id, Event::Kind::kClosed, {}});
}

void BrowserPipeServer::Post(Event event) {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    inbox_.push_back(std::move(event));
  }
  ::PostMessageW(window_, kInboxMessage, 0, 0);
}

std::optional<FlutterError> BrowserPipeServer::Send(
    int64_t connection_id, const std::string& message) {
  if (message.empty() || message.size() > kBrowserMessageLimit) {
    return std::nullopt;
  }
  std::shared_ptr<Connection> connection;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto found = connections_.find(connection_id);
    if (found == connections_.end()) return std::nullopt;
    connection = found->second;
  }
  const auto length = static_cast<uint32_t>(message.size());
  std::vector<BYTE> frame(sizeof(length) + message.size());
  memcpy(frame.data(), &length, sizeof(length));
  memcpy(frame.data() + sizeof(length), message.data(), message.size());
  {
    std::lock_guard<std::mutex> lock(connection->write_mutex);
    if (connection->pipe != INVALID_HANDLE_VALUE &&
        !PipeIo(connection->pipe, true, frame.data(),
                static_cast<DWORD>(frame.size()), stop_, kWriteTimeoutMs)) {
      // Köprü okumuyor (Zen dondu) ya da yarım yazıldı: bağlantı kapanır,
      // sonraki mesajlar arayüzü bekletmez. Okuyan iş parçacığı iptalle
      // döngüden çıkar ve bağlantıyı temizler.
      ::CancelIoEx(connection->pipe, nullptr);
    }
  }
  // Mesaj parola taşıyabilir.
  ::SecureZeroMemory(frame.data(), frame.size());
  return std::nullopt;
}

std::optional<LRESULT> BrowserPipeServer::OnMessage(UINT message, WPARAM,
                                                    LPARAM) {
  if (message != kInboxMessage) return std::nullopt;
  std::deque<Event> events;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    events.swap(inbox_);
  }
  for (auto& event : events) {
    switch (event.kind) {
      case Event::Kind::kOpened:
      case Event::Kind::kClosed:
        events_.OnConnection(event.connection,
                             event.kind == Event::Kind::kOpened, [] {},
                             [](const FlutterError&) {});
        break;
      case Event::Kind::kMessage:
        events_.OnMessage(event.connection, event.message, [] {},
                          [](const FlutterError&) {});
        ::SecureZeroMemory(event.message.data(), event.message.size());
        break;
    }
  }
  return 0;
}

}  // namespace keykey
