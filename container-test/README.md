# Headset test container

Purpose: two things, with a worn Reverb G2 on a shared GPU host and containers that get as little access as each step
needs: run a SteamVR game with the G2 controllers ([Running a game](#running-a-game-with-controllers)), with the hands
in 3DoF or [in 6DoF](#hands-in-6dof), and compare two Basalt versions, "old" (`df6e970`, the pin until 2026-12-27) and
"new" (`805c978`, the pin since). For: whoever runs it and whoever owns that host.
Status (RTX 3060 Ti, NVIDIA 595.112.13, patch `0004` for 90 Hz, X11): steps 1 to 3 pass with the real headset
(`docs/154`); the game step is playable, see [what works](#what-works-and-what-does-not). The scripts of
[hands in 6DoF](#hands-in-6dof), `bluetooth/`, `headset-audio.sh` and `controllers-check.py` are ported from the ones
used in the worn sessions; **these published versions have not been run with the headset**. A step 3 run fails unless
Monado reports the headset's own display mode.

`HMD_MODE` (passed on by `host.sh create`) picks the mode: 2 is 4320x2160 at 60 Hz (default), 1 is 90 Hz, which needs the patched driver
(`patches/nvidia`; tested by us only on RTX 3060 Ti cards). `panelstat.py` logs what the headset reports about its panel. On the stock driver: 60 Hz gives
`backlight=1 refresh=60 bpc=6`; 90 Hz never reports the backlight on (10 s and 25 s runs).
With patch `0004` alone (same version, X11) the headset reports `backlight=1 refresh=90 bpc=8` at 4320x2160, every scene.
Worn on 2026-12-27: good image. Side effect of the patch: the desktop can now light the headset as a 90 Hz monitor. Xfce did so about
2 s after it woke, and Monado then failed with `vkAcquireXlibDisplayEXT: VK_ERROR_UNKNOWN`; `vr.sh` switches that output off first.

| Step | Command | Adds to the previous one | Passes when |
|---|---|---|---|
| 1 | `gpu` | the GPU (CDI) | `finished rc=0` (it needs `EXPECT_GPU`, default "RTX 3060 Ti", to be the card Monado selected), a `poses:` line, and `RESULT live` for old and new if `/data/rec` holds a recording and its `calib.json` (below) |
| 1b | `scene-null.sh 20` (below) | nothing | `finished rc=0`: the real scene was drawn on the card, into no display |
| 2 | `sensors 40` | the headset's USB devices and hidraw nodes | `with tracked position` above 0 for old and new, and a latency line for each |
| 3 | `display 60`, then `ab 120` | the video output | a person sees the scene; nothing else proves it |
| game | `game 1800`, then `game.sh start` | a socket folder for the game's own container; optionally the controllers | `READY for the game`, then the wearer sees and plays the title |

`host.sh` prints the exact host commands (`RUN=1` runs them): `prep`, `check`, `cookie`, `create <step>`, `clean`
(`check` only reads and always runs).
Results go to `DATA` on the host, by default `/srv/reverb-prueba`; set it for every `host.sh` command if you want another folder.
Prerequisites on the host:

- Docker, used as root or by a member of the `docker` group (`host.sh create` and `bluetooth.sh` call it directly).
- The NVIDIA Container Toolkit (from NVIDIA's repository) and its CDI spec, which `--device nvidia.com/gpu=all` needs:
  `sudo nvidia-ctk cdi generate --output=/etc/cdi/nvidia.yaml`, again after a driver change. Older Docker releases also
  need CDI switched on (`"features": {"cdi": true}` in `/etc/docker/daemon.json`).

Build the image first, with the tag `host.sh` expects (`IMAGE`, default `reverb-prueba:2`; it is never pulled):

```
./build-trees.sh ~/reverb-trees        # clones, patches and builds Monado, the player and both Basalts; about 4 GB
T=~/reverb-trees PHOTO=<360 photo.jpg> ./make-context.sh /tmp/reverb-context
docker build -t reverb-prueba:2 /tmp/reverb-context
```

Order: plug the headset in, `prep`, then per step `create`, `docker start -a reverb-prueba`, `docker rm
reverb-prueba`; `cookie` (with `XAUTHORITY` set to the X session's file) before step 3 and the game step; `clean` at the end. After a reboot run `prep` again. With `RUN=1`, `create`
refuses if `check` finds a problem or the cookie is missing.
Monado is built with `patches/monado` and then `patches/monado/controllers-6dof`
(`applies-on-series.txt`), also in a tree made before that series existed (the tree is reset to the base series first).
Rebuild the image after it. Controller position tracking is off unless `WMR_CONSTELLATION_CONTROLLERS=1`, but the
series is **not** inert without it: it also changes how controllers start (initial tilt from the accelerometer, first
commands retried), corrects their gyro bias, caps their orientation prediction at 100 ms, and keeps the headset running
when a Bluetooth controller fails to start or drops (with reconnection).
`make-context.sh` leaves `COMMITS` and `SHA256SUMS` next to the Dockerfile: they say what the binaries are.

The recording of step 1 is optional: `/data/rec` needs `mav0/` in EuRoC layout with four cameras, and `calib.json`, the Basalt
calibration of that headset. For the G2 recordings of the Monado SLAM datasets (MGO) that is `data/msd/msdmg_calib.json` of Basalt.

Step 1b needs no headset either: copy `scene-null.sh` to `/data` and create it with the same limits as step 1:
`./host.sh create gpu | sed 's|--name reverb-prueba |&--entrypoint bash |; s| gpu *$| /data/scene-null.sh 20|'`

## Running a game with controllers

Two containers. `reverb-prueba` (`host.sh create game`, `vr.sh game`) runs only Monado, with the headset, the video
output and Basalt. `reverb-game` (`game.sh`) runs the title and reaches Monado through its socket in the `IPC` folder.

**Put the headset on before starting, and keep it on.** With the headset lying still on a desk the tracker drifted out
of a 3 m anchor radius (`SLAM_SESSION_ANCHOR_RADIUS_CM`, which `vr.sh` does not set by itself) again and again: 19 resets
in under 6 minutes in one session, so a player can start far from the seat. Holding the menu button for 3 s recenters
position and heading, not height (xrizer patch `0001`).

### What you need

- The `reverb-prueba` image above. `vr.sh` and the tracker profiles are inside it: rebuild it after changing them.
- The patched NVIDIA driver for 90 Hz, and an X11 session (the only way tried).
- The `reverb-game:4` image, Steam's own runtime: `./game-image.sh <SteamLinuxRuntime_4 folder>` (Steam downloads that folder
  with any title that uses Proton 11). It fetches nothing; do not redistribute the image.
- On the host: a folder of games (`LIB`), a Proton folder (`PROTON`; tested with Proton Experimental 11.0), xrizer
  built with `patches/xrizer` (`XRIZER`, holding `bin/linux64/vrclient.so`), a folder with `libopenxr_monado.so`
  (`RUNTIME`; `make-context.sh` leaves one in `<context>/vr`), and a Steam install (`STEAMLIB`).
- One prefix per title, `$PREFIX/<appid>`, owned by user 10099, containing a file `dist.lock` that 10099 can write.
  `$PROTON/dist.lock` must exist too: it is where that file is mounted.
- The `IPC` folder, for example `install -d -o 10099 -g 10099 -m 2770 <folder>` as root.
- Root for `RUN=1 ./game.sh start`: it checks folders that only user 10099 can enter, and names whatever is missing.

### Controllers

Pair both with a Bluetooth adapter on the host ([`bluetooth/`](#bluetooth-container); recipe in
[`docs/136`](../docs/136-g2-controllers-system-bluetooth.md)). Tested: a TP-Link UB500 Plus. **Put the adapter near the
player, on a USB extension:** in a rear port of the computer reports were lost for up to 1.9 s at playing distance; on an
extension there was no hole over 0.06 s while playing. RSSI does not predict it.

Set `CONTROLLERS=1` (3DoF) or `CONTROLLERS=6dof` for `host.sh prep`, `check` and `create`. Either makes the udev rule
written by `prep` open the hidraw nodes of the controllers (`045e:066a`, matched by their Bluetooth HID name) in addition
to the headset's, and makes `check` accept them. `check` does not require them to be present; it says how many are
connected. Wake both before starting Monado. `vr.sh` prints Monado's `left:` and `right:` lines: check them.

Before playing, with both controllers awake and moving:

```
sudo python3 -I controllers-check.py 10        # add --light <DATA>/exposure.txt while Monado runs in 6dof
```

```
measuring 10 s, keep both controllers moving
left: <n> reports/s, longest gap <n> ms, battery <n> % (byte <n>)
right: <n> reports/s, longest gap <n> ms, battery <n> % (byte <n>)
```

A moving controller reports at 200 Hz, a resting one at 20 Hz. It warns about a gap over 0.1 s (move the adapter) or a
battery under 25 % (a chosen threshold; `--low`), and exits 1. It only reads the hidraw nodes, so it can run during a
session.

### Order

```
export CONTROLLERS=1 HMD_MODE=1 IPC=/srv/reverb-ipc          # 6dof instead of 1 for hands with position; IPC: the folder made above
sudo env RUN=1 CONTROLLERS=$CONTROLLERS ./host.sh prep
sudo env RUN=1 XAUTHORITY=<the X session's file> ./host.sh cookie
VR_ENV="XRT_COMPOSITOR_SCALE_PERCENTAGE=85 U_PACING_APP_PIPELINED=false" RUN=1 ./host.sh create game 1800
docker start -a reverb-prueba                                 # headset on; wait for READY for the game

# second terminal
sudo env RUN=1 LIB=... PROTON=... PREFIX=... XRIZER=... RUNTIME=... STEAMLIB=... IPC=/srv/reverb-ipc \
	./game.sh start <appid> "<title folder>/<game>.exe"   # without RUN=1 it only prints the command
docker logs -f reverb-game

# end
RUN=1 ./game.sh stop
docker stop reverb-prueba; docker rm reverb-prueba
sudo env RUN=1 ./host.sh clean
```

The seconds given to `create game` (default 1800) are how long Monado stays up; then it stops, whether or not the game
is still running. Run `game.sh stop` also after a game that exited on its own, or the next `start` fails on the container
name. `host.sh clean` removes both containers.

### Settings of the game step (`host.sh create game`)

| Setting | What it does |
|---|---|
| `CONTROLLERS` | 1 = open the controllers, as above; `6dof` = also the settings of [hands in 6DoF](#hands-in-6dof). Default 0 |
| `IPC` | Required. Host folder mounted as `XDG_RUNTIME_DIR` of the Monado container; the socket in it is set to mode 660 |
| `HMD_MODE` | 1 = 90 Hz, 2 = 60 Hz (default) |
| `VR_ENV` | `VAR=value` words for Monado, separated by spaces (a value cannot contain one). They come after the defaults below and override them |
| `BASALT_CFG` | A word inside `VR_ENV`: tracker profile, `new` (default) or `P2` (`scripts/basalt-variants/P2.json`) |
| `SLAM_THREADS` | A word inside `VR_ENV`: Basalt threads, default 4 |
| `WMR_CONSTELLATION_CONTROLLERS` | A word inside `VR_ENV`: 1 = position of the hands from the cameras, default 0; `CONTROLLERS=6dof` sets it |

The step uses the new Basalt and these defaults: `WMR_STICK_DEADZONE=0.15`, `U_PACING_APP_PIPELINED=true`,
`U_PACING_APP_USE_MIN_FRAME_PERIOD=true` (the three `scripts/jack-in-wayland.sh` sets) and
`XRT_COMPOSITOR_SCALE_PERCENTAGE=100` (Monado's own default is 140).

A title's profile in `scripts/vr-launcher.py` can be copied into `VR_ENV`, with exceptions that `vr.sh` overrides
without a message: `WMR_SLAM` (1), `VIT_SYSTEM_LIBRARY_PATH`, `SLAM_CONFIG` (use
`BASALT_CFG`), `SLAM_CONFIG_PIPELINE_ONLY`, `SLAM_FILTER`, `SLAM_FILTER_ROT_MIN_CUTOFF`, `SLAM_WRITE_CSVS` and
`SLAM_CSV_PATH`.

Hands are 3DoF by default: rotation is tracked, position is estimated.

### Hands in 6DoF

```
export CONTROLLERS=6dof HMD_MODE=1 IPC=/srv/reverb-ipc
```

and follow [Order](#order); `VR_ENV` of that example is not needed. `create game` then puts these words before yours in
`VR_ENV` (yours override them; `SIXDOF` in `host.sh`), the ones used in the worn sessions:

```
XRT_COMPOSITOR_SCALE_PERCENTAGE=85 U_PACING_APP_PIPELINED=false SLAM_QUAT_NORM_CHECK=1 SLAM_SESSION_ANCHOR_RADIUS_CM=300
WMR_CAM_TS_MID_EXPOSURE=1 SLAM_PREDICTION_TYPE=2 SLAM_PRED_FREEZE_POSITION=1 SLAM_PRED_POSITION_HORIZON_MS=60
SLAM_CORRECTION_SPREAD_MS=25 SLAM_CORRECTION_AVG_N=3 VIT_QUEUE_DEPTH=1 WMR_CONSTELLATION_CONTROLLERS=1
WMR_CONSTELLATION_TRACKER_GRAVITY_GATE_DEG=30 WMR_CONTROLLER_SOLVE_YAW_CORRECT=0.05 WMR_CONSTELLATION_YAW_PRIOR_DEG=60
WMR_CONSTELLATION_SEED_PRIOR=1 WMR_CONSTELLATION_HOLD_MS=600000 WMR_CONSTELLATION_POS_FILTER=2
WMR_CONTROLLER_POS_HORIZON_MS=50 WMR_CONTROLLER_POS_CAM_HOLD_MS=30 WMR_CONTROLLER_GRAVITY_PULL=1
WMR_CONTROLLER_CAM_EXPOSURE_US=2000 WMR_CONTROLLER_CAM_EXPOSURE_FILE=/data/exposure.txt
```

- `WMR_CONTROLLER_GRAVITY_PULL=1` keeps the hands from freezing or tilting while they move.
- `WMR_CONTROLLER_POS_CAM_HOLD_MS=30` keeps the position on one camera: less jitter.
- Controller camera exposure stays at 2000 us. With the light on, 4000 and 6000 us were far worse (room light, not LEDs).
  `vr.sh` writes `manual 2000` to `<DATA>/exposure.txt`; writing another value there takes effect while running, and
  `<DATA>/exposure.txt.status` reports exposure, room light, blobs and solves per second of each hand.
- LED level: leave the power-on one. A controller keeps the last level it was sent until it is power-cycled.
- Left-hand gyro options: leave them off (on the tested unit they make the axes worse).

**Expected:** `left:` and `right:` name the two controllers, then `READY for the game`. Hold both in front of the headset
for a moment; Monado's log (`game.log` in the run folder) shows `yaw lock ACQUIRED` for each hand, and the hands follow.

**Not included:** two of the titles below were played with a hand tilt of 50 degrees,
[`XRIZER_HAND_TILT_FILE`](../patches/xrizer/README.md#hand-pitch) (xrizer patch `0018`); `game.sh` does not pass it to the
game's container yet. The worn sessions started the title with Proton in the Steam Linux Runtime, not with
`game.sh`, which has not been run with hands in 6DoF.

### `game.sh`

`game.sh start <appid> <exe path under LIB>` and `game.sh stop`. `RUN=1` runs the command, otherwise it is printed.

| Setting | What it is | Mounted |
|---|---|---|
| `LIB` | Games. The working directory is the exe's folder | read-only |
| `PROTON` | A Proton folder | read-only, except `dist.lock` (the prefix's file) |
| `PREFIX` | Parent of the prefixes; `$PREFIX/<appid>` is used | writable |
| `XRIZER` | SteamVR (OpenVR) to OpenXR | read-only |
| `RUNTIME` | `libopenxr_monado.so` | read-only |
| `IPC` | The same folder given to `host.sh` | writable |
| `STEAMLIB` | A Steam install: only `linux64/` and `linux32/steamclient.so`, because Proton stops without them. No account or login files | read-only |
| `PULSE` | Optional, a PulseAudio socket. Without it the game has no sound | socket |
| `PULSE_SINK` | Optional, with `PULSE`: the sink to play on | |
| `IMAGE` | The runtime image, default `reverb-game:4`; never pulled | |
| `XUSER_DISPLAY`, `COOKIE` | The X display (`:0`) and the cookie file made by `host.sh cookie` | read-only |

The game runs as user 10099 with no network, no capabilities, `no-new-privileges`, a read-only root, 10 GB of memory,
1024 processes and the GPU. Unlike the Monado container it is not kept off CPU 0.

**What it can reach:** the GPU; its prefix; the `IPC` folder, writable, with Monado's socket; the X server, through its
socket and cookie, **which is the same as controlling that session**; with `PULSE`, also the other sounds and the
microphone of that audio session. **What it cannot:** the network, the headset's and controllers' USB and hidraw
devices, a Steam client or account, and other host files than the ones listed. It gets its input and poses from Monado.

Proton writes a log only with `GAME_LOG=1`, in `$PREFIX/<appid>/log` (leave it off to play: it costs frames,
[docs/27](../docs/27-verbose-logging-survey.md)); Monado's is `game.log` in the newest run folder under `DATA`. The
`Delivered frame ... late` lines of `U_PACING_APP_LOG=debug` compare with the pacer's estimate; to count lost frames see
[docs/32](../docs/32-measurement-toolkit.md#late-frames-are-not-lost-frames).

A game started outside a container can use the same socket (`XDG_RUNTIME_DIR` pointing at `IPC`, with access to the
folder's group); these scripts do not set that up.

### What works and what does not

Worn, Monado `735e29e4e` with `patches/monado` (and the controller series for 6DoF), Basalt `805c978`, xrizer, Proton
Experimental.

**Hands in 6DoF** (one headset, one wearer):

| Title | Result | Hand tilt |
|---|---|---|
| I Expect You To Die (587430) | playable with both hands | 50 deg |
| Propagation VR (1363430) | playable | 50 deg |
| Blast the Past (943170) | both hands playable | 0 |

Reach by distance, with the figures: [docs/03](../docs/03-controllers.md#reach).

- Hands track up to about 70 % of the arm's length in any direction; slow and medium movement almost perfect.
- Fast movement loses a hand even close to the headset; it recovers quickly. At 240-400 deg/s a position newer than
  0.12 s existed 60 % (left) and 48 % (right) of the time, from 3-5 s of data.
- Open: reach past 65 cm, near hands (an earlier session had 63-90 % solvable at 15-25 cm but 23-52 % kept), fast movement.
- **Late frames in the log:** the game delivers 90 fps while about 6 of 10 frames are logged as later than the pacer
  predicted. That is a comparison with an estimate, not a count of lost frames
  ([how to count them](../docs/32-measurement-toolkit.md#late-frames-are-not-lost-frames)).

**Both modes:**

- All buttons, triggers, grips and sticks work on both controllers, with the left and right roles assigned. Vibration is
  opt-in (`WMR_BT_HAPTICS=1`, patch `0120`) and not tried on hardware.
- **Aircar (1073390) in the game container**, 3DoF hands, 85 % scale, `U_PACING_APP_PIPELINED=false`: some latency,
  barely any redraw, position drifts a little over time, otherwise very good. Without the dead zone, pacer and scale
  defaults above: stick drift and strong redraw.
- **The tracker part of Aircar's own recipe** (`docs/80` has the rest): `BASALT_CFG=P2 SLAM_THREADS=6
  WMR_CAM_TS_MID_EXPOSURE=1` in `VR_ENV`.
- **P2 is not a general setting:** in Propagation VR, with 4 threads, the head position ran away by about 30 m in the
  first seconds, while the headset was being put on. Use the general profile with `SLAM_SESSION_ANCHOR_RADIUS_CM=300`.
- **Propagation VR (1363430)**, game outside a container, 3DoF hands: at 100 % scale 40.6 % of 16633 frames were late,
  12.9 % by more than 1 ms (card at 198 W of a 200 W limit); at 85 % scale 6.8 % of 24115 were late by more than 1 ms,
  with no visible redraw but more latency. The two sessions were not identical play.
- **Propagation VR does not run in the game container:** without a running Steam client it asks to be started through
  Steam and exits (code 53). We do not work around that check.
- **USB:** the headset's USB2 branch (audio and companion device) drops and comes back, at times every few tens of
  seconds; the cameras are on a separate USB3 link. Sound: [`headset-audio.sh`](#sound). The lever that worked is
  replugging the cable at the computer end, same port, same side, after 10 s unplugged; or wired headphones on the
  computer. If the USB3 branch is lost, tracking dies; replug the same way.

## Sound

`./headset-audio.sh` on the desktop user's session, before the game; it stays in the foreground, so use its own terminal.
`./headset-audio.sh stop` afterwards. It creates the output `reverb` (give `game.sh` `PULSE=<socket> PULSE_SINK=reverb`)
and reconnects it to the headset each time the headset's audio device returns. A sound loop of this design brought the
sound back 0.1-0.2 s after the device (5 of 5); this script is its port and has not been run with the headset. The 2-3 s
of the USB itself remain. Volume starts at 85 % (`VOL`). It needs `pactl` and `module-alsa-sink` (PulseAudio).

## Bluetooth container

BlueZ for the controllers, apart from the host's: host network, `NET_ADMIN` and `NET_BIND_SERVICE` only,
`no-new-privileges`, `/dev/uhid`, no host D-Bus. It was not tried next to a host `bluetoothd` on the same adapter: on a
desktop that runs one, stop it first (`sudo systemctl stop bluetooth`) and start it again after `bluetooth.sh down`
(these two steps are not tried with these scripts).

```
docker build -t reverb-bt:1 bluetooth
bluetooth/bluetooth.sh up          # creates BT_DATA (default /srv/reverb-bt, root only) with sudo; prints "Powered: yes"
bluetooth/bluetooth.sh pair        # once; waits 300 s
bluetooth/bluetooth.sh down        # ends it; the adapter is powered off
```

Pairing: run `pair`, then for each controller switch it off and on and hold the button inside the battery compartment for
about 3 s (slow LED pulse). `pair.py` finds them by name and pairs in the order that works (`bluetoothctl pair` does
not). On `BONDED and trusted` switch that controller off and on. The pairing stays in `BT_DATA`, which holds the link keys:
keep it private. Controllers paired here are no longer paired with the headset's radio.

## Limits in every step

These are the limits of the `reverb-prueba` container; the game container's are [above](#gamesh).

User 10099 with no capabilities, `no-new-privileges`, no network, read-only root, no restart, 6 GB. Real-time
threads come from `--ulimit rtprio=99`, so `SYS_NICE` is not needed; CPU 0 is left out of the container because a
`--cpus` quota does not limit real-time threads. Writable: `/data` and two tmpfs, plus the `IPC` folder in the game step.

USB: `/dev/bus/usb` is mounted because the headset re-enumerates. The device rule covers the whole USB major, so
file permissions do the limiting: a udev rule in `/run` gives group 10099 only `03f0:0580` and `045e:0659`. With
`CONTROLLERS=1` or `6dof` the controllers add hidraw nodes only, no USB device.

hidraw: the headset's number moves while the service runs (`docs/61`), so passing only the numbers of the moment
would break the reconnection, and passing a range would hand over whatever lands there. Instead, 16 closed nodes
(mode 000) in `/dev/reverb-prueba` are mounted, and the same udev rule opens the one the headset is behind and
closes it when it leaves (the controllers' nodes are opened by the same rule). `check` compares both against `/sys` and fails on any other reachable device.

## Stopping

`docker stop` ends any step: the scene first (in the game step, stop the game before it), then the service with SIGTERM, which switches the panel off. If the
service had to be killed or crashed, it is started once more only to switch the panel off. The limit is 60 s.
Never use `docker rm -f` on a running container: the panel stays lit.

## Step 3: two ways to reach the video output

- `x11` (used on our rigs without a container): Monado takes the output through the host's X server with
  `VK_EXT_acquire_xlib_display` (`comp_window_direct_nvidia.c`). It needs the X socket and its cookie, which is
  the same as controlling that session. The cookie file is readable only by user 10099 (and root); restarting
  the graphical session afterwards is what revokes it. Only the headset's output (by EDID) is released.
- `direct`: `XRT_COMPOSITOR_FORCE_VK_DISPLAY` uses only `VK_KHR_display` (`comp_window_vk_display.c`), no X at
  all. The host's graphical session has to be stopped, and the container joins the `video` group for
  `/dev/dri/card*`. **Never tried here**: the driver may keep the display for its console, and upstream marks the
  frame timing of this path as untested. `VK_DISPLAY=99` prints the list of outputs; there is no default, output 0 may be a monitor.

60 Hz by default; `HMD_MODE=1` gives 90 Hz and needs the patched driver (`patches/nvidia/`). The panel flickers at 60 Hz by design.

## Blind comparison

`ab` runs A B B A. Which one is new is random and written to `/data/<run>/key.txt`. The round folders and logs
give it away too: write the verdict before opening anything in `/data/<run>`. Then `python3 -I timing.py /data/<run>/[1-4]-*` gives latency and pose rate per round.
