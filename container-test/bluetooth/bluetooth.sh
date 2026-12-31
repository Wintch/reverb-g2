#!/bin/bash
# bluetooth.sh up [hidraw nodes...] | pair [seconds] | down      BlueZ in its own container for the G2 controllers (README.md)
#   docker build -t reverb-bt:1 <this folder>      first
# BT_DATA (default /srv/reverb-bt) keeps the pairing, which contains the Bluetooth link keys (root only), and bluetoothd's log.
set -u
BT_DATA=${BT_DATA:-/srv/reverb-bt}; IMAGE=${IMAGE:-reverb-bt:1}
case "${1:-}" in
up) shift; docker rm -f reverb-bt >/dev/null 2>&1
	sudo install -d -m 700 -o root -g root "$BT_DATA" "$BT_DATA/bluetooth" "$BT_DATA/log"
	A=(); for n in "$@"; do A+=(--device "/dev/$n"); done
	docker run -d --name reverb-bt --pull never --restart no --network host --cap-drop ALL --cap-add NET_ADMIN --cap-add NET_BIND_SERVICE \
		--security-opt no-new-privileges --cpus 1 --memory 512m --pids-limit 128 --device /dev/uhid "${A[@]}" \
		-v "$BT_DATA/bluetooth:/var/lib/bluetooth" -v "$BT_DATA/log:/data" "$IMAGE" >/dev/null && sleep 5 && docker logs reverb-bt 2>&1 | tail -8 ;;
pair) docker exec reverb-bt python3 -I /opt/bt/pair.py "${2:-300}" ;;
down) docker stop -t 8 reverb-bt; docker rm reverb-bt ;;
*) sed -n 2,4p "$0"; exit 2 ;;
esac
