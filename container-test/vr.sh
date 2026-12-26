#!/bin/bash
# vr.sh: entry point of the headset test container. One image, three levels of access.
#   gpu            step 1: Monado starts on the card with a simulated headset, no devices; replays /data/rec if present
#   sensors [s]    step 2: the real headset's sensors and cameras, no image; old and new Basalt, s seconds each
#   display [s]    step 3: image in the headset, new Basalt, s seconds
#   ab [s]         step 3: blind comparison, rounds A B B A of s seconds; which is which is only in /data/<run>/key.txt
# DISPLAY set = take the headset output through X11; unset = Vulkan display without X (host session stopped).
set -u
V=/opt/vr; RUN=/data/$(date +%m%d-%H%M%S)-$1; mkdir -p "$RUN" "$XDG_RUNTIME_DIR" || exit 1
SOCK=$XDG_RUNTIME_DIR/monado_comp_ipc; SVC=
say() { echo "$(date +%T) $*" | tee -a "$RUN/run.txt"; }
stop() {   # SIGTERM lets Monado switch the panel off; the old Basalt can hang on exit, so there is a limit
	[ -n "$SVC" ] || return 0
	kill -"${1:-TERM}" "$SVC" 2>/dev/null
	for _ in $(seq 40); do kill -0 "$SVC" 2>/dev/null || break; sleep 0.2; done
	kill -0 "$SVC" 2>/dev/null && { say "service did not stop in 8 s: SIGKILL"; kill -9 "$SVC"; }
	wait "$SVC" 2>/dev/null; SVC=; rm -f "$SOCK"; }
trap 'say "stopping"; stop; exit 143' TERM INT
start() {  # start <log name> VAR=value...
	local log=$RUN/$1.log; shift; rm -f "$SOCK"
	env XRT_NO_STDIN=1 XRT_LOG=info PROBER_LOG=info XRT_COMPOSITOR_LOG=debug WMR_LOG=info SLAM_LOG=info "$@" stdbuf -oL -eL $V/monado-service </dev/null >"$log" 2>&1 & SVC=$!
	for _ in $(seq 150); do [ -S "$SOCK" ] && return 0; kill -0 $SVC 2>/dev/null || break; sleep 0.2; done
	say "service did not come up:"; tail -15 "$log"; stop; return 1; }
slam() {   # slam <old|new> <csv dir>: the same tracking settings for both, only the library and its config differ
	mkdir -p "$2"
	printf 'show-gui=0\nconfig-path="%s"\nmarg-data=""\nprint-queue=0\nuse-double=0\ndeterministic=0\nnum-threads=4\n' "$V/cfg/$1.json" >"$2/basalt.toml"
	SLAM=(WMR_SLAM=1 WMR_CONSTELLATION_CONTROLLERS=0 VIT_SYSTEM_LIBRARY_PATH=$V/basalt-$1/libbasalt.so SLAM_CONFIG="$2/basalt.toml" SLAM_CONFIG_PIPELINE_ONLY=1
	      SLAM_FILTER=one_euro SLAM_FILTER_ROT_MIN_CUTOFF=20 SLAM_WRITE_CSVS=1 SLAM_CSV_PATH="$2/"); }
headset() { # both USB branches must be there, or Monado silently falls back to a simulated headset
	local d id seen=" "; for d in /sys/bus/usb/devices/*/idVendor; do id=$(cat "$d"):$(cat "${d%idVendor}idProduct"); seen+="$id "; done
	for id in 03f0:0580 045e:0659; do case "$seen" in *" $id "*) ;; *) say "headset device $id is not on USB"; return 1;; esac; done; say "headset devices on USB: ok"; }
real() { grep -q 'Using builder wmr\|Selected wmr' "$1" || { say "Monado did not select the wmr builder:"; grep -i 'builder\|select' "$1" | tail -5; return 1; }; }
panel() { cat /sys/class/drm/card*-DP-*/status 2>/dev/null | grep -qx connected; }
wake() {   # the output only exists after Monado's activation report; kill -9 leaves the panel lit for the real start
	panel && return 0; say "waking the panel"
	start wake XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 WMR_CAMERAS=0 || return 1
	for _ in $(seq 25); do panel && break; sleep 1; done; stop KILL; sleep 2; panel || { say "the DisplayPort output never came up"; return 1; }; }
image() {  # image <label> <old|new> <seconds>
	headset && wake || return 1
	local T=(XRT_COMPOSITOR_DESIRED_MODE=2 WMR_DISPLAY_INIT_SLEEP_SECONDS=2) o
	if [ -n "${DISPLAY:-}" ]; then
		T+=(XRT_COMPOSITOR_FORCE_NVIDIA_DISPLAY="HP Inc.")
		for o in $(xrandr | awk '/^DP-?[0-9.-]* connected/{print $1}'); do say "releasing $o from the desktop"; xrandr --output "$o" --off; done; sleep 8
	else T+=(XRT_COMPOSITOR_FORCE_VK_DISPLAY="${VK_DISPLAY:-0}"); fi
	slam "$2" "$RUN/$1"; start "$1" "${T[@]}" "${SLAM[@]}" && real "$RUN/$1.log" || { stop; return 1; }
	say "$1: scene for $3 s"; sleep "$3" | HELLO_XR_SPACE_CUBES=1 $V/hello_xr --graphics Vulkan2 >"$RUN/$1-scene.log" 2>&1; say "$1: scene ended rc=${PIPESTATUS[1]}"; stop; }
rc=0
case "$1" in
gpu)
	start sim XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 && { grep -m1 -iE 'geforce|deviceName|selected physical' "$RUN/sim.log"; $V/posepoll 5 "$RUN/sim.csv" | tee -a "$RUN/run.txt"; rc=${PIPESTATUS[0]}; [ $rc = 3 ] && rc=0; stop; } || rc=1
	[ -d /data/rec/mav0 ] && for a in old new; do
		mkdir -p "$RUN/$a"; printf 'show-gui=0\ncam-calib="/data/rec/calib.json"\nconfig-path="%s"\nmarg-data=""\nprint-queue=0\nuse-double=0\ndeterministic=0\nnum-threads=4\n' "$V/cfg/$a.json" >"$RUN/$a/basalt.toml"
		$V/vitlive $V/basalt-$a/libbasalt.so "$RUN/$a/basalt.toml" /data/rec/ 60 330 live 2>&1 | grep -a RESULT | sed "s/^/$a: /" | tee -a "$RUN/run.txt"; done ;;
sensors)
	headset || exit 1
	for a in old new; do slam $a "$RUN/$a"; start $a XRT_COMPOSITOR_NULL=1 "${SLAM[@]}" && real "$RUN/$a.log" || { rc=1; stop; continue; }
		sleep 3; say "$a: move the headset slowly for ${2:-40} s"; $V/posepoll "${2:-40}" "$RUN/$a.csv" | tee -a "$RUN/run.txt"; [ ${PIPESTATUS[0]} = 0 ] || rc=1; stop; done
	python3 $V/timing.py "$RUN/old" "$RUN/new" | tee -a "$RUN/run.txt" ;;
display) image scene new "${2:-60}" || rc=1; python3 $V/timing.py "$RUN/scene" | tee -a "$RUN/run.txt" ;;
ab)
	if [ $((RANDOM % 2)) = 0 ]; then A=old B=new; else A=new B=old; fi; echo "A=$A B=$B" >"$RUN/key.txt"; i=0
	for l in A B B A; do i=$((i + 1)); say "round $i of 4: $l"; image $i-$l ${!l} "${2:-120}" || rc=1; done
	say "done. Write down the wearer's verdict BEFORE opening key.txt; then: timing.py on $RUN/[1-4]-*" ;;
*) echo "usage: gpu | sensors [s] | display [s] | ab [s]"; exit 2 ;;
esac
stop; say "finished rc=$rc, results in $RUN"; exit $rc
