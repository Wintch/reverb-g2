#!/bin/bash
# vr.sh: entry point of the headset test container. One image, three levels of access.
#   gpu            step 1: Monado starts on the card with a simulated headset, no devices; replays /data/rec if present
#   sensors [s]    step 2: the real headset's sensors and cameras, no image; old and new Basalt, s seconds each
#   display [s]    step 3: image in the headset, new Basalt, s seconds
#   ab [s]         step 3: blind comparison, rounds A B B A of s seconds; open nothing in /data/<run> before the verdict is written
#   game [s]       step 3 for a game outside the container: only Monado, for s seconds; its socket is in XDG_RUNTIME_DIR
# HMD_MODE = 2 for 4320x2160 at 60 Hz (default), 1 for 90 Hz, which needs the patched NVIDIA driver (patches/nvidia).
# DISPLAY set = take the headset output through X11; unset = Vulkan display VK_DISPLAY without X (host session stopped).
set -u -m -o pipefail   # -m: each job is a process group, so a stop reaches all of it
V=/opt/vr; EXPECT_GPU=${EXPECT_GPU:-RTX 3060 Ti}; RUN=/data/$(date +%m%d-%H%M%S)-$1; mkdir -p "$RUN" "$XDG_RUNTIME_DIR" || exit 1
SOCK=$XDG_RUNTIME_DIR/monado_comp_ipc; SVC= JOB= LIT=0 STEP=$1
say() { echo "$(date +%T) $*" | tee -a "$RUN/run.txt"; }
stop() {   # SIGTERM lets Monado switch the panel off; the old Basalt can hang on exit, so there is a limit
	[ -n "$SVC" ] || return 0
	local clean=1; kill -"${1:-TERM}" "$SVC" 2>/dev/null || clean=0
	for _ in $(seq 40); do kill -0 "$SVC" 2>/dev/null || break; sleep 0.2; done
	kill -0 "$SVC" 2>/dev/null && { say "service did not stop in 8 s: SIGKILL"; kill -9 "$SVC"; clean=0; }
	wait "$SVC" 2>/dev/null; SVC=; rm -f "$SOCK"; [ "${1:-TERM}$clean" = TERM1 ] && LIT=0; return 0; }
dark() {   # a killed or crashed service leaves the panel lit: start it once more only to stop it properly
	[ $LIT = 1 ] || return 0; say "switching the panel off"
	start dark XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 WMR_CAMERAS=0 && { real "$RUN/dark.log"; local ok=$?; stop; [ $ok = 0 ] || LIT=1; }; [ $LIT = 0 ] || say "WARNING: the panel may still be lit"; }
job() { "$@" & JOB=$!; wait "$JOB"; local r=$?; JOB=; return $r; }   # bash only attends a signal at once inside wait
bye() { trap : TERM INT; say "stopping"; [ -z "$JOB" ] || kill -TERM -- "-$JOB" 2>/dev/null; stop; dark; say "stopped"; exit 143; }
trap bye TERM INT
start() {  # start <log name> VAR=value...
	local log=$RUN/$1.log; shift; rm -f "$SOCK"; [ "$STEP" = gpu ] || LIT=1
	env XRT_NO_STDIN=1 XRT_LOG=info PROBER_LOG=info XRT_COMPOSITOR_LOG=debug WMR_LOG=info SLAM_LOG=info "$@" stdbuf -oL -eL $V/monado-service </dev/null >"$log" 2>&1 & SVC=$!
	for _ in $(seq 150); do [ -S "$SOCK" ] && return 0; kill -0 $SVC 2>/dev/null || break; sleep 0.2; done
	say "service did not come up:"; tail -15 "$log"; stop; return 1; }
slam() {   # slam <old|new> <csv dir>: the same tracking settings for both, only the library and its config differ
	mkdir -p "$2"
	local c=$1 n=4 h=0 kv; [ "$STEP" != game ] || for kv in ${VR_ENV:-}; do case $kv in BASALT_CFG=*) c=${kv#*=} ;; SLAM_THREADS=*) n=${kv#*=} ;; WMR_CONSTELLATION_CONTROLLERS=*) h=${kv#*=} ;; esac; done   # a title's own tracker profile
	[ -f "$V/cfg/$c.json" ] || { say "no tracker profile '$c'"; return 1; }
	printf 'show-gui=0\nconfig-path="%s"\nmarg-data=""\nprint-queue=0\nuse-double=0\ndeterministic=0\nnum-threads=%d\n' "$V/cfg/$c.json" "$n" >"$2/basalt.toml"
	SLAM=(WMR_SLAM=1 WMR_CONSTELLATION_CONTROLLERS=$h VIT_SYSTEM_LIBRARY_PATH=$V/basalt-$1/libbasalt.so SLAM_CONFIG="$2/basalt.toml" SLAM_CONFIG_PIPELINE_ONLY=1
	      SLAM_FILTER=one_euro SLAM_FILTER_ROT_MIN_CUTOFF=20 SLAM_WRITE_CSVS=1 SLAM_CSV_PATH="$2/"); }
reach() {   # both USB branches must be there and open, or Monado silently falls back to a simulated headset
	local d id n seen=" "; WHY=
	for d in /sys/bus/usb/devices/*/idVendor; do d=${d%/idVendor}; id=$(cat "$d/idVendor"):$(cat "$d/idProduct"); case $id in 03f0:0580|045e:0659) ;; *) continue;; esac
		seen+="$id "; n=$(printf '/dev/bus/usb/%03d/%03d' "$(cat "$d/busnum")" "$(cat "$d/devnum")"); [ -w "$n" ] || WHY+="no access to $n ($id); "; done
	for id in 03f0:0580 045e:0659; do case "$seen" in *" $id "*) ;; *) WHY+="$id is not on USB; ";; esac; done
	for d in /sys/class/hidraw/*/device/uevent; do grep -qE '^HID_ID=.*:0000(03F0:00000580|045E:00000659)$' "$d" 2>/dev/null || continue
		n=${d#/sys/class/hidraw/}; n=/dev/${n%%/*}; [ -w "$n" ] || WHY+="no access to $n; "; done; [ -z "$WHY" ]; } 2>/dev/null
headset() { for _ in $(seq 25); do reach && { say "headset devices: ok"; return 0; }; sleep 0.2; done; say "headset: $WHY"; return 1; }   # it may be re-enumerating
real() {   # the socket exists before Monado looks for devices: wait for its choice, up to 30 s
	for _ in $(seq 150); do grep -q 'Using builder' "$1" && break; kill -0 "$SVC" 2>/dev/null || break; sleep 0.2; done
	grep -q 'Using builder wmr\|Selected wmr' "$1" || { say "Monado did not select the wmr builder:"; grep -i 'builder\|select' "$1" | tail -5; return 1; }; }
panel() {   # under X11 the kernel files stay empty on the NVIDIA driver (595.112.13): ask X. EDID: HPN 36c1
	local e; [ -z "${DISPLAY:-}" ] || { [ -n "$(output)" ]; return; }
	for e in /sys/class/drm/card*-DP-*/edid; do [ "$(od -An -tx1 -j8 -N4 "$e" 2>/dev/null | tr -d ' \n')" = 220ec136 ] && return 0; done; return 1; }
output() { xrandr --prop | awk '/^[^ \t]/{o=$1} /00ffffffffffff00220ec136/{print o; exit}'; }
scene() { local t=$SECONDS; sleep "$1" | { HELLO_XR_PHOTO360=$V/scene.jpg HELLO_XR_SPACE_CUBES=1 $V/hello_xr --graphics Vulkan2 >"$2" 2>&1; r=$?; [ $((SECONDS - t)) -ge "$1" ] || { echo "ended early, rc=$r" >>"$2"; r=9; }; exit $r; }; }
poll() { $V/posepoll "$1" "$2" | tee -a "$RUN/run.txt"; }
replay() { $V/vitlive $V/basalt-$1/libbasalt.so "$RUN/$1/basalt.toml" /data/rec/ 60 330 live 2>&1 | grep -a RESULT | sed "s/^/$1: /" | tee -a "$RUN/run.txt"; }
card() { awk -v want="$EXPECT_GPU" '/Selected GPU/{n=NR} n&&NR<=n+8&&/name/{print; if(index($0,want)) ok=1; exit} END{exit !ok}' "$1"; }
wake() {   # the output only exists after Monado's activation report; kill -9 leaves the panel lit for the real start
	say "waking the panel"   # always: X keeps the output of the previous round as connected for some seconds
	start wake XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 WMR_CAMERAS=0 && real "$RUN/wake.log" || { stop; return 1; }; sleep 2
	for _ in $(seq 25); do panel && break; sleep 1; done; stop KILL; sleep 2; panel || { say "the DisplayPort output never came up"; return 1; }; }
free() {   # the desktop may take the headset as a monitor ~2 s after it wakes, and then Monado cannot: switch it off there
	local o; for _ in $(seq 60); do grep -q 'found display mode\|Target backend' "$1" && break; kill -0 "$SVC" 2>/dev/null || break
		o=$(output); [ -z "$o" ] || ! xrandr | grep -qE "^$o connected (primary )?[0-9]+x" || { say "releasing $o (the headset) from the desktop"; xrandr --output "$o" --off; }; sleep 0.2; done; return 0; }
lit() {   # without the headset's display Monado draws in a desktop window and everything else looks fine
	for _ in $(seq 100); do grep -q 'found display mode\|Target backend xcb' "$1" && break; kill -0 "$SVC" 2>/dev/null || break; sleep 0.2; done
	grep -a 'found display mode' "$1" | tail -1 | tee -a "$RUN/run.txt" | grep . || { say "Monado did not take the headset's display:"; grep -a 'Target backend\|ERROR' "$1" | tail -4; return 1; }; }
exposure() {   # the controller cameras' exposure file starts as "manual <US>" when VR_ENV names both, not as "auto"
	local kv f= us=; for kv in ${VR_ENV:-}; do case $kv in WMR_CONTROLLER_CAM_EXPOSURE_FILE=*) f=${kv#*=} ;; WMR_CONTROLLER_CAM_EXPOSURE_US=*) us=${kv#*=} ;; esac; done
	[ -z "$f" ] || [ -z "$us" ] || echo "manual $us" >"$f"; }
image() {  # image <label> <old|new> <seconds>
	local T=("XRT_COMPOSITOR_DESIRED_MODE=${HMD_MODE:-2}") o p
	headset || return 1
	if [ -n "${DISPLAY:-}" ]; then T+=(XRT_COMPOSITOR_FORCE_NVIDIA_DISPLAY="HP Inc." WMR_DISPLAY_INIT_SLEEP_SECONDS=6)
	else wake && job sleep 8 || return 1; T+=(XRT_COMPOSITOR_FORCE_VK_DISPLAY="${VK_DISPLAY:?}" WMR_DISPLAY_INIT_SLEEP_SECONDS=2); fi
	# dead zone and pacer as scripts/jack-in-wayland.sh, scale as the titles in scripts/vr-launcher.py: without the dead zone the sticks steer by themselves, without
	# the pacer setting a game can lock to 45 fps, and Monado's default of 140 % resolution overloads this card
	[ "$STEP" != game ] || T+=(WMR_STICK_DEADZONE=0.15 U_PACING_APP_PIPELINED=true U_PACING_APP_USE_MIN_FRAME_PERIOD=true XRT_COMPOSITOR_SCALE_PERCENTAGE=100 ${VR_ENV:-})
	[ "$STEP" != game ] || exposure
	python3 $V/panelstat.py $(($3 + 60)) >"$RUN/$1-panel.txt" 2>&1 & p=$!
	slam "$2" "$RUN/$1" && start "$1" "${T[@]}" "${SLAM[@]}" && { [ -z "${DISPLAY:-}" ] || free "$RUN/$1.log"; } && real "$RUN/$1.log" && lit "$RUN/$1.log" || { stop; kill $p; return 1; }
	grep -aE '^\s*(left|right): ' "$RUN/$1.log" | tail -2 | tee -a "$RUN/run.txt"
	if [ "$STEP" = game ]; then chmod 660 "$SOCK"; say "READY for the game, $3 s"; local w=$SVC   # ends early if the service dies
		job bash -c 'for ((i = 0; i < $1; i++)); do kill -0 $2 2>/dev/null || exit 1; sleep 1; done' _ "$3" "$w"; o=$?
	else say "$1: scene for $3 s"; job scene "$3" "$RUN/$1-scene.log"; o=$?; say "$1: scene ended rc=$o"; fi
	kill -0 "$SVC" 2>/dev/null || { say "$1: the service died during the scene"; o=1; }; stop; kill $p
	grep -v 'refresh=0 ' "$RUN/$1-panel.txt" | cut -d'|' -f1 | tail -3 | tee -a "$RUN/run.txt"; return $o; }
rc=0
case "$1" in
gpu)
	start sim XRT_COMPOSITOR_NULL=1 WMR_SLAM=0 && { job poll 5 "$RUN/sim.csv"; rc=$?; [ $rc = 3 ] && rc=0
		card "$RUN/sim.log" | tee -a "$RUN/run.txt" || { say "Monado did not run on '$EXPECT_GPU'"; rc=1; }; stop; } || rc=1
	[ -d /data/rec/mav0 ] && for a in old new; do
		mkdir -p "$RUN/$a"; printf 'show-gui=0\ncam-calib="/data/rec/calib.json"\nconfig-path="%s"\nmarg-data=""\nprint-queue=0\nuse-double=0\ndeterministic=0\nnum-threads=4\n' "$V/cfg/$a.json" >"$RUN/$a/basalt.toml"
		job replay $a || { say "$a: replay failed"; rc=1; }; done ;;
sensors)
	headset || exit 1
	for a in old new; do slam $a "$RUN/$a"; start $a XRT_COMPOSITOR_NULL=1 "${SLAM[@]}" && real "$RUN/$a.log" || { rc=1; stop; continue; }
		job sleep 3; say "$a: move the headset slowly for ${2:-40} s"; job poll "${2:-40}" "$RUN/$a.csv" || rc=1; stop; done
	python3 $V/timing.py "$RUN/old" "$RUN/new" | tee -a "$RUN/run.txt" ;;
game) image game new "${2:-1800}" || rc=1; python3 $V/timing.py "$RUN/game" | tee -a "$RUN/run.txt" ;;
display) image scene new "${2:-60}" || rc=1; python3 $V/timing.py "$RUN/scene" | tee -a "$RUN/run.txt" ;;
ab)
	if [ $((RANDOM % 2)) = 0 ]; then A=old B=new; else A=new B=old; fi; echo "A=$A B=$B" >"$RUN/key.txt"; i=0
	for l in A B B A; do i=$((i + 1)); say "round $i of 4: $l"; image $i-$l ${!l} "${2:-120}" || rc=1; done
	say "done. Write down the wearer's verdict BEFORE opening key.txt; then: timing.py on $RUN/[1-4]-*" ;;
*) echo "usage: gpu | sensors [s] | display [s] | ab [s] | game [s]"; exit 2 ;;
esac
stop; dark; say "finished rc=$rc, results in $RUN"; exit $rc
