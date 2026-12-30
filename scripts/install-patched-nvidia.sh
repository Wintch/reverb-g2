#!/bin/bash
# install-patched-nvidia.sh - (re)apply the reverb-g2 NVIDIA patches (patches/nvidia/000*.patch)
# on top of the DKMS tree of the INSTALLED nvidia-kernel-open-dkms package and install the
# rebuilt modules for the running kernel.
#
#   sudo ./scripts/install-patched-nvidia.sh            do it (needs root, never calls sudo itself)
#   ./scripts/install-patched-nvidia.sh --check         every NON-mutating step, no root needed
#
# Why this exists. The patches reach the driver only through PATCH[] lines in
# /usr/src/nvidia-<ver>/dkms.conf. That file belongs to the nvidia-kernel-open-dkms package, so
# any apt action that unpacks a fresh copy of the package (a driver bump, a reinstall) brings
# back a stock dkms.conf without PATCH[] lines, DKMS rebuilds a stock module, and the stock
# 'bpc < 8' clamp comes back: no 90 Hz on the G2, no Wayland DRM lease for the HMD. This happened
# on 2026-11-18 (595.71.05 -> 595.112.07) and was noticed three weeks later. 'bootstrap-lab.sh
# patch-nv' runs this script on a first install; run it by hand after a driver bump. scripts/nvidia-patch-guard.sh warns when the patches are missing.
#
# Version: detected from the installed nvidia-kernel-open-dkms package. Nothing is hard-coded to
# one driver build: the safety net is the dry run of every patch against the tree that is
# actually installed, and the check of the build log afterwards.
#
# Safety properties:
#   * refuses unless root (--check excepted), and refuses if the RUNNING nvidia module and the
#     installed dkms package are not the same version (a reboot is pending or something is
#     wrong; override with ALLOW_RUNNING_MISMATCH=1 if you know what you are doing)
#   * dry-runs each patch on the pristine tree AND all of them in order on a throw-away copy (that
#     is what DKMS does at build time); only then copies them into the DKMS tree
#   * dkms.conf gets PATCH[0..n] only when it has none (backup kept), so re-running is harmless; if
#     the build then fails or is interrupted, dkms.conf and patches/ are put back as they were, so
#     that a later automatic DKMS build does not pick up patches that never passed here
#   * refuses when dkms.conf lists a different set of patches than PATCH_DIR, more or fewer
#     (RESET_PATCHES=1 replaces the list)
#   * 'dkms build' first; 'dkms install' only if the build succeeded AND its make.log shows an
#     'Applying patch' line for every patch AND '# exit code: 0'. A failed build leaves the
#     installed module untouched.
#   * runs update-initramfs: the nvidia modules are listed in /etc/initramfs-tools/modules on the
#     lab machines, so the initrd carries its own copy and would load the stale module at boot
#   * never reboots, never unloads or loads a module, never touches services
#   * already patched (dkms.conf + a good build log + an installed module for every target
#     kernel that is the file DKMS built, patch files identical to the repo's): says so and exits 0.
#     The only thing it may change then is an initrd that still carries another module
#
# Environment (all optional):
#   NV_VER=<ver>              driver version (default: installed nvidia-kernel-open-dkms; with
#                             this set the package-version check is skipped)
#   PATCH_DIR=<dir>           where the patch files are (default: patches/nvidia of this repo)
#   ONLY="0004"               use only these patch numbers. The set is remembered in
#                             /var/lib/reverb-g2/nvidia-patches: later runs (after a driver bump) and
#                             the checking scripts use it too. ONLY=all goes back to every patch.
#   PATCH_SHA256SUMS=<file>   strict mode: 'sha256sum -c' this file (paths relative to PATCH_DIR)
#                             before anything else. Without it the sha256 of the files used is
#                             printed so you can compare it with what you reviewed.
#   ALL_KERNELS=1             also build+install for every other installed kernel that has
#                             headers (default: only the running kernel; the rollback kernel
#                             stays stock)
#   RESET_PATCHES=1           dkms.conf lists other reverb-g2 patches than PATCH_DIR: replace the list
#   FORCE=1                   rebuild and reinstall even if everything already looks patched
#   ALLOW_RUNNING_MISMATCH=1  proceed when the running module is not the installed version
#   TMPDIR=<dir>              scratch for the dry run (~130 MB; default /var/tmp, then /tmp)
#   NV_USR_SRC=<dir>          test hook: look for nvidia-<ver>/ here instead of /usr/src (use it
#                             only with --check; a real run would still write into it)
#
# Exit status: 0 ok / already patched, 1 refused or failed. --check exits 1 on anything that
# would make the real run refuse or fail.

set -u
set -o pipefail

HERE="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
REPO_DIR="$(cd "$HERE/.." && pwd)"
KVER="$(uname -r)"
ARCH="$(uname -m)"
DKMS_BIN="/usr/sbin/dkms"
[ -x "$DKMS_BIN" ] || DKMS_BIN="$(command -v dkms || true)"

CHECK=0
case "${1:-}" in
	--check) CHECK=1 ;;
	"") ;;
	-h|--help) sed -n '2,/^$/{/^#/s/^# \{0,1\}//p}' "$0"; exit 0 ;;
	*) echo "unknown argument '$1' (try --help)" >&2; exit 1 ;;
esac

if [ "$CHECK" = 1 ]; then TAG="CHECK FAILED"; else TAG="ABORT"; fi
die() { echo "$TAG: $*" >&2; exit 1; }
note() { echo "### $*"; }

# --- 0. Preconditions ------------------------------------------------------------------
if [ "$CHECK" = 0 ]; then
	[ "$(id -u)" = "0" ] || die "must run as root (sudo $0). The script never calls sudo itself. '--check' needs no root."
	[ -n "$DKMS_BIN" ] && [ -x "$DKMS_BIN" ] || die "dkms not found"
fi

# Running module version, from the kernel (readable by any user).
RUN_VER="$(sed -n 's/^NVRM version:.*[[:space:]]\([0-9][0-9]*\.[0-9][0-9.]*\)[[:space:]][[:space:]]*Release Build.*/\1/p' /proc/driver/nvidia/version 2>/dev/null | head -1)"

# Installed package version (epoch and Debian revision stripped); only a fully installed package counts.
PKG_RAW="$(dpkg-query -W -f='${db:Status-Abbrev}|${Version}' nvidia-kernel-open-dkms 2>/dev/null || true)"
PKG_VER=""
[ "${PKG_RAW%%|*}" = "ii " ] && PKG_VER="$(printf '%s' "${PKG_RAW#*|}" | sed 's/^[0-9]*://; s/-[^-]*$//')"

if [ -n "${NV_VER:-}" ]; then
	NV_FROM="NV_VER override"
else
	[ -n "$PKG_VER" ] || die "nvidia-kernel-open-dkms is not installed (dpkg says '${PKG_RAW:-nothing}'); install the driver first (scripts/bootstrap-lab.sh nvidia) or set NV_VER=<version> for a DKMS tree that did not come from the package"
	NV_VER="$PKG_VER"
	NV_FROM="installed package"
fi
SRC="${NV_USR_SRC:-/usr/src}/nvidia-${NV_VER}"

if [ -z "$RUN_VER" ]; then
	[ "${ALLOW_RUNNING_MISMATCH:-0}" = 1 ] || die "no NVIDIA module loaded (/proc/driver/nvidia/version unreadable). Refusing: this script expects the driver to be running so a version mismatch is visible (ALLOW_RUNNING_MISMATCH=1 overrides)."
elif [ "$RUN_VER" != "$NV_VER" ]; then
	[ "${ALLOW_RUNNING_MISMATCH:-0}" = 1 ] || die "the running NVIDIA module is $RUN_VER but the DKMS tree is $NV_VER ($NV_FROM). A reboot is probably pending; reboot first, or set ALLOW_RUNNING_MISMATCH=1 to patch the new version before that reboot."
fi
[ -f "$SRC/dkms.conf" ] || die "$SRC/dkms.conf missing"
grep -q "^PACKAGE_VERSION=\"$NV_VER\"" "$SRC/dkms.conf" || die "$SRC/dkms.conf does not declare PACKAGE_VERSION=$NV_VER"
DKMS_NAME="$(sed -n 's/^PACKAGE_NAME="\(.*\)"/\1/p' "$SRC/dkms.conf" | head -1)"
DKMS_NAME="${DKMS_NAME:-nvidia}"
[ -e "/lib/modules/$KVER/build/Makefile" ] || die "no kernel headers for $KVER (/lib/modules/$KVER/build)"
command -v patch >/dev/null 2>&1 || die "'patch' not found"

PATCH_DIR="${PATCH_DIR:-$REPO_DIR/patches/nvidia}"
[ -d "$PATCH_DIR" ] || die "PATCH_DIR $PATCH_DIR does not exist (set PATCH_DIR=<dir with the .patch files>)"
PATCHES=()
for f in "$PATCH_DIR"/[0-9][0-9][0-9][0-9]-*.patch; do
	[ -f "$f" ] && PATCHES+=("$(basename "$f")")
done
[ "${#PATCHES[@]}" -gt 0 ] || die "no NNNN-*.patch files in $PATCH_DIR"
SET_FILE="${NV_SET_FILE:-/var/lib/reverb-g2/nvidia-patches}"
ALL_COUNT="${#PATCHES[@]}"
if [ -z "${ONLY:-}" ] && [ -s "$SET_FILE" ]; then
	ONLY="$(sed -n 's/^\([0-9]\{4\}\)-.*\.patch$/\1/p' "$SET_FILE" | paste -sd' ')"
	[ -z "$ONLY" ] || note "Using the set chosen earlier ($SET_FILE): $ONLY (ONLY=all for every patch)"
fi
if [ -n "${ONLY:-}" ] && [ "$ONLY" != all ]; then
	PATCHES=()
	for n in $ONLY; do
		f="$(ls "$PATCH_DIR/$n"-*.patch 2>/dev/null | head -1)"
		[ -n "$f" ] || die "no patch number $n in $PATCH_DIR"
		PATCHES+=("$(basename "$f")")
	done
fi

note "NVIDIA $NV_VER ($NV_FROM), running module ${RUN_VER:-none}, kernel $KVER, ${#PATCHES[@]} patches from $PATCH_DIR"

# --- 1. Patch files: list them with their sha256 (strict mode: verify against a list) ----
if [ -n "${PATCH_SHA256SUMS:-}" ]; then
	[ -f "$PATCH_SHA256SUMS" ] || die "PATCH_SHA256SUMS $PATCH_SHA256SUMS not found"
	( cd "$PATCH_DIR" && sha256sum -c --quiet "$(readlink -f "$PATCH_SHA256SUMS")" ) \
		|| die "strict mode: the patch files do not match $PATCH_SHA256SUMS"
	echo "    strict mode: sha256 of the patch files matches $PATCH_SHA256SUMS"
fi
for p in "${PATCHES[@]}"; do
	echo "    sha256 $(sha256sum "$PATCH_DIR/$p" | cut -d' ' -f1)  $p"
done

# --- 2. Is it already done? -------------------------------------------------------------
KERNELS=("$KVER")
if [ "${ALL_KERNELS:-0}" = "1" ] && [ -n "$DKMS_BIN" ]; then
	while read -r k; do
		[ -n "$k" ] && [ "$k" != "$KVER" ] && [ -e "/lib/modules/$k/build/Makefile" ] && KERNELS+=("$k")
	done < <("$DKMS_BIN" status "$DKMS_NAME/$NV_VER" 2>/dev/null | sed -n 's/^[^,]*, \([^,]*\), [^:]*: installed.*/\1/p')
fi

make_log() { echo "/var/lib/dkms/$DKMS_NAME/$NV_VER/$1/$ARCH/log/make.log"; }
log_ok() {   # $1 = kernel: 0 if its make.log shows every patch applied and exit code 0
	local log p; log="$(make_log "$1")"
	[ -r "$log" ] || return 1
	for p in "${PATCHES[@]}"; do grep -qF "Applying patch $p" "$log" || return 1; done
	grep -q '^# exit code: 0$' "$log"
}
dkms_installed() {   # $1 = kernel
	[ -n "$DKMS_BIN" ] || return 1
	"$DKMS_BIN" status 2>/dev/null | grep -F "$1" | grep -F "$NV_VER" | grep -q ': installed'
}
conf_list() { sed -n 's/^[[:space:]]*PATCH\[[0-9]*\]="\{0,1\}\([^"]*\)"\{0,1\}[[:space:]]*$/\1/p' "$SRC/dkms.conf"; }
conf_complete() {   # dkms.conf lists exactly these patches: no more, no fewer
	[ "$(conf_list | sort)" = "$(printf '%s\n' "${PATCHES[@]}" | sort)" ]
}
installed_is_built() {   # $1 = kernel: a run cut between build and install leaves a good log and the OLD module
	local b i n=0
	for b in "/var/lib/dkms/$DKMS_NAME/$NV_VER/$1/$ARCH/module/"*.ko*; do
		[ -f "$b" ] || continue
		i="/lib/modules/$1/updates/dkms/$(basename "$b")"
		cmp -s "$b" "$i" || { echo "    $i is not the module DKMS built" >&2; return 1; }
		n=$((n + 1))
	done
	[ "$n" -gt 0 ]
}
conf_count() { grep -c '^[[:space:]]*PATCH\[' "$SRC/dkms.conf"; }
patches_current() {   # the copies DKMS will use are byte-identical to PATCH_DIR's
	local p
	for p in "${PATCHES[@]}"; do cmp -s "$PATCH_DIR/$p" "$SRC/patches/$p" || return 1; done
}

ALREADY=0
if conf_complete && patches_current; then
	ALREADY=1
	for k in "${KERNELS[@]}"; do
		log_ok "$k" && dkms_installed "$k" && installed_is_built "$k" || { ALREADY=0; break; }
	done
fi

if [ "$ALREADY" = 1 ] && [ "$CHECK" = 0 ] && [ "${FORCE:-0}" != 1 ]; then
	note "Already patched: dkms.conf lists all ${#PATCHES[@]} patches, the DKMS copies match $PATCH_DIR, and every target kernel (${KERNELS[*]}) has a good build installed. Nothing to do (FORCE=1 rebuilds anyway)."
	# A run cut after `dkms install` leaves the old module in the initrd, which is the one that boots.
	# Captured first: verify exits 1 in exactly this case, which with pipefail would hide the match.
	SEEN="$(TMPDIR="${TMPDIR:-/var/tmp}" bash "$HERE/verify-patched-nvidia.sh" 2>/dev/null)"
	if grep -q 'initrd copy DIFFERS' <<< "$SEEN"; then
		note "The initrd still has another module: update-initramfs -u -k $KVER"
		update-initramfs -u -k "$KVER" || die "update-initramfs failed for $KVER; do NOT reboot before fixing this"
	fi
	echo "    To check what is on disk, in the initrd and LOADED: scripts/verify-patched-nvidia.sh"
	exit 0
fi

# dkms.conf already patched with a different set: say which, and replace it only when asked to.
if [ "$(conf_count)" -gt 0 ] && ! conf_complete; then
	echo "    dkms.conf lists:  $(conf_list | paste -sd' ')" >&2
	echo "    PATCH_DIR has:    ${PATCHES[*]}" >&2
	[ "${RESET_PATCHES:-0}" = 1 ] || die "$SRC/dkms.conf lists a different set of patches. RESET_PATCHES=1 replaces that list with the ones in PATCH_DIR."
	[ "$(conf_list | grep -c '^[0-9][0-9][0-9][0-9]-.*\.patch$')" = "$(conf_count)" ] \
		|| die "$SRC/dkms.conf has PATCH[] lines that are not from this series; fix it by hand"
fi

# --- 3. Dry-run each patch ------------------------------------------------------------------
# From PATCH_DIR, before anything is copied: if dkms.conf already lists patches, the files in
# $SRC/patches are what the next kernel update will build with.
note "Dry run (nothing in $SRC is modified)"

# The patches touch disjoint hunks, but DKMS applies them in order to ONE copy: reproduce that
# on a throw-away copy so cross-patch context shifts are caught too, and also dry-run each one
# against the pristine tree.
TMPBASE="${TMPDIR:-/var/tmp}"
{ [ -d "$TMPBASE" ] && [ -w "$TMPBASE" ]; } || TMPBASE=/var/tmp
{ [ -d "$TMPBASE" ] && [ -w "$TMPBASE" ]; } || TMPBASE=/tmp
export TMPDIR="$TMPBASE"   # patch(1) writes its own temp files here too
TMPD="$(mktemp -d "$TMPBASE/nv-dryrun.XXXXXX")" || die "mktemp failed in $TMPBASE"
trap 'rm -rf "$TMPD"' EXIT
mkdir "$TMPD/tree" || die "cannot create $TMPD/tree"
cp -a "$SRC/." "$TMPD/tree/" || die "cannot copy $SRC for the sequential dry run"
fail=0
for p in "${PATCHES[@]}"; do
	if patch -d "$SRC" -p1 --dry-run --force < "$PATCH_DIR/$p" >/dev/null 2>&1; then
		echo "    OK   (pristine)    $p"
	else
		echo "    FAIL (pristine)    $p" >&2
		patch -d "$SRC" -R -p1 --dry-run --force < "$PATCH_DIR/$p" >/dev/null 2>&1 \
			&& echo "         (it applies in reverse: the tree already contains this patch, edited in place?)" >&2
		fail=1
	fi
	if patch -d "$TMPD/tree" -p1 --force < "$PATCH_DIR/$p" > "$TMPD/last-patch.log" 2>&1; then
		echo "    OK   (sequential)  $p"
	else
		echo "    FAIL (sequential)  $p" >&2
		sed 's/^/         /' "$TMPD/last-patch.log" | head -20 >&2
		fail=1
	fi
done
rm -rf "$TMPD"
if [ "$fail" != 0 ]; then
	die "at least one patch does not apply cleanly to $SRC. Nothing was changed."
fi

# --- 4. Copy the patches in; dkms.conf PATCH[] lines (only if absent) ------------------------
if [ "$CHECK" = 1 ]; then
	if [ "$ALREADY" = 1 ]; then
		note "ALREADY PATCHED: dkms.conf lists all ${#PATCHES[@]} patches, the DKMS copies match, and ${KERNELS[*]} has a good build installed."
	elif conf_complete; then
		note "dkms.conf lists every patch. A real run would (re)build and install for: ${KERNELS[*]}"
	elif [ "$(conf_count)" -gt 0 ]; then
		note "A real run would replace the $(conf_count) PATCH[] lines of dkms.conf (RESET_PATCHES=1), build and install for: ${KERNELS[*]}"
	else
		note "dkms.conf has no PATCH[] lines (STOCK tree). A real run would add PATCH[0..$((${#PATCHES[@]} - 1))], build and install for: ${KERNELS[*]}"
	fi
	echo "--check OK: preconditions hold and every patch applies."
	exit 0
fi

CONF_WAS=""
undo_conf() {   # the build did not succeed: put back the dkms.conf this run found
	[ -n "$CONF_WAS" ] && [ -f "$CONF_WAS" ] || return 0
	cat "$CONF_WAS" > "$SRC/dkms.conf" && rm -f "$CONF_WAS" && echo "    $SRC/dkms.conf put back as it was before this run" >&2
}
PATCHES_WAS=""
undo_patches() {   # same for the patch files
	[ -n "$PATCHES_WAS" ] && [ -d "$PATCHES_WAS" ] || return 0
	rm -f "$SRC/patches/"*.patch
	cp -a "$PATCHES_WAS/." "$SRC/patches/" && rm -rf "$PATCHES_WAS" && echo "    $SRC/patches put back as it was before this run" >&2
}
trap 'rm -rf "$TMPD"; undo_conf; undo_patches' EXIT
trap 'exit 130' INT TERM HUP
note "Copying patches to $SRC/patches/"
mkdir -p "$SRC/patches" || die "cannot create $SRC/patches"
WAS="$(mktemp -d "$TMPBASE/nv-patches-was.XXXXXX")" || die "mktemp failed in $TMPBASE"
cp -a "$SRC/patches/." "$WAS/" || { rm -rf "$WAS"; die "cannot back up $SRC/patches"; }
PATCHES_WAS="$WAS"
for p in "${PATCHES[@]}"; do
	cp -f "$PATCH_DIR/$p" "$SRC/patches/$p" || die "cannot copy $p"
done
if conf_complete; then
	note "dkms.conf already has PATCH[] lines for every patch; leaving it alone"
else
	note "Adding PATCH[0..$((${#PATCHES[@]} - 1))] to $SRC/dkms.conf (backup: dkms.conf.stock-$NV_VER)"
	[ -e "$SRC/dkms.conf.stock-$NV_VER" ] || [ "$(conf_count)" -gt 0 ] || cp -a "$SRC/dkms.conf" "$SRC/dkms.conf.stock-$NV_VER"
	CONF_WAS="$SRC/dkms.conf.before-run"
	cp -a "$SRC/dkms.conf" "$CONF_WAS" || die "cannot copy $SRC/dkms.conf"
	sed -i '/^[[:space:]]*PATCH\[/d' "$SRC/dkms.conf" || die "cannot edit $SRC/dkms.conf"
	# make sure the file ends with a newline before appending
	[ -z "$(tail -c1 "$SRC/dkms.conf")" ] || echo >> "$SRC/dkms.conf"
	i=0
	for p in "${PATCHES[@]}"; do
		echo "PATCH[$i]=\"$p\"" >> "$SRC/dkms.conf"
		i=$((i + 1))
	done
fi

# --- 5. Build (does not touch the installed module) ----------------------------------------
build_one() {
	local k="$1" log p
	note "dkms build $DKMS_NAME/$NV_VER for $k"
	"$DKMS_BIN" build "$DKMS_NAME/$NV_VER" -k "$k" --force || {
		echo "dkms build failed for $k; the previously installed module was left in place." >&2
		return 1
	}
	log="$(make_log "$k")"
	[ -f "$log" ] || { echo "no make.log at $log" >&2; return 1; }
	for p in "${PATCHES[@]}"; do
		grep -qF "Applying patch $p" "$log" || { echo "make.log does not show 'Applying patch $p'" >&2; return 1; }
	done
	grep -q '^# exit code: 0$' "$log" || { echo "make.log exit code is not 0" >&2; return 1; }
	echo "    build OK, all ${#PATCHES[@]} 'Applying patch' lines present in $log"
}
for k in "${KERNELS[@]}"; do
	build_one "$k" || die "build/verification failed for $k. No module was installed for it."
done

if [ "${#PATCHES[@]}" -lt "$ALL_COUNT" ] || [ "$ALL_COUNT" -lt 4 ]; then
	mkdir -p "$(dirname "$SET_FILE")" && printf '%s\n' "${PATCHES[@]}" > "$SET_FILE" || echo "    WARN cannot write $SET_FILE" >&2
else
	rm -f "$SET_FILE"
fi
[ -z "$CONF_WAS" ] || rm -f "$CONF_WAS"
CONF_WAS=""   # built with these patches: keep the new dkms.conf and patch files from here on
rm -rf "$PATCHES_WAS"
PATCHES_WAS=""

# --- 6. Install (only reached when every build above succeeded) ------------------------------
for k in "${KERNELS[@]}"; do
	note "dkms install $DKMS_NAME/$NV_VER for $k"
	"$DKMS_BIN" install "$DKMS_NAME/$NV_VER" -k "$k" --force || die "dkms install failed for $k (the old module may be partly replaced; run '$DKMS_BIN status' and see $(dirname "$(make_log "$k")"))"
	depmod -a "$k" || echo "    WARN depmod -a $k failed" >&2
	# The initrd carries its own copy of the modules listed in /etc/initramfs-tools/modules.
	if command -v update-initramfs >/dev/null 2>&1 && [ -e "/boot/initrd.img-$k" ]; then
		note "update-initramfs -u -k $k (the initrd embeds the nvidia modules)"
		update-initramfs -u -k "$k" || die "update-initramfs failed for $k; do NOT reboot before fixing this"
	fi
done

echo
"$DKMS_BIN" status | sed 's/^/    /'

# Machine-code check of the INSTALLED file and of the initrd copy ("the running module is NOT the
# on-disk file" is expected until the reboot).
VERIFY="$HERE/verify-patched-nvidia.sh"
if [ -f "$VERIFY" ]; then
	note "Post-install check of the installed module and the initrd (a 'running module is NOT the on-disk file' line is expected until you reboot)"
	DISKMOD="$(ls "/lib/modules/$KVER/updates/dkms/nvidia-modeset.ko"* 2>/dev/null | head -1)"
	TMPDIR="$TMPBASE" bash "$VERIFY" ${DISKMOD:+"$DISKMOD"} || true
else
	echo "    (scripts/verify-patched-nvidia.sh not next to this script; skipping the post-install machine-code check)"
fi

MISSING=""
for f in verify-patched-nvidia.sh verify-bpc.sh; do [ -f "$HERE/$f" ] || MISSING="$MISSING $f"; done
[ -z "$MISSING" ] || echo "    not next to this script, take them from the repository:$MISSING"

cat <<EOF

>>> DONE. The patched modules are installed but NOT loaded: the previous module is still running.
>>> REBOOT to load them (this interrupts every session on the machine).

After the reboot:

  1. scripts/verify-patched-nvidia.sh      (no headset, no root needed for most of it)
       expect: on disk PATCHED, 'the running module IS this file', initrd copy identical,
       RESULT: patched module on disk, loaded and in the initrd.
  2. head -1 /proc/driver/nvidia/version   # still $NV_VER
     grep -c '^PATCH\\[' $SRC/dkms.conf     # expect ${#PATCHES[@]}
  3. With the headset connected: scripts/verify-bpc.sh   (byte 18 of DEVICE_STATUS must read 8)
     and LOOK at the panel at 90 Hz. Logs, byte 18 and fps counters are necessary, not sufficient:
     only a human looking into the headset settles it (docs/24).

Rollback if the patched module misbehaves (restores the stock build for the running kernel).
The first command only edits dkms.conf, so if it fails nothing has been uninstalled yet:
  sed -i '/^[[:space:]]*PATCH\\[/d' $SRC/dkms.conf \\
    && $DKMS_BIN build $DKMS_NAME/$NV_VER -k $KVER --force \\
    && $DKMS_BIN install $DKMS_NAME/$NV_VER -k $KVER --force \\
    && update-initramfs -u -k $KVER
(dkms.conf.stock-$NV_VER, when it exists, is the pristine copy of that file.)
EOF
