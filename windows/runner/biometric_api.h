#ifndef RUNNER_BIOMETRIC_API_H_
#define RUNNER_BIOMETRIC_API_H_

#include <windows.h>

#include <atomic>
#include <functional>
#include <optional>
#include <vector>

#include "platform_api.g.h"

namespace keykey {

// Kasa anahtarını Windows Hello'ya bağlı bir anahtarla sarar ve açar.
// Hello'nun TPM'deki RSA anahtarı sabit bir veriyi imzalar, imzadan HKDF ile
// sarmalama anahtarı türetilir, kasa anahtarı AES-256-GCM ile sarılır.
// Tasarım: resources/docs/windows.md, "Windows Hello"; kurallar güvenlik
// tasarımı belgesinin Biyometri bölümünde.
class WindowsBiometric : public BiometricApi {
 public:
  // Hello işlemleri ayrı bir iş parçacığında yürür; sonuç [window]'a
  // gönderilen iletiyle Flutter'ın iş parçacığında verilir.
  explicit WindowsBiometric(HWND window);
  ~WindowsBiometric() override = default;

  ErrorOr<BiometricAvailability> Availability() override;
  void Wrap(const std::vector<uint8_t>& plain_text,
            const std::vector<uint8_t>& associated_data,
            const BiometricPromptTexts& texts,
            std::function<void(ErrorOr<BiometricWrapResult> reply)> result)
      override;
  void Unwrap(const std::vector<uint8_t>& iv,
              const std::vector<uint8_t>& cipher_text,
              const std::vector<uint8_t>& associated_data,
              const BiometricPromptTexts& texts,
              std::function<void(ErrorOr<BiometricUnwrapResult> reply)> result)
      override;
  std::optional<FlutterError> DeleteKey() override;

  // Pencere iletisi bizimse işler ve true döner.
  bool OnMessage(UINT message, LPARAM lparam);

  bool IsBusy() const { return busy_.load(); }

 private:
  // [work] iş parçacığında çalışır, döndürdüğü iş Flutter'ın iş parçacığında.
  void RunInBackground(std::function<std::function<void()>()> work);

  HWND window_;
  std::atomic<bool> busy_{false};
};

}  // namespace keykey

#endif  // RUNNER_BIOMETRIC_API_H_
