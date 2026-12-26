// posepoll <seconds> <out.csv>: headless OpenXR client (XR_MND_headless). Reads the head pose at 90 Hz and
// reports whether it is tracked and how it moves. Needs no display and no swapchain.
#define XR_USE_TIMESPEC
#include <time.h>
#include <openxr/openxr.h>
#include <openxr/openxr_platform.h>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#define CK(x) do { XrResult r_ = (x); if (XR_FAILED(r_)) { printf("FAIL %s -> %d\n", #x, r_); return 1; } } while (0)
int main(int c, char **v) {
  double secs = c > 1 ? atof(v[1]) : 10; FILE *f = c > 2 ? fopen(v[2], "w") : nullptr;
  const char *ext[] = {"XR_MND_headless", "XR_KHR_convert_timespec_time"};
  XrInstanceCreateInfo ii{XR_TYPE_INSTANCE_CREATE_INFO}; strcpy(ii.applicationInfo.applicationName, "posepoll");
  ii.applicationInfo.apiVersion = XR_API_VERSION_1_0; ii.enabledExtensionCount = 2; ii.enabledExtensionNames = ext;
  XrInstance in; CK(xrCreateInstance(&ii, &in));
  XrSystemGetInfo gi{XR_TYPE_SYSTEM_GET_INFO}; gi.formFactor = XR_FORM_FACTOR_HEAD_MOUNTED_DISPLAY; XrSystemId sys; CK(xrGetSystem(in, &gi, &sys));
  XrSystemProperties sp{XR_TYPE_SYSTEM_PROPERTIES}; CK(xrGetSystemProperties(in, sys, &sp)); printf("system: %s\n", sp.systemName);
  XrSessionCreateInfo si{XR_TYPE_SESSION_CREATE_INFO}; si.systemId = sys; XrSession s; CK(xrCreateSession(in, &si, &s));
  PFN_xrConvertTimespecTimeToTimeKHR conv; CK(xrGetInstanceProcAddr(in, "xrConvertTimespecTimeToTimeKHR", (PFN_xrVoidFunction *)&conv));
  XrReferenceSpaceCreateInfo ri{XR_TYPE_REFERENCE_SPACE_CREATE_INFO}; ri.poseInReferenceSpace.orientation.w = 1; XrSpace local, view;
  ri.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_LOCAL; CK(xrCreateReferenceSpace(s, &ri, &local));
  ri.referenceSpaceType = XR_REFERENCE_SPACE_TYPE_VIEW; CK(xrCreateReferenceSpace(s, &ri, &view));
  int n = 0, trk = 0, val = 0; double path = 0, jump = 0, far = 0; XrVector3f o{}, p{}; timespec t; clock_gettime(CLOCK_MONOTONIC, &t); double t0 = t.tv_sec + t.tv_nsec * 1e-9;
  for (;;) {
    XrEventDataBuffer e{XR_TYPE_EVENT_DATA_BUFFER};
    while (xrPollEvent(in, &e) == XR_SUCCESS) {
      if (e.type == XR_TYPE_EVENT_DATA_SESSION_STATE_CHANGED && ((XrEventDataSessionStateChanged *)&e)->state == XR_SESSION_STATE_READY) {
        XrSessionBeginInfo b{XR_TYPE_SESSION_BEGIN_INFO}; b.primaryViewConfigurationType = XR_VIEW_CONFIGURATION_TYPE_PRIMARY_STEREO; CK(xrBeginSession(s, &b)); }
      e = {XR_TYPE_EVENT_DATA_BUFFER}; }
    clock_gettime(CLOCK_MONOTONIC, &t); double now = t.tv_sec + t.tv_nsec * 1e-9 - t0; if (now > secs) break;
    XrTime xt; CK(conv(in, &t, &xt)); XrSpaceLocation l{XR_TYPE_SPACE_LOCATION}; CK(xrLocateSpace(view, local, xt, &l));
    if (l.locationFlags & XR_SPACE_LOCATION_ORIENTATION_VALID_BIT) val++;
    if (l.locationFlags & XR_SPACE_LOCATION_POSITION_TRACKED_BIT) {
      XrVector3f q = l.pose.position; if (!trk) o = p = q; double d = std::hypot(q.x - p.x, q.y - p.y, q.z - p.z);
      path += d; if (d > jump) jump = d; far = std::fmax(far, std::hypot(q.x - o.x, q.y - o.y, q.z - o.z)); p = q; trk++; }
    if (f) fprintf(f, "%.4f,%d,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f,%.5f\n", now, (int)l.locationFlags, l.pose.position.x, l.pose.position.y, l.pose.position.z, l.pose.orientation.x, l.pose.orientation.y, l.pose.orientation.z, l.pose.orientation.w);
    n++; timespec d{0, 11111111}; nanosleep(&d, nullptr); }
  if (f) fclose(f);
  printf("poses: %d read, %d valid, %d with tracked position | path %.2f m, max step %.1f cm, farthest %.2f m\n", n, val, trk, path, jump * 100, far);
  xrDestroySession(s); xrDestroyInstance(in); return trk ? 0 : val ? 3 : 2;  // 3: orientation only, what a simulated headset gives
}
