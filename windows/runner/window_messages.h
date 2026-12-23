#ifndef RUNNER_WINDOW_MESSAGES_H_
#define RUNNER_WINDOW_MESSAGES_H_

#include <windows.h>

#include <array>
#include <cstddef>

namespace keykey {

// KeyKey'in ana penceresine gönderilen özel iletiler. Pencere iletileri
// sırayla bileşenlerden geçer (flutter_window.cpp) ve ilk tanıyan yutar:
// iki bileşen aynı numarayı kullanırsa öndeki, ötekinin iletisini kendi
// iletisi sanıp yutar. 1.21.1'e kadar bildirim alanı simgesiyle Zen
// köprüsü aynı numaradaydı ve simge açıkken eklenti hiç bağlanamıyordu.
// Bütün numaralar burada durur; aşağıdaki denetim çakışmayı derlemede
// yakalar.
namespace window_message {

// İkinci açılış (main.cpp) var olan pencereyi bununla "Aç"ar. Eski bir
// sürümün penceresine de gidebilir: numara değişmemeli.
constexpr UINT kShowRequest = WM_APP + 0x4B;
// Windows Hello işinin sonucu.
constexpr UINT kBiometricDone = WM_APP + 0x4B4;
// Kısayolla doldurmanın işçisinden: odak değiştirilsin, yazma bitti.
constexpr UINT kFocusTarget = WM_APP + 0x4B5;
constexpr UINT kTypeDone = WM_APP + 0x4B6;
// Bildirim alanı simgesinin tıklamaları.
constexpr UINT kTrayCallback = WM_APP + 0x4B7;
// Zen köprüsünün iş parçacıklarından gelen olaylar.
constexpr UINT kBrowserInbox = WM_APP + 0x4B8;
// Pencere gösteriliyor: Flutter yüzeyi takılı kaldıysa çözülsün
// (flutter_window.cpp, NudgeSurface).
constexpr UINT kSurfaceNudge = WM_APP + 0x4B9;

constexpr std::array<UINT, 7> kAll = {
    kShowRequest,  kBiometricDone, kFocusTarget, kTypeDone,
    kTrayCallback, kBrowserInbox,  kSurfaceNudge};

constexpr bool AllDistinct() {
  for (std::size_t i = 0; i < kAll.size(); ++i) {
    for (std::size_t j = i + 1; j < kAll.size(); ++j) {
      if (kAll[i] == kAll[j]) return false;
    }
  }
  return true;
}

static_assert(AllDistinct(), "Iki pencere iletisi ayni numarada.");

}  // namespace window_message

}  // namespace keykey

#endif  // RUNNER_WINDOW_MESSAGES_H_
