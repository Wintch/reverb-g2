#!/bin/bash
# Private system bus and bluetoothd for this container only; ends and powers the adapter off on stop.
mkdir -p /run/dbus; dbus-daemon --config-file=/opt/bt/dbus.conf --fork
/usr/libexec/bluetooth/bluetoothd -n > /data/bluetoothd.log 2>&1 & B=$!
trap 'bluetoothctl power off >/dev/null; kill $B; exit 0' TERM INT
sleep 2; bluetoothctl power on; bluetoothctl pairable on; bluetoothctl show | grep -E 'Powered|Pairable'
while kill -0 $B 2>/dev/null; do sleep 1; done
