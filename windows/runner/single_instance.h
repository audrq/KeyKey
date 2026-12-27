#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <optional>

#include "surface_recovery.h"

namespace keykey {

// Ancak bu süreç kasayı açabilecekse true döner.
bool StartSingleInstance(bool background,
                         const std::optional<recovery::Request>& request);

// Başarılıysa çağıran normal kapanışı başlatmalı.
bool RestartForRecovery();

// Tek örnek kilidini bırakır: kurucu çalışmadan önce, kurucunun
// AppMutex denetimi KeyKey'i kapanmış görsün diye.
void ReleaseSingleInstance();

// Kurucu başlatılamadıysa kilidi yeniden alır.
void ReacquireSingleInstance();

}  // namespace keykey

#endif  // RUNNER_SINGLE_INSTANCE_H_
