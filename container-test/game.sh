#!/bin/bash
# game.sh: run a SteamVR title in its own container, against the Monado of host.sh's `game` step. No Steam client, no network.
#   game.sh start <appid> <exe under LIB>    prints (default) or runs (RUN=1) the exact command
#   game.sh stop                             ends the game; Monado keeps running
# Settings (folders on the host):
#   LIB      games, read-only                          PROTON   a Proton folder, read-only except its lock file
#   PREFIX   one Wine prefix per appid, writable       XRIZER   folder with bin/linux64/vrclient.so, read-only
#   RUNTIME  folder with libopenxr_monado.so           IPC      the same folder given to host.sh
#   STEAMLIB a Steam install; only linux64/ and linux32/steamclient.so are shared, read-only (Proton stops without them). No account or login files
#   PULSE    optional: a PulseAudio socket. With it the game can also reach the other sounds and the microphone of that session
#   GAME_LOG=1 writes Proton's log to <prefix>/log; GAME_WINEDEBUG picks its channels (+seh,+unwind only to debug a crash:
#            a game that walks its own stack then writes tens of MB/s, see docs/27)
#   IMAGE    Steam's own runtime as an image (default reverb-game:4), see README.md     XUSER_DISPLAY as in host.sh, COOKIE the file its cookie step makes
#   PULSE_SINK  optional: the output the game plays on
# The game sees: the GPU, that one X server (which is the same as controlling that session), Monado's socket and its own prefix.
set -u
IMAGE=${IMAGE:-reverb-game:4}; D=${XUSER_DISPLAY:-:0}; COOKIE=${COOKIE:-/run/reverb-prueba.xauth}; G=10099; RUN=${RUN:-0}
do_() { if [ "$RUN" = 1 ]; then "$@"; else printf '%q ' "$@"; echo; fi; }
case "${1:-}" in
start)
	id=${2:?appid}; exe=${3:?exe under LIB}; P=${PREFIX:?}/$id
	for v in LIB PROTON XRIZER RUNTIME IPC STEAMLIB; do [ -d "${!v:-}" ] || { echo "$v is not a folder" >&2; exit 1; }; done
	if [ "$RUN" = 1 ]; then w=   # say which one is missing; root, because the prefix and the IPC folder belong to user $G
		[ "$(id -u)" = 0 ] || w+=" root;"; [ -f "$LIB/$exe" ] || w+=" $LIB/$exe;"; [ "$(stat -c %u "$P" 2>/dev/null)" = $G ] || w+=" the folder $P, owned by $G;"
		[ -f "$P/dist.lock" ] || w+=" $P/dist.lock (an empty file owned by $G);"; [ -f "$PROTON/dist.lock" ] || w+=" $PROTON/dist.lock (start this Proton once from Steam);"
		[ -f "$STEAMLIB/linux64/steamclient.so" ] && [ -f "$STEAMLIB/linux32/steamclient.so" ] || w+=" steamclient.so in $STEAMLIB;"
		[ -f "$COOKIE" ] && [ -s "$COOKIE" ] || w+=" the cookie $COOKIE;"; [ -S "$IPC/monado_comp_ipc" ] || w+=" Monado's socket in $IPC;"
		[ -z "$w" ] || { echo "missing:$w" >&2; exit 1; }; fi
	A=(docker run -d --name reverb-game --pull never --restart no --user $G:$G --network none --read-only --cap-drop ALL
	   --security-opt no-new-privileges --memory 10g --memory-swap 10g --pids-limit 1024 --shm-size 1g --stop-timeout 15
	   --tmpfs /tmp:size=512m,mode=1777 --device nvidia.com/gpu=all
	   --mount "type=bind,src=$LIB,dst=/games,readonly" --mount "type=bind,src=$PROTON,dst=/proton,readonly"
	   --mount "type=bind,src=$P,dst=/prefix" --mount "type=bind,src=$P/dist.lock,dst=/proton/dist.lock"
	   --mount "type=bind,src=$XRIZER,dst=/xrizer,readonly" --mount "type=bind,src=$RUNTIME,dst=/monado,readonly" --mount "type=bind,src=$IPC,dst=/run/ipc"
	   --mount type=bind,src=/tmp/.X11-unix,dst=/tmp/.X11-unix,readonly --mount "type=bind,src=$COOKIE,dst=/run/xauth,readonly"
	   -e "DISPLAY=$D" -e XAUTHORITY=/run/xauth -e XDG_RUNTIME_DIR=/run/ipc -e HOME=/prefix/home -e XDG_STATE_HOME=/prefix/state
	   -e XR_RUNTIME_JSON=/prefix/monado.json -e VR_OVERRIDE=/xrizer -e VR_PATHREG_OVERRIDE=/prefix/openvrpaths.vrpath -e IPC_IGNORE_VERSION=1
	   -e STEAM_COMPAT_DATA_PATH=/prefix -e STEAM_COMPAT_CLIENT_INSTALL_PATH=/steam -e "STEAM_COMPAT_APP_ID=$id" -e "SteamAppId=$id" -e "SteamGameId=$id")
	[ "${GAME_LOG:-0}" != 1 ] || A+=(-e PROTON_LOG=1 -e PROTON_LOG_DIR=/prefix/log
	   -e "WINEDEBUG=${GAME_WINEDEBUG:-+timestamp,+pid,+tid,+threadname,+debugstr,+loaddll}")
	for b in 64 32; do A+=(--mount "type=bind,src=$STEAMLIB/linux$b/steamclient.so,dst=/steam/linux$b/steamclient.so,readonly"); done
	[ -z "${PULSE:-}" ] || A+=(--mount "type=bind,src=$PULSE,dst=/run/pulse.sock" -e PULSE_SERVER=unix:/run/pulse.sock ${PULSE_SINK:+-e "PULSE_SINK=$PULSE_SINK"})
	do_ "${A[@]}" -w "/games/$(dirname "$exe")" "$IMAGE" bash -c 'mkdir -p /prefix/{home/.steam,state,log}
		ln -sfn /steam/linux64 /prefix/home/.steam/sdk64; ln -sfn /steam/linux32 /prefix/home/.steam/sdk32   # where Proton looks
		printf "{\"file_format_version\":\"1.0.0\",\"runtime\":{\"name\":\"Monado\",\"library_path\":\"/monado/libopenxr_monado.so\"}}\n" >/prefix/monado.json
		printf "{\"config\":[\"/prefix/home\"],\"external_drivers\":null,\"jsonid\":\"vrpathreg\",\"log\":[\"/prefix/log\"],\"runtime\":[\"/xrizer\"],\"version\":1}\n" >/prefix/openvrpaths.vrpath
		exec /proton/proton waitforexitandrun "$1"' _ "/games/$exe" ;;
stop) do_ docker stop reverb-game; do_ docker rm reverb-game ;;
*) sed -n 2,13p "$0"; exit 2 ;;
esac
