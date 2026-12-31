#!/bin/bash
# build-trees.sh <dir>: clone, patch and build the four trees that make-context.sh copies from (T=<dir>). About 4 GB.
# Needs the build packages of scripts/bootstrap-lab.sh deps, and a git clone of this repository, not a ZIP: the old Basalt
# series is read from commit cba4d2f. These are not the trees of bootstrap-lab.sh: that one keeps a single Basalt, built for
# the CPU it runs on; here there are two, built for x86-64-v3 so that the image also runs on another recent PC.
#   monado/build       the pinned Monado with patches/monado, then patches/monado/controllers-6dof (controller position, off
#                      unless switched on, see README.md)
#   openxr/build       hello_xr, the player, with patches/hello_xr-player, and the OpenXR loader
#   basalt-old/build   Basalt df6e970 with the series of commit cba4d2f
#   basalt-new/build   Basalt 805c978 with the current patches/basalt
# A tree that is already patched is kept, so a second run only builds what is missing. JOBS=<n> limits the compilers (default 6).
set -euo pipefail
G=$(cd "$(dirname "$0")/.." && pwd); T=${1:?usage: build-trees.sh <dir>}; J=${JOBS:-6}; mkdir -p "$T"; T=$(cd "$T" && pwd); cd "$T"
git -C "$G" cat-file -e cba4d2f^{commit} || { echo "commit cba4d2f is not in $G: use a full git clone" >&2; exit 1; }
mkdir -p old-series; git -C "$G" archive cba4d2f patches/basalt | tar -x -C old-series
series() {   # series <tree> <patch dir> <tag> [list]: apply the listed patches (default applies-on-base.txt), then mark the tree with the tag
	local p; while read -r p; do case $p in ''|'#'*) continue;; esac
		git -C "$1" -c user.name=build -c user.email=build@localhost am -q "$2/$p" || { echo "$1: $p does not apply" >&2; return 1; }; done <"$2/${4:-applies-on-base.txt}"
	git -C "$1" tag "$3"; }
tree() {   # tree <name> <url> <commit> <patch dir>
	git -C "$1" rev-parse -q --verify refs/tags/patched >/dev/null 2>&1 && return 0
	rm -rf "./$1"; git clone -q "$2" "$1"; git -C "$1" checkout -q -B lab "$3"; series "$1" "$4" patched; }
B=https://gitlab.freedesktop.org/mateosss/basalt.git
tree monado https://gitlab.freedesktop.org/monado/monado.git 735e29e4e7552b254528dbb20e0e96ec8f32368c "$G/patches/monado"
if ! git -C monado rev-parse -q --verify refs/tags/controllers >/dev/null; then   # also for a tree built before this series
	git -C monado am --abort 2>/dev/null || true; git -C monado reset -q --hard patched   # drop a half-applied run
	series monado "$G/patches/monado/controllers-6dof" controllers applies-on-series.txt
fi
tree openxr https://github.com/KhronosGroup/OpenXR-SDK-Source.git c610211f38f4e1e4ac811ced6135e144eedc7cf2 "$G/patches/hello_xr-player"
tree basalt-new $B 805c978dc317c76d6a986febd0e698d266950ff8 "$G/patches/basalt"
tree basalt-old $B df6e970c8da7636eb401a09e3317fbeaaf829b9a "$T/old-series/patches/basalt"
for b in basalt-new basalt-old; do git -C $b submodule update -q --init --recursive
	cmake -S $b -B $b/build -GNinja -DCMAKE_BUILD_TYPE=Release -DBASALT_INSTANTIATIONS_DOUBLE=OFF -DCXX_MARCH=x86-64-v3 >$b.log; ninja -C $b/build -j "$J" basalt >>$b.log; done
cmake -S monado -B monado/build -GNinja -DCMAKE_BUILD_TYPE=RelWithDebInfo -DXRT_HAVE_BASALT=ON -DXRT_FEATURE_SERVICE=ON -DXRT_FEATURE_DEBUG_GUI=ON >monado.log
ninja -C monado/build -j "$J" >>monado.log
cmake -S openxr -B openxr/build -GNinja -DBUILD_TESTS=ON -DBUILD_API_LAYERS=OFF -DBUILD_CONFORMANCE_TESTS=OFF >openxr.log; ninja -C openxr/build -j "$J" hello_xr >>openxr.log
echo "done: T=$T, now make-context.sh"
