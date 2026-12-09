#!/bin/bash
# verify-patched-nvidia.sh - does the nvidia-modeset module (on disk, in the initrd and LOADED)
# carry reverb-g2 patch 0004 (no 6-bpc clamp when the EDID leaves the color depth undefined)?
# Read-only. Needs no headset. Works as a normal user; the parts that need root say so.
#
#   ./scripts/verify-patched-nvidia.sh [path/to/nvidia-modeset.ko[.xz|.zst]]
#
# Exit status: 0 = patched (and loaded / in the initrd where that could be checked),
#              1 = stock/unpatched, or the initrd copy is not the on-disk module,
#              2 = could not tell,
#              3 = the module on disk (and the initrd) are patched, but the LOADED module is a
#                  different build, so it needs a reboot (or reload) before anything is running
#                  it. The loaded code cannot be read, so this does not claim it is patched.
#
# Why not 'modinfo srcversion' for nvidia-modeset: it hashes only the thin kernel-open glue, so
# it was IDENTICAL for the stock and the patched build of 595.112.07 (checked 2026-12-09). The
# check here looks at the machine code of nvDpyGetOutputColorFormatInfo() instead:
#   stock   : ... cmp $0x9,%al ; ja ... ; cmp $0x7,%al ; jbe <clamp to 6 bpc>
#   patched : ... cmp $0x9,%al ; ja ... ; test %al,%al ; je <8 bpc path> ; cmp $0x7,%al ; jbe ...
# That instruction pattern was compared between a stock and a patched build of 595.112.07 only.
# On another driver version a "could not find nvDpyGetOutputColorFormatInfo" (exit 2) means the
# check does not apply, not that the module is stock.
#
# What a pass means: the module the kernel runs contains the guard. It does NOT mean 90 Hz works:
# that is verified only by looking into the headset (scripts/verify-bpc.sh, docs/24).
#
# Needs: objdump and readelf (binutils), xz/zstd for compressed modules, unmkinitramfs
# (initramfs-tools) for the initrd step. Reading the initrd and
# /sys/module/*/notes may need root on some systems; the script says so instead of failing.

set -u
KVER="$(uname -r)"
MODINFO="$(command -v modinfo || echo /usr/sbin/modinfo)"
TMPBASE="${TMPDIR:-/tmp}"
[ -d "$TMPBASE" ] && [ -w "$TMPBASE" ] || TMPBASE=/tmp
W="$(mktemp -d "$TMPBASE/verify-nv.XXXXXX")" || { echo "cannot create a temp dir in $TMPBASE" >&2; exit 2; }
trap 'rm -rf "$W"' EXIT
rc=0
stale=0   # set when the loaded module differs from the on-disk one (needs a reboot)

for t in objdump readelf; do
	command -v "$t" >/dev/null 2>&1 || { echo "!! '$t' not found (apt install binutils)"; exit 2; }
done

plain() {   # $1 = module file (maybe compressed), $2 = name -> prints the path of an uncompressed copy
	case "$1" in
		*.xz)  xz -dc "$1" > "$W/$2" ;;
		*.zst) zstd -dcq "$1" > "$W/$2" ;;
		*)     cp "$1" "$W/$2" ;;
	esac && echo "$W/$2"
}
has_guard() {   # $1 = uncompressed .ko ; 0 = patched, 1 = stock, 2 = unknown
	local d
	d="$(objdump -d --no-show-raw-insn -j .text.nvDpyGetOutputColorFormatInfo "$1" 2>/dev/null | sed 's/^ *[0-9a-f]*:\t//')"
	[ -n "$d" ] || return 2
	# the instruction pair must sit immediately before the 'cmp $0x7,%al'
	printf '%s\n' "$d" | awk '
		/cmp +\$0x7,%al/ { if (prev2 ~ /test +%al,%al/ && prev1 ~ /^je /) found=1; seen=1 }
		{ prev2=prev1; prev1=$0 }
		END { if (!seen) exit 2; exit(found ? 0 : 1) }'
}
buildid() { readelf -n "$1" 2>/dev/null | sed -n 's/.*Build ID: *//p' | head -1; }
srcversion_of() { "$MODINFO" -F srcversion "$1" 2>/dev/null | head -1; }

echo "=== running driver ==="
if [ -r /proc/driver/nvidia/version ]; then
	head -1 /proc/driver/nvidia/version | sed 's/^/  /'
else
	echo "  (no NVIDIA module loaded)"
fi
PKG="$(dpkg-query -W -f='${db:Status-Abbrev}|${Version}' nvidia-kernel-open-dkms 2>/dev/null || true)"
[ "${PKG%%|*}" = "ii " ] && echo "  installed nvidia-kernel-open-dkms: ${PKG#*|}"

DISK="${1:-$("$MODINFO" -n nvidia-modeset 2>/dev/null)}"
[ -n "$DISK" ] && [ -f "$DISK" ] || { echo "  !! cannot locate nvidia-modeset.ko for $KVER"; exit 2; }

echo "=== on disk: $DISK ==="
D1="$(plain "$DISK" disk.ko)" || { echo "  !! cannot decompress"; exit 2; }
has_guard "$D1"; g=$?
case $g in
	0) echo "  PATCHED: 'test %al,%al; je' guard present before the 6-bpc clamp" ;;
	1) echo "  STOCK:   no guard, the 'bpc < 8' clamp is unpatched"; rc=1 ;;
	*) echo "  ?? could not find nvDpyGetOutputColorFormatInfo (not a build this check knows)"; rc=2 ;;
esac

echo "=== loaded module vs on-disk file (GNU build-id of nvidia-modeset) ==="
if [ -r /sys/module/nvidia_modeset/notes/.note.gnu.build-id ]; then
	LOADED="$(tail -c 20 /sys/module/nvidia_modeset/notes/.note.gnu.build-id | od -An -tx1 | tr -d ' \n')"
	FILEID="$(buildid "$D1")"
	echo "  loaded: $LOADED"
	echo "  disk:   $FILEID"
	if [ "$LOADED" = "$FILEID" ]; then
		echo "  OK: the running module IS this file"
	else
		echo "  !! the running module is NOT the on-disk file (not rebooted yet, or an older module is still loaded)"
		stale=1
	fi
elif [ -d /sys/module/nvidia_modeset ]; then
	echo "  (cannot read /sys/module/nvidia_modeset/notes/.note.gnu.build-id as this user; re-run as root)"
else
	echo "  (nvidia_modeset is not loaded; skipping)"
fi

echo "=== nvidia-drm (patch 0002 touches it): loaded srcversion vs the installed .ko ==="
DRMKO="$("$MODINFO" -n nvidia-drm 2>/dev/null)"
if [ -r /sys/module/nvidia_drm/srcversion ] && [ -n "$DRMKO" ] && [ -f "$DRMKO" ]; then
	DRMPLAIN="$(plain "$DRMKO" drm.ko)"
	LS="$(cat /sys/module/nvidia_drm/srcversion)"
	DS="$(srcversion_of "$DRMPLAIN")"
	echo "  loaded: $LS"
	echo "  disk:   ${DS:-unreadable}"
	if [ -z "$DS" ]; then
		echo "  (could not read the srcversion of $DRMKO)"
	elif [ "$LS" = "$DS" ]; then
		echo "  OK: the loaded nvidia-drm is the installed one"
	else
		echo "  !! the loaded nvidia-drm differs from the installed one (not rebooted yet?)"
		stale=1
	fi
else
	echo "  (nvidia_drm not loaded, or its module file not found; skipping)"
fi

INITRD="/boot/initrd.img-$KVER"
if [ -e "$INITRD" ] && command -v unmkinitramfs >/dev/null 2>&1; then
	echo "=== initrd copy ($INITRD embeds nvidia-modeset when it is listed in /etc/initramfs-tools/modules) ==="
	mkdir -p "$W/initrd"
	if [ ! -r "$INITRD" ]; then
		echo "  (cannot read $INITRD as this user; re-run as root to check the initrd)"
	elif unmkinitramfs "$INITRD" "$W/initrd" >/dev/null 2>&1; then
		IM="$(find "$W/initrd" -name 'nvidia-modeset.ko*' 2>/dev/null | head -1)"
		if [ -n "$IM" ]; then
			D2="$(plain "$IM" initrd.ko)"
			if cmp -s "$D1" "$D2"; then
				echo "  OK: initrd copy is byte-identical to the on-disk module"
			else
				echo "  !! initrd copy DIFFERS from the on-disk module (as root: update-initramfs -u -k $KVER)"
				rc=1
			fi
		else
			echo "  (no nvidia-modeset in the initrd)"
		fi
	else
		echo "  (could not unpack the initrd as this user; re-run as root)"
	fi
fi

echo
if [ "$rc" = 0 ] && [ "$stale" = 1 ]; then rc=3; fi
case $rc in
	0) echo "RESULT: patched module on disk, loaded and in the initrd (where checkable). This is not a 90 Hz verification: look into the headset." ;;
	1) echo "RESULT: NOT patched, or the initrd copy differs from the on-disk module" ;;
	3) echo "RESULT: patched on disk (and in the initrd), but the loaded module is an older build: REBOOT to load it. Until then what runs is not checked by this script." ;;
	*) echo "RESULT: inconclusive" ;;
esac
exit $rc
