#!/bin/bash
# Run BEFORE `apt upgrade`. Records the current known-good state and flags loudly if the
# pending upgrade queue touches the kernel or NVIDIA/EGL packages -- that's the signal to
# read docs/24-safe-system-updates.md before continuing, not just upgrading on autopilot.
#
#   ./scripts/pre-update-check.sh

set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== current kernel ==="
uname -r

echo
echo "=== nvidia driver package + DKMS status ==="
dpkg -l nvidia-kernel-open-dkms 2>/dev/null | grep -E "^ii" | awk '{print "  " $2, $3}'
DKMS_BIN="/usr/sbin/dkms"
[ -x "$DKMS_BIN" ] || DKMS_BIN="dkms"
"$DKMS_BIN" status 2>&1 | sed 's/^/  /'

# The driver that is installed NOW, not whatever else is under /var/lib/dkms/nvidia. A pinned
# driver never shows up in 'apt list --upgradable' (see the end of this script): it changes
# through an explicit 'apt install nvidia-driver-pinning-<ver>', which unpacks a fresh stock
# dkms.conf without the PATCH[] lines. That is how the patches were lost on 2026-11-18.
NV_VER=$(dpkg-query -W -f='${Version}' nvidia-kernel-open-dkms 2>/dev/null | sed 's/^[0-9]*://; s/-[^-]*$//')
NV_RUN=$(sed -n 's/^NVRM version:.*[[:space:]]\([0-9][0-9]*\.[0-9][0-9.]*\)[[:space:]][[:space:]]*Release Build.*/\1/p' /proc/driver/nvidia/version 2>/dev/null | head -1)

echo
echo "=== driver version: installed package vs running module ==="
echo "  installed: ${NV_VER:-none}    running: ${NV_RUN:-none}"
if [ -n "$NV_VER" ] && [ -n "$NV_RUN" ] && [ "$NV_VER" != "$NV_RUN" ]; then
    echo "  !! the installed driver differs from the running one (installed but not rebooted yet?)."
fi

echo
echo "=== nvidia-patch-guard.sh: PATCH[] lines in dkms.conf + build logs of the installed version ==="
if [ -f "$HERE/nvidia-patch-guard.sh" ]; then
    bash "$HERE/nvidia-patch-guard.sh" 2>&1 | sed 's/^/  /'
    case ${PIPESTATUS[0]} in
        0) ;;
        1) echo "  !! patches are missing: fix with 'sudo scripts/install-patched-nvidia.sh' before relying on this machine." ;;
        *) echo "  !! the guard could not tell (see above)." ;;
    esac
else
    echo "  (scripts/nvidia-patch-guard.sh not present; skipped)"
fi

echo
echo "=== are the expected patches applied in the CURRENT build log? ==="
# Only the build of the installed version for the RUNNING kernel. The old
# 'find /var/lib/dkms/nvidia -iname make.log | sort | tail -1' picked the lexicographically last
# log of ANY version and kernel ('595.71.05' sorts after '595.112.07', '6.12.9' after '6.12.111'),
# so it could report the log of a driver that is no longer installed.
LOG=$(ls "/var/lib/dkms/nvidia/${NV_VER:-__none__}/$(uname -r)"/*/log/make.log 2>/dev/null | head -1)
if [ -z "$LOG" ]; then
    echo "  !! No DKMS build log for nvidia/${NV_VER:-?} on $(uname -r) -- can't confirm patch state."
else
    echo "  log: $LOG"
    OK=1
    # The patches this machine should have: the set chosen with install-patched-nvidia.sh ONLY=..., else all four.
    PATCH_SET="$(grep -E '^[0-9]{4}-.*\.patch$' /var/lib/reverb-g2/nvidia-patches 2>/dev/null)"
    [ -n "$PATCH_SET" ] || PATCH_SET="0001-nvkms-VESA-DisplayID-DSC-VSDB-spec-correctness-fixes.patch
0002-nvkms-nvidia-drm-enable-Wayland-DRM-lease-of-VR-HMDs.patch
0003-dp-force-maximum-link-config-for-the-HP-Reverb-G2-ED.patch
0004-nvkms-do-not-clamp-to-6bpc-when-EDID-leaves-color-de.patch"
    for p in $PATCH_SET; do
        if grep -q "Applying patch $p" "$LOG"; then
            echo "  OK: $p"
        else
            echo "  !! MISSING: $p"
            OK=0
        fi
    done
    [ "$OK" = 1 ] && echo "  All 4 patches confirmed applied in the current build." \
                  || echo "  !! Not all patches confirmed -- don't trust this as a known-good baseline."
fi

echo
echo "=== package integrity (dpkg -V), non-conffile drift only ==="
# Catches files dpkg believes are installed but that are missing/corrupted on disk --
# this is NOT the same class of problem apt upgrade solves; it's silent drift that apt
# never notices because dpkg's own bookkeeping still says everything is fine. Found for
# real on 2026-08-25 (docs/73-nvidia-symlink-drift.md): four NVIDIA-owned symlinks
# (libglxserver_nvidia.so, libnvcuvid.so[.1], libcuda.so, libvdpau_nvidia.so.1) had been
# deleted from disk while dpkg still listed them as present -- Xorg's GLX and NVDEC/VDPAU
# decode were both broken with zero trace in apt/dpkg's own state until this ran.
DRIFT=$(dpkg -V 2>&1 | grep -v '^..5?????? c ' | grep -v '^????????? c ')
if [ -z "$DRIFT" ]; then
    echo "  OK: no non-conffile drift found."
else
    echo "$DRIFT" | sed 's/^/  /'
    echo "  !! Files above are owned by a package per dpkg but missing/corrupted on disk."
    echo "     'missing' entries: find the owner with 'dpkg -S <path>' and"
    echo "     'apt-get install --reinstall <pkg>'. See docs/73-nvidia-symlink-drift.md."
fi

echo
echo "=== rollback kernel readiness ==="
CURRENT=$(uname -r)
OTHER=$(dpkg -l 'linux-image-6.*-amd64' 2>/dev/null | awk '/^ii/{print $2}' | sed 's/linux-image-//' | grep -v "^$CURRENT\$")
if [ -z "$OTHER" ]; then
    echo "  Only one kernel installed -- no rollback kernel exists at all."
    echo "  -> See docs/24-safe-system-updates.md, 'Keep the rollback kernel actually working', before relying on a rollback."
else
    for k in $OTHER; do
        if "$DKMS_BIN" status 2>/dev/null | grep -q "$k"; then
            echo "  OK: $k has a DKMS build ready (real rollback available)."
        else
            echo "  !! $k is installed but has NO DKMS build -- rebooting into it would leave"
            echo "     you without an NVIDIA driver. See docs/24, 'Keep the rollback kernel actually working'."
        fi
    done
fi

echo
echo "=== pending upgrades ==="
PENDING=$(apt list --upgradable 2>/dev/null | tail -n +2)
if [ -z "$PENDING" ]; then
    echo "  Nothing pending."
else
    echo "$PENDING" | sed 's/^/  /'
    echo
    if echo "$PENDING" | grep -qiE "^linux-(image|headers|libc-dev)|nvidia|libegl-nvidia"; then
        echo "  !! This upgrade touches the kernel and/or NVIDIA/EGL packages."
        echo "     Read docs/24-safe-system-updates.md before running 'apt upgrade' --"
        echo "     this is not a routine update, run post-update-verify.sh after rebooting."
    else
        echo "  None of this touches the kernel or NVIDIA/EGL -- routine, safe to upgrade anytime."
    fi
fi
echo
echo "  NOTE: a pinned NVIDIA driver (/etc/apt/preferences.d/nvidia-driver-pin) never shows up above:"
echo "  a new one arrives through an explicit 'apt install nvidia-driver-pinning-<ver>'. After one of"
echo "  those, run scripts/post-update-verify.sh and expect scripts/install-patched-nvidia.sh to be needed."
