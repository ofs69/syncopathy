#pragma once
#include <dxgi1_4.h>
#include <psapi.h>

#include <chrono>
#include <mutex>
#include <vector>

// Measure calls without mapping textures or adding a GPU flush.
namespace probe {
using Clock = std::chrono::steady_clock;
struct Sample {
  int kind;
  double start_ms, elapsed_ms;
};
std::mutex guard;
std::vector<Sample> samples;
Clock::time_point epoch;
bool active = false;
double cpu_start;
Microsoft::WRL::ComPtr<IDXGIAdapter3> adapter;

double local_usage_mib() {
  if (!adapter) {
    Microsoft::WRL::ComPtr<IDXGIFactory1> factory;
    Microsoft::WRL::ComPtr<IDXGIAdapter1> first;
    if (FAILED(CreateDXGIFactory1(IID_PPV_ARGS(&factory))) ||
        FAILED(factory->EnumAdapters1(0, &first)) || FAILED(first.As(&adapter)))
      return -1;
  }
  DXGI_QUERY_VIDEO_MEMORY_INFO info{};
  if (FAILED(adapter->QueryVideoMemoryInfo(0, DXGI_MEMORY_SEGMENT_GROUP_LOCAL,
                                           &info)))
    return -1;
  return static_cast<double>(info.CurrentUsage) / 1048576;
}

double private_mib() {
  PROCESS_MEMORY_COUNTERS_EX info{};
  if (!GetProcessMemoryInfo(GetCurrentProcess(),
                            reinterpret_cast<PROCESS_MEMORY_COUNTERS*>(&info),
                            sizeof(info)))
    return -1;
  return static_cast<double>(info.PrivateUsage) / 1048576;
}

double cpu_ms() {
  FILETIME created, exited, kernel, user;
  GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel, &user);
  auto ticks = [](FILETIME t) {
    return (static_cast<uint64_t>(t.dwHighDateTime) << 32) + t.dwLowDateTime;
  };
  return static_cast<double>(ticks(kernel) + ticks(user)) / 10000;
}

double ms(Clock::duration d) {
  return std::chrono::duration<double, std::milli>(d).count();
}

struct Timer {
  int kind;
  Clock::time_point start = Clock::now();
  ~Timer() {
    const auto end = Clock::now();
    std::lock_guard<std::mutex> lock(guard);
    if (active && start >= epoch)
      samples.push_back({kind, ms(start - epoch), ms(end - start)});
  }
};

extern "C" __declspec(dllexport) double Bench(int op, int i) {
  std::lock_guard<std::mutex> lock(guard);
  switch (op) {
    case 0:
      samples.clear();
      samples.reserve(10000);
      cpu_start = cpu_ms();
      epoch = Clock::now();
      active = true;
      return 0;
    case 1:
      active = false;
      return ms(Clock::now() - epoch);
    case 2:
      return cpu_ms() - cpu_start;
    case 3:
      return static_cast<double>(samples.size());
    case 4:
      return samples.at(i).kind;
    case 5:
      return samples.at(i).start_ms;
    case 6:
      return samples.at(i).elapsed_ms;
    case 7:
      return local_usage_mib();
    case 8:
      return private_mib();
    default:
      return -1;
  }
}
}  // namespace probe
