#!/bin/bash
# host.sh: prints (default) or runs (RUN=1) the exact host commands for the headset test container.
#   host.sh prep              root: data folder, rule in /run and closed hidraw nodes in /dev (both gone at reboot)
#   host.sh check             the container can reach the headset and no other USB or hidraw device
#   host.sh cookie            root, with XAUTHORITY=<the X session's file>: a cookie only user 10099 can read, for step 3
#   host.sh create <gpu|sensors|display|ab|game> [seconds] [x11|direct]    then: docker start -a reverb-prueba
#   host.sh clean             root: stop and remove the container, the rule, the nodes and the cookie; the results stay
# Settings: DATA (results folder, default /srv/reverb-prueba), IMAGE (the tag you built, default reverb-prueba:2), XUSER_DISPLAY, EXPECT_GPU (step 1 fails on any other card), HMD_MODE (1 = 90 Hz), VK_DISPLAY (output number for `direct`),
#   CONTROLLERS (1 = also open the G2 controllers paired with the host over Bluetooth; 6dof = the same, and `create game` adds the
#   settings for hands with position, SIXDOF below; VR_ENV words override them), IPC (`game`: host folder for Monado's socket, writable by user 10099, mode 2770),
#   VR_ENV (`game`: extra VAR=value words for Monado; a title's own tracker goes in as BASALT_CFG=P2 SLAM_THREADS=6, see README.md)
set -u
DATA=${DATA:-/srv/reverb-prueba}; IMAGE=${IMAGE:-reverb-prueba:2}; D=${XUSER_DISPLAY:-:0}; G=10099
RULE=/run/udev/rules.d/99-reverb-prueba.rules; NODES=/dev/reverb-prueba; COOKIE=/run/reverb-prueba.xauth; IDS="03f0:0580 045e:0659"
PADS="045e:066a"; case "${CONTROLLERS:-0}" in 1|6dof) ;; *) PADS= ;; esac
# CONTROLLERS=6dof: the settings of the worn sessions with both hands in 6DoF (README.md). The exposure file is written by vr.sh.
SIXDOF="XRT_COMPOSITOR_SCALE_PERCENTAGE=85 U_PACING_APP_PIPELINED=false SLAM_QUAT_NORM_CHECK=1 SLAM_SESSION_ANCHOR_RADIUS_CM=300 \
WMR_CAM_TS_MID_EXPOSURE=1 SLAM_PREDICTION_TYPE=2 SLAM_PRED_FREEZE_POSITION=1 SLAM_PRED_POSITION_HORIZON_MS=60 SLAM_CORRECTION_SPREAD_MS=25 \
SLAM_CORRECTION_AVG_N=3 VIT_QUEUE_DEPTH=1 WMR_CONSTELLATION_CONTROLLERS=1 WMR_CONSTELLATION_TRACKER_GRAVITY_GATE_DEG=30 \
WMR_CONTROLLER_SOLVE_YAW_CORRECT=0.05 WMR_CONSTELLATION_YAW_PRIOR_DEG=60 WMR_CONSTELLATION_SEED_PRIOR=1 WMR_CONSTELLATION_HOLD_MS=600000 \
WMR_CONSTELLATION_POS_FILTER=2 WMR_CONTROLLER_POS_HORIZON_MS=50 WMR_CONTROLLER_POS_CAM_HOLD_MS=30 WMR_CONTROLLER_GRAVITY_PULL=1 \
WMR_CONTROLLER_CAM_EXPOSURE_US=2000 WMR_CONTROLLER_CAM_EXPOSURE_FILE=/data/exposure.txt"
RUN=${RUN:-0}; bad=0
do_() { if [ "$RUN" = 1 ]; then "$@" || { echo "FAILED: $*" >&2; bad=1; return 1; }; else printf '%q ' "$@"; echo; fi; }
no() { echo "NOT OK: $*" >&2; bad=1; }
root() { [ "$RUN" != 1 ] || [ "$(id -u)" = 0 ] || { echo "$1 needs root" >&2; exit 1; }; }
ours() { case " $IDS $PADS " in *" $1 "*) return 0;; esac; return 1; }
hid_id() { sed -n 's/^HID_ID=[0-9A-F]*:0000\(....\):0000\(....\)$/\1:\2/p' "$1/device/uevent" | tr A-F a-f; }
# The headset re-enumerates in use and its hidraw number moves (docs/61), so the rule follows it: every node is closed
# unless the headset is behind that number right now.
rule() {
	local i v p; echo 'SUBSYSTEM=="hidraw", RUN+="/usr/bin/chmod 000 '$NODES'/%k"'
	for i in $IDS; do v=${i%:*}; p=${i#*:}
		echo 'SUBSYSTEM=="usb", ENV{DEVTYPE}=="usb_device", ATTR{idVendor}=="'$v'", ATTR{idProduct}=="'$p'", GROUP="'$G'", MODE="0660"'
		echo 'SUBSYSTEM=="hidraw", ACTION!="remove", ATTRS{idVendor}=="'$v'", ATTRS{idProduct}=="'$p'", RUN+="/usr/bin/chmod 660 '$NODES'/%k"'; done
	# a Bluetooth controller hangs from the adapter, so it is matched by its own HID name (bus 0005)
	for i in $PADS; do echo 'SUBSYSTEM=="hidraw", ACTION!="remove", KERNELS=="0005:'${i^^}'.*", RUN+="/usr/bin/chmod 660 '$NODES'/%k"'; done; }
check() {
	local d id n g m seen=" " open
	for d in /sys/bus/usb/devices/*/idVendor; do d=${d%/idVendor}; id=$(cat "$d/idVendor"):$(cat "$d/idProduct")
		n=$(printf '/dev/bus/usb/%03d/%03d' "$(cat "$d/busnum")" "$(cat "$d/devnum")"); read -r g m < <(stat -c '%g %a' "$n")
		if ours "$id"; then seen+="$id "; [ "$g" = $G ] || no "$n ($id, headset) is not in group $G: the rule did not apply"
		elif [ "$g" = $G ] || (( 0$m & 2 )); then no "$n ($id) is not the headset and the container could write to it"; fi; done
	for id in $IDS; do case "$seen" in *" $id "*) ;; *) no "headset device $id is not on USB";; esac; done
	for d in /sys/class/hidraw/hidraw*; do [ -e "$d" ] || continue; ours "$(hid_id "$d")" && [ ! -e "$NODES/${d##*/}" ] && no "no node for ${d##*/} (headset)"; done
	for n in "$NODES"/hidraw*; do [ -e "$n" ] || { no "no nodes in $NODES: run prep"; break; }
		d=/sys/class/hidraw/${n##*/}; m=$(stat -c %a "$n"); open=0; [ -e "$d" ] && ours "$(hid_id "$d")" && open=1
		[ "$open" = 1 ] && [ "$m" != 660 ] && no "$n is the headset and is closed"; [ "$open" = 0 ] && [ "$m" != 0 ] && no "$n is open and is not the headset"; done
	n=0; [ -z "$PADS" ] || for d in /sys/class/hidraw/hidraw*; do case " $PADS " in *" $(hid_id "$d") "*) n=$((n + 1)) ;; esac; done
	[ $bad = 0 ] && echo "# check ok: only the headset is reachable${PADS:+, plus $n controller(s) connected now}"; }
case "${1:-}" in
prep)
	root prep; do_ install -d -o $G -g $G -m 750 "$DATA"; do_ install -d -m 755 $NODES /run/udev/rules.d
	major=$(awk '$2=="hidraw"{print $1; exit}' /proc/devices)
	for n in $(seq 0 15); do [ -c $NODES/hidraw$n ] || do_ mknod -m 000 $NODES/hidraw$n c "$major" "$n"; do_ chgrp $G $NODES/hidraw$n; done
	if [ "$RUN" = 1 ]; then rule >$RULE || no "could not write $RULE"; else echo "cat >$RULE <<'RULE'"; rule; echo RULE; fi
	do_ udevadm control --reload; do_ udevadm trigger --action=change --settle --subsystem-match=hidraw
	for i in $IDS; do do_ udevadm trigger --action=change --settle --subsystem-match=usb --attr-match=idVendor=${i%:*} --attr-match=idProduct=${i#*:}; done
	[ "$RUN" != 1 ] || { sleep 1; check; } ;;
check) check ;;
cookie)
	root cookie; [ -s "${XAUTHORITY:-}" ] || { echo "set XAUTHORITY to the X session's cookie file" >&2; exit 1; }
	do_ bash -c 'set -eo pipefail; umask 077; rm -f "$1"; trap '\''rm -f "$1"'\'' ERR; xauth -i -f "$3" nlist "$2" | sed "s/^..../ffff/" | xauth -q -f "$1" nmerge -; [ -s "$1" ]; chown '$G:$G' "$1"' cookie $COOKIE "$D" "$XAUTHORITY" ;;
create)
	step=${2:-}; secs=${3:-}; how=${4:-x11}
	case "$step" in gpu|sensors|display|ab|game) ;; *) echo "unknown step '$step'" >&2; exit 2;; esac
	case "$secs" in *[!0-9]*) echo "seconds must be a number" >&2; exit 2;; esac
	case "$how" in x11|direct) ;; *) echo "unknown way '$how'" >&2; exit 2;; esac
	# CPU 0 stays out of the container: a --cpus quota does not limit real-time threads, a CPU set does.
	A=(docker create --name reverb-prueba --pull never --restart no --user $G:$G --network none --read-only --tmpfs /tmp:size=256m --tmpfs "/run/vr:uid=$G,gid=$G,mode=700,size=64m"
	   --cap-drop ALL --security-opt no-new-privileges --ulimit rtprio=99 --ulimit core=0 --memory 6g --memory-swap 6g --pids-limit 512 --cpuset-cpus "1-$(($(nproc --all) - 1))" --stop-timeout 60
	   --device nvidia.com/gpu=all --mount "type=bind,src=$DATA,dst=/data" -e "EXPECT_GPU=${EXPECT_GPU:-RTX 3060 Ti}")
	[ -z "${HMD_MODE:-}" ] || A+=(-e "HMD_MODE=$HMD_MODE")
	if [ "$step" != gpu ]; then
		check
		A+=(--mount type=bind,src=/dev/bus/usb,dst=/dev/bus/usb --device-cgroup-rule 'c 189:* rw' --device-cgroup-rule "c $(awk '$2=="hidraw"{print $1; exit}' /proc/devices):* rw" --mount type=bind,src=/run/udev,dst=/run/udev,readonly)
		for n in $(seq 0 15); do A+=(--mount "type=bind,src=$NODES/hidraw$n,dst=/dev/hidraw$n"); done
	fi
	[ "$step" != game ] || [ "${CONTROLLERS:-0}" != 6dof ] || VR_ENV="$SIXDOF ${VR_ENV:-}"
	if [ "$step" = game ]; then   # the game runs in its own container (game.sh) and reaches Monado through this folder
		[ -d "${IPC:-}" ] || no "game needs IPC, a folder writable by user $G (mode 2770)"
		A+=(--mount "type=bind,src=${IPC:-},dst=/run/ipc" -e XDG_RUNTIME_DIR=/run/ipc -e "VR_ENV=${VR_ENV:-}")
	fi
	case "$step" in display|ab|game)
		if [ "$how" = x11 ]; then [ -f $COOKIE ] && [ -s $COOKIE ] || no "no cookie file $COOKIE: run cookie first"
			A+=(--mount type=bind,src=/tmp/.X11-unix,dst=/tmp/.X11-unix,readonly --mount "type=bind,src=$COOKIE,dst=/tmp/xauth,readonly" -e "DISPLAY=$D" -e XAUTHORITY=/tmp/xauth)
		else [ -n "${VK_DISPLAY:-}" ] || no "direct needs VK_DISPLAY: the first output may be the HDMI one (run it once with VK_DISPLAY=99, a number that does not exist, and Monado logs the list of outputs)"
			A+=(--group-add "$(getent group video | cut -d: -f3)" -e "VK_DISPLAY=${VK_DISPLAY:-}"); fi ;; esac
	[ "$RUN" != 1 ] || [ $bad = 0 ] || { echo "not created" >&2; exit 1; }
	do_ "${A[@]}" "$IMAGE" "$step" ${secs:+"$secs"} ;;
clean)   # every line runs even if one before it failed; the exit code tells
	root clean
	for c in reverb-game reverb-prueba; do if [ "$RUN" != 1 ] || docker container inspect $c >/dev/null 2>&1; then do_ docker stop $c; do_ docker rm -f $c; fi; done
	do_ rm -f $RULE; do_ udevadm control --reload; do_ find /dev/bus/usb -type c -group $G -exec chgrp root '{}' +
	for i in $IDS; do do_ udevadm trigger --action=change --settle --subsystem-match=usb --attr-match=idVendor=${i%:*} --attr-match=idProduct=${i#*:}; done   # gives the host's own mode and group back
	do_ rm -rf $NODES; if [ -d $COOKIE ]; then do_ rmdir $COOKIE; else do_ rm -f $COOKIE; fi
	echo "# if step 3 used X11: restart the graphical session, which is what revokes the cookie" ;;
*) sed -n 2,8p "$0"; exit 2 ;;
esac
exit $bad
