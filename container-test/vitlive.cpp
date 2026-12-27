// vitlive: drive libbasalt.so through the VIT C API the way Monado does, in real time.
// usage: vitlive <libbasalt.so> <toml> <recording dir> <first frame> <frames> <live|teardown>
//  live:     push cameras + IMU at 1x, print push->pose latency percentiles and dropped frames.
//  teardown: stop the IMU first, then call vit_tracker_stop while the camera thread keeps pushing
//            (Monado's order in wmr_hmd_destroy). Exit 3 if stop does not return within 8 s.
#define VIT_INTERFACE_IMPLEMENTATION
#include <vit_interface.h>
#include <dlfcn.h>
#include <unistd.h>
#include <algorithm>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <map>
#include <mutex>
#include <opencv2/imgcodecs.hpp>
#include <sstream>
#include <string>
#include <thread>
#include <vector>
using namespace std; using clk = chrono::steady_clock;
static int64_t now() { return chrono::duration_cast<chrono::nanoseconds>(clk::now().time_since_epoch()).count(); }
#define F(n) auto n = (decltype(&::n))dlsym(h, #n); if (!n) { puts("missing " #n); return 2; }
int main(int c, char** v) {
  if (c < 7) return 2;
  string dir = string(v[3]) + "/mav0/"; int first = atoi(v[4]), num = atoi(v[5]); bool td = string(v[6]) == "teardown";
  struct Fr { int64_t t; cv::Mat im[4]; string fn[4]; }; vector<Fr> fr;
  for (int j = 0; j < 4; j++) { ifstream f(dir + "cam" + to_string(j) + "/data.csv"); string l; int i = -1; while (getline(f, l)) { if (l[0] == '#') continue; if (++i < first) continue; if (i >= first + num) break; if (j == 0) fr.push_back({stoll(l), {}, {}}); auto& q = fr[i - first]; if (q.t != stoll(l)) { puts("cam stamps differ"); return 2; } while (!l.empty() && l.back() < 33) l.pop_back(); q.fn[j] = l.substr(l.find(',') + 1); } }
  { atomic<size_t> n{0}; vector<thread> ts; for (int k = 0; k < 4; k++) ts.emplace_back([&] { for (size_t i; (i = n++) < fr.size();) for (int j = 0; j < 4; j++) fr[i].im[j] = cv::imread(dir + "cam" + to_string(j) + "/data/" + fr[i].fn[j], cv::IMREAD_GRAYSCALE); }); for (auto& t : ts) t.join(); }
  for (auto& f : fr) for (auto& m : f.im) if (m.empty() || !m.isContinuous()) { puts("bad image"); return 2; }
  vector<vit_imu_sample_t> imu; { ifstream f(dir + "imu0/data.csv"); string l; while (getline(f, l)) { if (l[0] == '#') continue; replace(l.begin(), l.end(), ',', ' '); stringstream s(l); vit_imu_sample_t q{}; s >> q.timestamp >> q.wx >> q.wy >> q.wz >> q.ax >> q.ay >> q.az; if (q.timestamp > fr[0].t - 50000000 && q.timestamp < fr.back().t + 100000000) imu.push_back(q); } }
  void* h = dlopen(v[1], RTLD_NOW); if (!h) { puts(dlerror()); return 2; }
  F(vit_tracker_create) F(vit_tracker_start) F(vit_tracker_stop) F(vit_tracker_destroy) F(vit_tracker_push_imu_sample) F(vit_tracker_push_img_sample) F(vit_tracker_pop_pose) F(vit_pose_get_data) F(vit_pose_destroy)
  vit_config_t cfg{v[2], 4, 1, false}; vit_tracker_t* tr = nullptr; if (vit_tracker_create(&cfg, &tr) != VIT_SUCCESS) { puts("create failed"); return 2; }
  vit_tracker_start(tr);
  int64_t off = now() + 300000000 - fr[0].t; atomic<bool> imu_on{true}, cam_on{true}, poll_on{true}; mutex mu; map<int64_t, int64_t> pushed; vector<double> lat, pushms; double path = 0, maxstep = 0;
  thread ti([&] { for (auto q : imu) { if (!imu_on) break; q.timestamp += off; this_thread::sleep_until(clk::time_point(chrono::nanoseconds(q.timestamp))); vit_tracker_push_imu_sample(tr, &q); } });
  thread tc([&] { for (auto& f : fr) { if (!cam_on) break; int64_t t = f.t + off; this_thread::sleep_until(clk::time_point(chrono::nanoseconds(t + 10000000))); int64_t a = now(); { lock_guard<mutex> g(mu); pushed[t] = a; }
      for (uint32_t j = 0; j < 4; j++) { auto& m = f.im[j]; vit_img_sample_t s{}; s.cam_index = j; s.timestamp = t; s.data = m.data; s.width = m.cols; s.height = m.rows; s.stride = m.step; s.size = m.total(); s.format = VIT_IMAGE_FORMAT_L8; vit_tracker_push_img_sample(tr, &s); } pushms.push_back((now() - a) / 1e6); } });
  thread tp([&] { float lx = 0, ly = 0, lz = 0; bool have = false; while (poll_on) { vit_pose_t* p = nullptr; vit_tracker_pop_pose(tr, &p); if (!p) { this_thread::sleep_for(chrono::microseconds(300)); continue; } vit_pose_data_t d; vit_pose_get_data(p, &d); int64_t n = now(); { lock_guard<mutex> g(mu); auto i = pushed.find(d.timestamp); if (i != pushed.end()) lat.push_back((n - i->second) / 1e6); }
      if (have) { double s = sqrt((d.px-lx)*(d.px-lx)+(d.py-ly)*(d.py-ly)+(d.pz-lz)*(d.pz-lz)); path += s; maxstep = max(maxstep, s); } lx = d.px; ly = d.py; lz = d.pz; have = true; vit_pose_destroy(p); } });
  atomic<bool> done{false};
  auto guard = [&] { for (int i = 0; i < 80; i++) { this_thread::sleep_for(100ms); if (done) return; } puts("RESULT HANG: stop+destroy did not finish in 8 s"); fflush(stdout); _exit(3); };
  if (td) { double dl = c > 7 ? atof(v[7]) : 0; clk::time_point w(chrono::nanoseconds(fr[60].t + off + 10000000 + int64_t(dl * 1e6))); this_thread::sleep_until(w - 12ms); poll_on = false; tp.join(); imu_on = false; ti.join(); this_thread::sleep_until(w); }
  else { ti.join(); tc.join(); this_thread::sleep_for(300ms); poll_on = false; tp.join(); }
  thread tg(guard); int64_t a = now(); vit_tracker_stop(tr); double ms = (now() - a) / 1e6; cam_on = false; if (tc.joinable()) tc.join(); if (td) { puts("stop returned"); fflush(stdout); vit_tracker_destroy(tr); } done = true; tg.join();
  if (td) { printf("RESULT ok: stop %.1f ms\n", ms); fflush(stdout); _exit(0); }
  sort(lat.begin(), lat.end()); auto P = [&](double q) { return lat.empty() ? -1 : lat[min(lat.size() - 1, size_t(q * lat.size()))]; };
  printf("RESULT live: frames=%zu poses=%zu lost=%zu latency_ms p50=%.1f p90=%.1f p99=%.1f max=%.1f | path=%.2f m maxstep=%.1f cm | stop %.1f ms\n", fr.size(), lat.size(), fr.size() - lat.size(), P(.5), P(.9), P(.99), P(1), path, maxstep * 100, ms);
  fflush(stdout); _exit(0);
}
