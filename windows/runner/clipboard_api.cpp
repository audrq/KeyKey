#include "clipboard_api.h"

#include <algorithm>
// gdiplus.h min ve max ister; çalıştırıcı NOMINMAX ile derlenir.
using std::max;
using std::min;
#include <gdiplus.h>
#include <objidl.h>

namespace keykey {
namespace {

// Kopyalama sırasında açık olan tek pano nesnesi; zamanlayıcı geri çağrısı
// pencere iş parçacığında gelir ve bunu kullanır.
WindowsClipboard* g_instance = nullptr;

// Pano başka bir uygulamada kısa süre açık olabilir; birkaç kez denenir.
bool OpenClipboardWithRetry(HWND window) {
  for (int attempt = 0; attempt < 10; ++attempt) {
    if (OpenClipboard(window)) return true;
    Sleep(20);
  }
  return false;
}

// [bytes]'ı taşıyan, SetClipboardData'ya verilecek bellek.
HGLOBAL AllocCopy(const void* bytes, size_t size) {
  HGLOBAL memory = GlobalAlloc(GMEM_MOVEABLE, size);
  if (memory == nullptr) return nullptr;
  void* target = GlobalLock(memory);
  if (target == nullptr) {
    GlobalFree(memory);
    return nullptr;
  }
  memcpy(target, bytes, size);
  GlobalUnlock(memory);
  return memory;
}

// Pano biçimini ve değerini yazar; başarısızsa belleği geri verir.
void SetFormat(UINT format, const void* bytes, size_t size) {
  HGLOBAL memory = AllocCopy(bytes, size);
  if (memory != nullptr && SetClipboardData(format, memory) == nullptr) {
    GlobalFree(memory);
  }
}

std::vector<uint8_t> GlobalBytes(HANDLE handle) {
  std::vector<uint8_t> bytes;
  if (handle == nullptr) return bytes;
  const SIZE_T size = GlobalSize(handle);
  const void* data = GlobalLock(handle);
  if (data != nullptr) {
    bytes.assign(static_cast<const uint8_t*>(data),
                 static_cast<const uint8_t*>(data) + size);
    GlobalUnlock(handle);
  }
  return bytes;
}

// GDI+ PNG kodlayıcısı.
const CLSID kPngEncoder = {
    0x557cf406, 0x1a04, 0x11d3, {0x9a, 0x73, 0x00, 0x00, 0xf8, 0x1e, 0xf3, 0x2e}};

// CF_DIB (başlık, renk tablosu, pikseller) baytlarını PNG'ye çevirir.
std::optional<std::vector<uint8_t>> DibToPng(const std::vector<uint8_t>& dib) {
  // GDI+ ilk görselde bir kez başlatılır, süreç bitene kadar açık kalır.
  static const bool started = [] {
    Gdiplus::GdiplusStartupInput input;
    ULONG_PTR token = 0;
    return Gdiplus::GdiplusStartup(&token, &input, nullptr) == Gdiplus::Ok;
  }();
  if (!started) return std::nullopt;
  if (dib.size() < sizeof(BITMAPINFOHEADER)) return std::nullopt;
  const auto* info = reinterpret_cast<const BITMAPINFO*>(dib.data());
  const BITMAPINFOHEADER& header = info->bmiHeader;
  if (header.biSize < sizeof(BITMAPINFOHEADER) || header.biSize > dib.size()) {
    return std::nullopt;
  }
  size_t offset = header.biSize;
  if (header.biCompression == BI_BITFIELDS &&
      header.biSize == sizeof(BITMAPINFOHEADER)) {
    offset += 3 * sizeof(DWORD);
  }
  // Yalnızca sıkıştırmasız biçimler; piksellerin uzunluğu başlığın
  // söylediğini karşılamalı, yoksa GDI+ tamponun ötesini okur.
  if (header.biCompression != BI_RGB && header.biCompression != BI_BITFIELDS) {
    return std::nullopt;
  }
  const WORD bits = header.biBitCount;
  if (bits != 1 && bits != 4 && bits != 8 && bits != 16 && bits != 24 &&
      bits != 32) {
    return std::nullopt;
  }
  if (header.biWidth <= 0 || header.biHeight == 0 ||
      header.biWidth > 32768 || header.biHeight > 32768 ||
      header.biHeight < -32768) {
    return std::nullopt;
  }
  DWORD colors = header.biClrUsed;
  if (colors > 256) return std::nullopt;
  if (colors == 0 && bits <= 8) colors = 1u << bits;
  offset += colors * sizeof(RGBQUAD);
  if (offset >= dib.size()) return std::nullopt;
  const uint64_t stride =
      ((static_cast<uint64_t>(header.biWidth) * bits + 31) / 32) * 4;
  const uint64_t rows = static_cast<uint64_t>(
      header.biHeight < 0 ? -static_cast<int64_t>(header.biHeight)
                          : header.biHeight);
  if (stride * rows > dib.size() - offset) return std::nullopt;

  Gdiplus::Bitmap* bitmap =
      Gdiplus::Bitmap::FromBITMAPINFO(info, (void*)(dib.data() + offset));
  if (bitmap == nullptr) return std::nullopt;
  std::optional<std::vector<uint8_t>> png;
  IStream* stream = nullptr;
  if (bitmap->GetLastStatus() == Gdiplus::Ok &&
      SUCCEEDED(CreateStreamOnHGlobal(nullptr, TRUE, &stream))) {
    if (bitmap->Save(stream, &kPngEncoder, nullptr) == Gdiplus::Ok) {
      HGLOBAL memory = nullptr;
      if (SUCCEEDED(GetHGlobalFromStream(stream, &memory))) {
        STATSTG stat = {};
        stream->Stat(&stat, STATFLAG_NONAME);
        const auto size = static_cast<size_t>(stat.cbSize.QuadPart);
        void* data = GlobalLock(memory);
        if (data != nullptr) {
          png = std::vector<uint8_t>(static_cast<const uint8_t*>(data),
                                     static_cast<const uint8_t*>(data) + size);
          // Görsel 2FA anahtarını taşıyabilir; akışın belleği serbest
          // kalmadan silinir.
          SecureZeroMemory(data, size);
          GlobalUnlock(memory);
        }
      }
    }
    stream->Release();
  }
  delete bitmap;
  return png;
}

}  // namespace

WindowsClipboard::WindowsClipboard(HWND window) : window_(window) {
  g_instance = this;
}

WindowsClipboard::~WindowsClipboard() {
  if (timer_ != 0) KillTimer(nullptr, timer_);
  if (g_instance == this) g_instance = nullptr;
}

std::optional<FlutterError> WindowsClipboard::CopySensitive(
    const std::string& text, int64_t clear_after_millis) {
  const int length = MultiByteToWideChar(CP_UTF8, 0, text.data(),
                                         static_cast<int>(text.size()),
                                         nullptr, 0);
  std::wstring wide(static_cast<size_t>(length) + 1, L'\0');
  if (length > 0) {
    MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()),
                        wide.data(), length);
  }
  if (!OpenClipboardWithRetry(window_)) {
    SecureZeroMemory(wide.data(), wide.size() * sizeof(wchar_t));
    return FlutterError("clipboard-busy");
  }
  EmptyClipboard();
  SetFormat(CF_UNICODETEXT, wide.data(), wide.size() * sizeof(wchar_t));
  SecureZeroMemory(wide.data(), wide.size() * sizeof(wchar_t));
  // Pano geçmişi, bulut panosu ve pano izleyicileri bu kopyayı almaz.
  const BYTE exclude = 0;
  const DWORD no = 0;
  SetFormat(RegisterClipboardFormatW(
                L"ExcludeClipboardContentFromMonitorProcessing"),
            &exclude, sizeof(exclude));
  SetFormat(RegisterClipboardFormatW(L"CanIncludeInClipboardHistory"), &no,
            sizeof(no));
  SetFormat(RegisterClipboardFormatW(L"CanUploadToCloudClipboard"), &no,
            sizeof(no));
  CloseClipboard();
  sequence_ = GetClipboardSequenceNumber();

  // Yeni kopya öncekinin süresini sıfırlar.
  if (timer_ != 0) KillTimer(nullptr, timer_);
  timer_ = SetTimer(nullptr, 0,
                    static_cast<UINT>(std::max<int64_t>(clear_after_millis, 0)),
                    &WindowsClipboard::OnTimer);
  return std::nullopt;
}

void CALLBACK WindowsClipboard::OnTimer(HWND, UINT, UINT_PTR id, DWORD) {
  if (g_instance == nullptr || g_instance->timer_ != id) return;
  g_instance->ClearIfOurs();
  // Pano meşgulse yalnızca zamanlayıcıdan yeniden dene.
  if (g_instance->sequence_ != 0) {
    g_instance->timer_ = SetTimer(nullptr, 0, 1000, &WindowsClipboard::OnTimer);
  }
}

void WindowsClipboard::ClearIfOurs() {
  if (timer_ != 0) {
    KillTimer(nullptr, timer_);
    timer_ = 0;
  }
  if (sequence_ == 0) return;
  // Kullanıcı bu arada başka bir şey kopyaladıysa ona dokunulmaz.
  if (GetClipboardSequenceNumber() != sequence_) {
    sequence_ = 0;
    return;
  }
  if (OpenClipboardWithRetry(window_)) {
    if (GetClipboardSequenceNumber() == sequence_) EmptyClipboard();
    CloseClipboard();
    sequence_ = 0;
  }
}

ErrorOr<std::optional<std::vector<uint8_t>>> WindowsClipboard::ReadImagePng() {
  const UINT png_format = RegisterClipboardFormatW(L"PNG");
  const bool has_png = IsClipboardFormatAvailable(png_format) != 0;
  const bool has_dib = IsClipboardFormatAvailable(CF_DIB) != 0;
  if (!has_png && !has_dib) return std::optional<std::vector<uint8_t>>();
  if (!OpenClipboardWithRetry(window_)) return FlutterError("clipboard-busy");
  std::vector<uint8_t> bytes =
      GlobalBytes(GetClipboardData(has_png ? png_format : CF_DIB));
  CloseClipboard();
  read_sequence_ = GetClipboardSequenceNumber();
  if (bytes.empty()) return std::optional<std::vector<uint8_t>>();
  if (has_png) return std::optional<std::vector<uint8_t>>(std::move(bytes));
  auto png = DibToPng(bytes);
  SecureZeroMemory(bytes.data(), bytes.size());
  return png;
}

std::optional<FlutterError> WindowsClipboard::ClearReadImage() {
  // Kullanıcı bu arada başka bir şey kopyaladıysa ona dokunulmaz.
  if (read_sequence_ != 0 && GetClipboardSequenceNumber() == read_sequence_ &&
      OpenClipboardWithRetry(window_)) {
    EmptyClipboard();
    CloseClipboard();
  }
  read_sequence_ = 0;
  return std::nullopt;
}

}  // namespace keykey
