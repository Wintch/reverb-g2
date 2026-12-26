#!/bin/bash
# host.sh: prints (default) or runs (RUN=1) the exact host commands for the headset test container.
#   host.sh prep              root: data folder, USB rule in /run (gone at reboot), headset-only hidraw nodes
#   host.sh cookie            as the X session's user: a cookie file for step 3 through X11
#   host.sh create <gpu|sensors|display|ab> [seconds] [x11|direct]    then: docker start -a reverb-prueba
#   host.sh clean             root: remove the container, the rule, the nodes and the cookie; the results stay
# Settings: DATA, IMAGE, XUSER_DISPLAY, SKIP_HIDRAW (minors in use by other devices; the headset gets the rest up to 15)
set -eu
DATA=${DATA:-/srv/models-gpu/reverb-prueba}; IMAGE=${IMAGE:-reverb-prueba:1}; D=${XUSER_DISPLAY:-:0}; SKIP=${SKIP_HIDRAW:-0 1}; G=10099
RULE=/run/udev/rules.d/70-reverb-prueba.rules
do_() { if [ "${RUN:-0}" = 1 ]; then "$@"; else printf '%q ' "$@"; echo; fi; }
minors() { local n; for n in $(seq 0 15); do case " $SKIP " in *" $n "*) ;; *) echo "$n";; esac; done; }
case "${1:-}" in
prep)
	do_ install -d -o $G -g $G -m 750 "$DATA"; do_ install -d -m 755 "$DATA-nodes" /run/udev/rules.d
	# Only the two headset devices: HP display board and HoloLens sensors. Any other USB device keeps its permissions.
	do_ sh -c "printf '%s\n' 'SUBSYSTEM==\"usb\", ATTR{idVendor}==\"03f0\", ATTR{idProduct}==\"0580\", GROUP=\"$G\", MODE=\"0660\"' 'SUBSYSTEM==\"usb\", ATTR{idVendor}==\"045e\", ATTR{idProduct}==\"0659\", GROUP=\"$G\", MODE=\"0660\"' > $RULE"
	do_ udevadm control --reload
	major=$(awk '$2=="hidraw"{print $1; exit}' /proc/devices)
	for n in $(minors); do do_ mknod -m 660 "$DATA-nodes/hidraw$n" c "$major" "$n"; do_ chgrp $G "$DATA-nodes/hidraw$n"; done
	echo "# now plug the headset in (or replug it), so that the rule applies" ;;
cookie)
	do_ sh -c "umask 077; xauth nlist $D | sed 's/^..../ffff/' | xauth -f /tmp/reverb-prueba.xauth nmerge - && chmod 644 /tmp/reverb-prueba.xauth" ;;
create)
	step=${2:?step}; secs=${3:-}; how=${4:-x11}
	A=(docker create --name reverb-prueba --restart no --network none --read-only --tmpfs /tmp:size=256m --tmpfs "/run/vr:uid=$G,gid=$G,mode=700,size=64m"
	   --cap-drop ALL --security-opt no-new-privileges --ulimit rtprio=99 --ulimit core=0 --memory 6g --memory-swap 6g --pids-limit 512 --stop-timeout 20
	   --device nvidia.com/gpu=all -v "$DATA:/data")
	if [ "$step" != gpu ]; then
		A+=(-v /dev/bus/usb:/dev/bus/usb --device-cgroup-rule 'c 189:* rw' -v /run/udev:/run/udev:ro)
		for n in $(minors); do A+=(--device "$DATA-nodes/hidraw$n:/dev/hidraw$n:rw"); done
	fi
	case "$step" in display|ab)
		if [ "$how" = x11 ]; then A+=(-v /tmp/.X11-unix:/tmp/.X11-unix:ro -v /tmp/reverb-prueba.xauth:/tmp/xauth:ro -e "DISPLAY=$D" -e XAUTHORITY=/tmp/xauth)
		else A+=(--group-add "$(getent group video | cut -d: -f3)"); fi ;; esac
	do_ "${A[@]}" "$IMAGE" "$step" ${secs:+"$secs"} ;;
clean)
	do_ docker rm -f reverb-prueba || true; do_ rm -f "$RULE" /tmp/reverb-prueba.xauth; do_ udevadm control --reload
	for n in $(minors); do do_ rm -f "$DATA-nodes/hidraw$n"; done; do_ rmdir "$DATA-nodes" ;;
*) sed -n 2,8p "$0"; exit 2 ;;
esac
