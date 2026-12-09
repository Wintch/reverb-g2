#!/bin/bash
# Verifies patch 0004 (don't clamp to 6 bpc when the EDID doesn't declare bit depth).
# Run AFTER rebooting. Doesn't need root.
#
#   ./scripts/verify-bpc.sh [mode-index]      (default 1 = 4320x2160@90)
#
# Two signals, and both are needed:
#   1. byte 18 of DEVICE_STATUS has to go from 06 to 08          <- measurement from the HEADSET side
#   2. PHYSICAL verification at 90 Hz                            <- the one that decides it

set -u
REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$REPO" || exit 1
MODE="${1:-1}"
S="${TMPDIR:-/tmp}/verify-bpc-$$"
mkdir -p "$S"

echo "=== driver in memory ==="
head -1 /proc/driver/nvidia/version | sed 's/^/  /'

echo
echo "=== is the patch applied? ==="
# Look only at the DKMS tree of the driver version that is installed (falling back to the one that
# is running). A glob over /usr/src/nvidia-* would accept a patched leftover tree of ANOTHER
# version as proof (docs/153).
NV_VER="$(dpkg-query -W -f='${Version}' nvidia-kernel-open-dkms 2>/dev/null | sed 's/^[0-9]*://; s/-[^-]*$//')"
[ -n "$NV_VER" ] || NV_VER="$(sed -n 's/^NVRM version:.*[[:space:]]\([0-9][0-9]*\.[0-9][0-9.]*\)[[:space:]][[:space:]]*Release Build.*/\1/p' /proc/driver/nvidia/version 2>/dev/null | head -1)"
NV_SRC="/usr/src/nvidia-$NV_VER"
if [ -z "$NV_VER" ] || [ ! -f "$NV_SRC/dkms.conf" ]; then
    echo "  !! cannot find the DKMS tree of the installed NVIDIA driver (version '${NV_VER:-unknown}')."
    exit 1
fi
echo "  checking $NV_SRC"
if grep -q "digital.bpc != 0" "$NV_SRC/src/nvidia-modeset/src/nvkms-dpy.c" 2>/dev/null; then
    echo "  YES, edited directly in the source tree (the 'bpc != 0' guard of nvkms-dpy.c)"
elif grep -q "0004-nvkms-do-not-clamp-to-6bpc" "$NV_SRC/dkms.conf" 2>/dev/null; then
    echo "  YES, via PATCH[] in dkms.conf (the source tree is kept clean on purpose -"
    echo "  DKMS applies it to a copy at build time, see docs/13-bug-6bpc.md)"
    echo "  (this only proves the build is CONFIGURED to apply it: scripts/verify-patched-nvidia.sh"
    echo "  checks the module that is actually installed and loaded)"
else
    echo "  !! NO -- the patch is not present through any path. Run"
    echo "  scripts/install-patched-nvidia.sh (or bootstrap-lab.sh patch-nv) first."
    exit 1
fi

# The repro is built fresh each time: the scratchpad gets wiped on every reboot.
BUILD="$S/build"; mkdir -p "$BUILD"
XML=/usr/share/wayland-protocols/staging/drm-lease/drm-lease-v1.xml
wayland-scanner client-header "$XML" "$BUILD/drm-lease-v1-client-protocol.h" || exit 1
wayland-scanner private-code  "$XML" "$BUILD/drm-lease-v1-protocol.c" || exit 1
gcc -O2 -o "$BUILD/hmd-vk" scripts/hmd-vk.c "$BUILD/drm-lease-v1-protocol.c" -I"$BUILD" \
    $(pkg-config --cflags --libs wayland-client vulkan) || exit 1

echo
echo "=== waking up the panel (the connector appears a few seconds later) ==="
./scripts/panel.py activate >/dev/null 2>&1
# Wait for the G2 panel to appear on whatever DRM connector it lands on (auto-detected
# by EDID fingerprint). Do NOT trust a connector name printed in a comment: this one
# has already gone DP-1 -> DP-3 -> DP-1. scripts/hmd-connector.sh resolves it live.
HMD_CONN=""
for i in $(seq 1 8); do
    sleep 3
    HMD_CONN="$(./scripts/hmd-connector.sh 2>/dev/null)" && { echo "  G2 panel up on $HMD_CONN at $((i*3))s"; break; }
done
[ -n "$HMD_CONN" ] || {
    echo "  !! the G2 panel connector never showed up. Check the USB (all five, cap. 00)."; exit 1; }

ID=$(./scripts/testlog.py open "post-patch-0004 mode $MODE" "verify byte18 06->08 and panel at 90Hz")
echo
echo "=== TEST $ID: listening to the headset and presenting ==="
setsid nohup python3 -u ./scripts/panel-status.py 90 > "$S/status.txt" 2>&1 < /dev/null & disown
sleep 2
# HMD_VK_SOLID=1 is mandatory here: this script prints "PUT ON THE HEADSET AND LOOK",
# and hmd-vk's default pattern alternates colour every frame -- a ~30 Hz strobe at
# 90 fps that is indistinguishable from panel flicker to the naked eye. It produced
# false confirmations on 2026-08-06 (docs/19) and again on 2026-09-06 (docs/112).
HMD_VK_SOLID=1 setsid nohup "$BUILD/hmd-vk" native "$MODE" 0 > "$S/vk.log" 2>&1 < /dev/null & disown

VK_PID=$!
sleep 25
grep -E "NATIVE mode|fps presented" "$S/vk.log" | tail -2 | sed 's/^/  /'
VK_DEAD=0
kill -0 "$VK_PID" 2>/dev/null || { VK_DEAD=1; echo "  !! hmd-vk is not running any more; last lines of $S/vk.log:"; tail -5 "$S/vk.log" | sed 's/^/     /'; }

echo
echo "=== what the headset reports ==="
# Exit status of the verdict: 0 = byte 18 reads 8, 1 = still 6, 2 = nothing conclusive.
# post-update-verify.sh gates on this script's exit status, so only 0 may pass.
VERDICT=0
python3 - "$S/status.txt" <<'PY' || VERDICT=$?
import sys
rows=[]
for line in open(sys.argv[1]):
    if "DEVICE_STATUS" not in line: continue
    b=[int(x,16) for x in line.split("len=")[1].split(" ",1)[1].strip().split()]
    if len(b)>=23: rows.append(b)
if not rows:
    print("  (no DEVICE_STATUS messages captured -- cannot confirm the bpc)"); sys.exit(2)
for b in rows:
    ht=b[19]|(b[20]<<8); vt=b[21]|(b[22]<<8)
    print(f"  refresh={b[5]:<4} htotal={ht:<6} vtotal={vt:<6} bpc(byte18)={b[18]}  backlight(b1)={b[1]}")
bpc=[b[18] for b in rows if b[5]>0]
print()
if any(v==8 for v in bpc):
    print("  >>> THE PATCH WORKED: the headset reports 8 bits per component.")
elif any(v==6 for v in bpc):
    print("  >>> byte 18 is STILL at 6. Either the patch never reached the module, or there's another clamp.")
    sys.exit(1)
else:
    print(f"  >>> byte 18 values seen: {sorted(set(bpc))}")
    sys.exit(2)
PY

echo
echo "  The run keeps going indefinitely. PUT ON THE HEADSET AND LOOK."
echo "  Close with:  ./scripts/testlog.py close $ID \"what you saw\""
echo "  Kill with:  kill \$(pgrep -f 'hmd-vk')"
echo "  raw output in: $S"

[ "$VK_DEAD" = 1 ] && [ "$VERDICT" = 0 ] && VERDICT=2
[ "$VERDICT" = 0 ] || echo "  !! verify-bpc: NOT confirmed (status $VERDICT)"
exit "$VERDICT"
