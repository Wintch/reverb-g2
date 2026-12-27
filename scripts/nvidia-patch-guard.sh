#!/bin/bash
# nvidia-patch-guard.sh - warn when the reverb-g2 NVIDIA patches are missing from the DKMS build
# of the INSTALLED driver. Warn-only: it never edits, rebuilds or installs anything.
#
#   ./scripts/nvidia-patch-guard.sh            manual use, as any user
#
# Exit status: 0 = patched, 1 = patches missing, 2 = cannot tell.
#
# Why: the patches reach the driver only through PATCH[] lines in
# /usr/src/nvidia-<ver>/dkms.conf, a file that belongs to the nvidia-kernel-open-dkms package.
# 'apt install nvidia-driver-pinning-595.112.07' (2026-11-18) unpacked a fresh stock tree, DKMS
# rebuilt it, and nothing complained for three weeks. The other checks (pre-update-check.sh,
# post-update-verify.sh, sanity-check.sh) only run when someone runs them; this one can be
# hooked to every apt/dpkg transaction.
#
# What it checks, for the version of the package that is installed NOW:
#   1. dkms.conf of /usr/src/nvidia-<ver> has a PATCH[] line for every patch. Without it every
#      future build is stock, whatever the logs of older builds say.
#   2. the make.log of the build for the running kernel and for the newest installed kernel (the
#      one that boots next) shows 'Applying patch <name>' for every patch. Only logs of the
#      CURRENT version are read: a log of another version's directory proves nothing.
#   Builds for other, older kernels (a rollback kernel is deliberately left stock by
#   install-patched-nvidia.sh) are reported as a NOTE and do not change the exit status, unless
#   GUARD_STRICT_ALL=1.
#
# Manual install of the apt hook (as root, only if you want it; nothing installs it for you):
#   install -m 0755 scripts/nvidia-patch-guard.sh /usr/local/sbin/reverb-g2-nvidia-guard
#   install -m 0644 scripts/apt/99reverb-g2-nvidia-guard.conf /etc/apt/apt.conf.d/99reverb-g2-nvidia-guard
# Remove it with: rm /usr/local/sbin/reverb-g2-nvidia-guard /etc/apt/apt.conf.d/99reverb-g2-nvidia-guard
# When run as root (the apt hook) a warning is also written to syslog and to a marker file,
# /var/lib/reverb-g2/nvidia-patch-missing, which is removed again once everything is patched.
#
# Test hooks (all optional; they let the guard run against a fake tree):
#   GUARD_PKGVER=<ver>        driver version (default: installed nvidia-kernel-open-dkms)
#   GUARD_USR_SRC=<dir>       default /usr/src
#   GUARD_DKMS_DIR=<dir>      default /var/lib/dkms
#   GUARD_MODULES_DIR=<dir>   default /lib/modules (kernels listed there are "installed")
#   GUARD_RUNNING_KERNEL=<k>  default uname -r
#   GUARD_MARK=<file>         marker file (default /var/lib/reverb-g2/nvidia-patch-missing)
#   GUARD_SET_FILE=<file>     the chosen set (default /var/lib/reverb-g2/nvidia-patches)
#   GUARD_RECORD=1            write syslog + marker even when not root

set -u

# The patch series (patches/nvidia). Keep in sync with the files there.
NEED=(0001-nvkms-VESA-DisplayID-DSC-VSDB-spec-correctness-fixes.patch
      0002-nvkms-nvidia-drm-enable-Wayland-DRM-lease-of-VR-HMDs.patch
      0003-dp-force-maximum-link-config-for-the-HP-Reverb-G2-ED.patch
      0004-nvkms-do-not-clamp-to-6bpc-when-EDID-leaves-color-de.patch)

# install-patched-nvidia.sh ONLY=... records a reduced set (0004 alone is enough for 90 Hz on X11): expect that one.
SET_FILE="${GUARD_SET_FILE:-/var/lib/reverb-g2/nvidia-patches}"
if [ -r "$SET_FILE" ]; then
	mapfile -t CHOSEN < <(grep -E '^[0-9]{4}-.*\.patch$' "$SET_FILE")
	[ "${#CHOSEN[@]}" -eq 0 ] || NEED=("${CHOSEN[@]}")
fi

USR_SRC="${GUARD_USR_SRC:-/usr/src}"
DKMS_DIR="${GUARD_DKMS_DIR:-/var/lib/dkms}"
MOD_DIR="${GUARD_MODULES_DIR:-/lib/modules}"
RUNNING="${GUARD_RUNNING_KERNEL:-$(uname -r)}"
MARK="${GUARD_MARK:-/var/lib/reverb-g2/nvidia-patch-missing}"
TAG="nvidia-patch-guard"

PKGVER="${GUARD_PKGVER:-}"
if [ -z "$PKGVER" ]; then
	raw="$(dpkg-query -W -f='${db:Status-Abbrev}|${Version}' nvidia-kernel-open-dkms 2>/dev/null || true)"
	[ "${raw%%|*}" = "ii " ] && PKGVER="$(printf '%s' "${raw#*|}" | sed 's/^[0-9]*://; s/-[^-]*$//')"
fi
[ -n "$PKGVER" ] || { echo "$TAG: nvidia-kernel-open-dkms is not installed, nothing to check" >&2; exit 2; }

SRC="$USR_SRC/nvidia-$PKGVER"
[ -f "$SRC/dkms.conf" ] || { echo "$TAG: $SRC/dkms.conf not found, cannot tell" >&2; exit 2; }
NAME="$(sed -n 's/^PACKAGE_NAME="\(.*\)"/\1/p' "$SRC/dkms.conf" | head -1)"
NAME="${NAME:-nvidia}"
LOGDIR="$DKMS_DIR/$NAME/$PKGVER"

missing=()   # these decide the exit status
notes=()     # older kernels: informational unless GUARD_STRICT_ALL=1

noline=()
for p in "${NEED[@]}"; do
	grep '^[[:space:]]*PATCH\[' "$SRC/dkms.conf" | grep -qF "\"$p\"" || noline+=("$p")
done
[ "${#noline[@]}" -eq 0 ] || missing+=("$SRC/dkms.conf has no PATCH[] line for ${#noline[@]} of ${#NEED[@]} patches (first: ${noline[0]})")

# Newest installed kernel = the one that boots next.
NEWEST="$(ls "$MOD_DIR" 2>/dev/null | sort -V | tail -1)"
nlogs=0
seen_running=0; seen_newest=0
for log in "$LOGDIR"/*/*/log/make.log; do
	[ -f "$log" ] || continue
	k="$(basename "$(dirname "$(dirname "$(dirname "$log")")")")"
	[ -d "$MOD_DIR/$k" ] || continue          # kernel no longer installed
	nlogs=$((nlogs + 1))
	[ "$k" = "$RUNNING" ] && seen_running=1
	[ "$k" = "$NEWEST" ] && seen_newest=1
	absent=()
	for p in "${NEED[@]}"; do
		grep -qF "Applying patch $p" "$log" 2>/dev/null || absent+=("$p")
	done
	# A build that applied the patches but then failed leaves no usable module: its log carries a
	# non-zero '# exit code', or no zero one at all.
	if grep -qE '^# exit code: [1-9]' "$log" 2>/dev/null || ! grep -q '^# exit code: 0$' "$log" 2>/dev/null; then
		msg="$k: the build log of $PKGVER does not end in a successful build ('# exit code: 0' missing or a non-zero exit code present)"
		if [ "$k" = "$RUNNING" ] || [ "$k" = "$NEWEST" ] || [ "${GUARD_STRICT_ALL:-0}" = 1 ]; then missing+=("$msg"); else notes+=("$msg"); fi
	fi
	[ "${#absent[@]}" -gt 0 ] || continue
	msg="$k: the build log of $PKGVER has no 'Applying patch' line for ${#absent[@]} of ${#NEED[@]} patches (first: ${absent[0]})"
	if [ "$k" = "$RUNNING" ] || [ "$k" = "$NEWEST" ] || [ "${GUARD_STRICT_ALL:-0}" = 1 ]; then
		missing+=("$msg")
	else
		notes+=("$msg")
	fi
done

# Record (syslog + marker) only for root, i.e. the apt hook, so a manual run stays quiet.
record() {
	[ "$(id -u)" = 0 ] || [ "${GUARD_RECORD:-0}" = 1 ] || return 0
	logger -t "$TAG" -p user.warning "$1" 2>/dev/null
	mkdir -p "$(dirname "$MARK")" 2>/dev/null && { date -Is; printf '%s\n' "${missing[@]}"; } > "$MARK" 2>/dev/null
	return 0
}

if [ "${#notes[@]}" -gt 0 ]; then
	echo "$TAG: NOTE: the build for ${#notes[@]} older kernel(s) is stock (fine for a deliberate stock fallback, but check its initrd too, docs/153; ALL_KERNELS=1 scripts/install-patched-nvidia.sh patches them): ${notes[*]}" >&2
fi

# Nothing proven wrong, but the running or the newest kernel has no build log of this version at
# all: the claim "patched" would rest on dkms.conf alone, so say so instead of reporting OK.
if [ "${#missing[@]}" -eq 0 ]; then
	unseen=()
	[ "$seen_running" = 1 ] || unseen+=("running kernel ${RUNNING:-?}")
	[ "$seen_newest" = 1 ] || unseen+=("newest kernel ${NEWEST:-?}")
	if [ "${#unseen[@]}" -gt 0 ]; then
		echo "$TAG: CANNOT TELL: dkms.conf lists all ${#NEED[@]} patches, but there is no DKMS build log of NVIDIA $PKGVER for the ${unseen[*]}; nothing shows the patches were actually built. Check 'dkms status' and rebuild if needed." >&2
		exit 2
	fi
fi

if [ "${#missing[@]}" -eq 0 ]; then
	{ [ "$(id -u)" = 0 ] || [ "${GUARD_RECORD:-0}" = 1 ]; } && rm -f "$MARK" 2>/dev/null
	echo "$TAG: OK, all ${#NEED[@]} reverb-g2 patches are in the NVIDIA $PKGVER DKMS config and in the build log of the running and the newest kernel ($nlogs log(s) of this version; running $RUNNING, newest ${NEWEST:-?})"
	exit 0
fi

msg="NVIDIA $PKGVER DKMS build lacks reverb-g2 patches it should have (${#NEED[@]} expected; without them no 90 Hz or no HMD lease after the next reboot onto it). Fix: sudo scripts/install-patched-nvidia.sh"
echo "$TAG: $msg" >&2
shown=0
for m in "${missing[@]}"; do
	echo "$TAG:   - $m" >&2
	shown=$((shown + 1))
	[ "$shown" -ge 8 ] && { echo "$TAG:   - (+$((${#missing[@]} - shown)) more)" >&2; break; }
done
record "$msg: ${missing[0]} (+$((${#missing[@]} - 1)) more)"
exit 1
