#!/bin/bash
# headset-audio.sh [stop]: keeps the headset's sound going when its USB2 branch drops and comes back.
# The game plays into "reverb", a virtual output that never goes away, so it keeps its stream (game.sh: PULSE_SINK=reverb).
# This loop connects that output to the headset's audio device (0bda:4c15) within a tenth of a second of its return.
# Runtime only, no config file; the desktop's default output stays. Run it as the desktop user; it stays in the foreground.
# End it with "headset-audio.sh stop" (also after Ctrl-C): that removes the outputs it added.
# Needs pactl and a sound server that can load module-alsa-sink (PulseAudio).
# VOL (default 85) is the starting volume in percent; write a number to the file below to change it while it runs.
# LOG (default under XDG_RUNTIME_DIR) gets one line per return of the device.
export XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
F=$XDG_RUNTIME_DIR/reverb-audio.pid; V=$XDG_RUNTIME_DIR/reverb-volume; LOG=${LOG:-$XDG_RUNTIME_DIR/reverb-audio.log}
off() { pactl list short modules | awk -v p="$1" '$0 ~ p{print $1}' | xargs -r -n1 pactl unload-module; }
end='([[:space:]]|$)' # whole arguments only: leave the user's own "reverb..." modules alone
loop_off() { off "source=reverb[.]monitor$end"; off "sink_name=reverb_usb$end"; }
clear_all() { loop_off; off "sink_name=reverb$end"; }
running() { [ -f "$F" ] && ps -o args= -p "$(cat "$F")" | grep -q headset-audio.sh; }
case "${1:-}" in
stop) running && kill "$(cat "$F")"; rm -f "$F"; clear_all; exit ;;
'') if running; then echo "already running; end it with: $0 stop" >&2; exit 1; fi ;;
*) sed -n 2,9p "$0"; exit 2 ;;
esac
[ -s "$V" ] || echo "${VOL:-85}" >"$V"
DEF=$(pactl get-default-sink) || exit 1; clear_all; last=; echo $$ >"$F"
pactl load-module module-null-sink sink_name=reverb rate=48000 channels=2 >/dev/null || exit 1; pactl set-default-sink "$DEF"
while :; do
	n=; for c in /sys/class/sound/card*; do [ "$(cat "$c/device/../idProduct" 2>/dev/null)" = 4c15 ] && n=${c##*card} && dev=$(readlink -f "$c"); done
	if [ -z "$n" ]; then [ -z "$last" ] || { loop_off; last=; }
	elif [ "$dev" != "$last" ] && [ -e "/dev/snd/pcmC${n}D0p" ]; then
		loop_off; DEF=$(pactl get-default-sink)
		if pactl load-module module-alsa-sink "device=hw:$n,0" sink_name=reverb_usb >/dev/null 2>&1; then
			pactl set-default-sink "$DEF"; v=$(tr -cd 0-9 <"$V"); pactl set-sink-volume reverb_usb "$v%"
			pactl load-module module-loopback source=reverb.monitor sink=reverb_usb latency_msec=30 sink_dont_move=true source_dont_move=true >/dev/null && last=$dev
			echo "$(date +%T.%N | cut -c1-12) headset audio on card $n" | tee -a "$LOG"
		fi
	fi
	w=$(tr -cd 0-9 <"$V"); [ "$w" = "${v:-}" ] || [ -z "$last" ] || { v=$w; pactl set-sink-volume reverb_usb "$v%"; }
	sleep 0.1
done
