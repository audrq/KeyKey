#ifndef RUNNER_SURFACE_RECOVERY_H_
#define RUNNER_SURFACE_RECOVERY_H_

#include <cstdint>
#include <optional>
#include <string_view>

namespace keykey::recovery {

struct FrameResult {
  bool waited;
  bool presented;
};

// Yazılım çizicisi hiç beklemez. Motorun zaman aşımı 100 ms.
constexpr FrameResult ClassifyFrame(int64_t elapsed_ms, bool waited_before) {
  if (elapsed_ms < 1) return {waited_before, !waited_before};
  return {true, elapsed_ms < 90};
}

static_assert(ClassifyFrame(0, false).presented);
static_assert(!ClassifyFrame(0, false).waited);
static_assert(!ClassifyFrame(0, ClassifyFrame(1, false).waited).presented);
static_assert(ClassifyFrame(0, true).waited);
static_assert(ClassifyFrame(1, true).presented);
static_assert(ClassifyFrame(89, true).presented);
static_assert(!ClassifyFrame(90, false).presented);
static_assert(ClassifyFrame(100, false).waited);

class FrameFailures {
 public:
  constexpr bool Record(uint64_t now, bool presented) {
    if (presented) {
      count_ = 0;
      return false;
    }
    // Uykuda ya da ileti kuyruğunda geçen süre arızayı kanıtlamaz.
    if (count_ == 0 || now - last_ > 2000) {
      first_ = now;
      count_ = 0;
    }
    last_ = now;
    if (count_ < 20) ++count_;
    return count_ == 20 && now - first_ >= 10000;
  }

 private:
  uint64_t first_ = 0;
  uint64_t last_ = 0;
  unsigned count_ = 0;
};

// İlk başlatma eskise de ikincisi sayılmaya devam eder.
constexpr uint64_t kWindowMs = 10 * 60 * 1000;
struct History {
  uint64_t older = 0;
  uint64_t latest = 0;

  constexpr std::optional<History> Next(uint64_t now) const {
    if (older && now - older < kWindowMs) return std::nullopt;
    return History{now - latest < kWindowMs ? latest : 0, now};
  }
};

struct Request {
  uint32_t pid;
  uint64_t created;
  History history;
};

constexpr std::string_view kOption = "--keykey-recover";

constexpr std::optional<Request> Parse(std::string_view arg, uint64_t now) {
  if (!arg.starts_with(kOption)) return std::nullopt;
  arg.remove_prefix(kOption.size());
  uint64_t fields[4]{};
  char separator = '=';
  for (auto& value : fields) {
    if (arg.empty() || arg.front() != separator) return std::nullopt;
    arg.remove_prefix(1);
    separator = ',';
    if (arg.empty() || arg.front() < '0' || arg.front() > '9') {
      return std::nullopt;
    }
    while (!arg.empty() && arg.front() >= '0' && arg.front() <= '9') {
      const unsigned digit = static_cast<unsigned>(arg.front() - '0');
      if (value > (UINT64_MAX - digit) / 10) return std::nullopt;
      value = value * 10 + digit;
      arg.remove_prefix(1);
    }
  }
  const auto [pid, created, older, latest] = fields;
  if (!arg.empty() || !pid || pid > UINT32_MAX || !created || !latest ||
      latest > now || older > latest ||
      (older && latest - older >= kWindowMs)) {
    return std::nullopt;
  }
  return Request{static_cast<uint32_t>(pid), created, {older, latest}};
}

constexpr bool CheckFailures() {
  FrameFailures failures;
  for (uint64_t i = 0; i < 19; ++i) {
    if (failures.Record(i * 600, false)) return false;
  }
  if (!failures.Record(11400, false) || failures.Record(11500, true)) {
    return false;
  }
  for (uint64_t i = 0; i < 20; ++i) {
    if (failures.Record(12000 + i * 500, false)) return false;
  }
  return !failures.Record(21999, false) && failures.Record(22000, false) &&
         !failures.Record(24001, false);
}

static_assert(CheckFailures());
static_assert(Parse("--keykey-recover=42,123,0,50", 50)->pid == 42);
static_assert(Parse("--keykey-recover=42,123,50,60", 70)->history.older == 50);
static_assert(!Parse("--keykey-recover=0,123,0,50", 50));
static_assert(!Parse("--keykey-recover=1,0,0,50", 50));
static_assert(!Parse("--keykey-recover=1,2,0", 50));
static_assert(!Parse("--keykey-recover=-1,2,0,50", 50));
static_assert(!Parse("--keykey-recover=4294967296,123,0,50", 50));
static_assert(!Parse("--keykey-recover=1,18446744073709551616,0,50", 50));
static_assert(!Parse("--keykey-recover=1,2,,50", 50));
static_assert(!Parse("--keykey-recover=1,2,0,50x", 50));
static_assert(!Parse("--keykey-recover=1,2,51,50", 50));
static_assert(!Parse("--keykey-recover=1,2,0,51", 50));
static_assert(!History{}.Next(1)->Next(100)->Next(600000));
static_assert(History{1, 100}.Next(600001)->older == 100);
static_assert(!History{1, 100}.Next(600001)->Next(600099));
static_assert(History{1, 100}.Next(600100)->older == 0);

}  // namespace keykey::recovery

#endif  // RUNNER_SURFACE_RECOVERY_H_
