# Headset test container

Purpose: compare two Basalt versions, "old" (`df6e970`, the pin until 2026-12-27) and "new" (`805c978`, the pin since), with a worn Reverb G2 on a shared GPU host, giving
the container as little access as each step needs. For: whoever runs the test and whoever owns that host.
Status (2026-12-27, RTX 3060 Ti, NVIDIA 595.112.13, CDI): all steps pass with the real headset. The blind
comparison was run at 90 Hz; of its four rounds only the first two, one per version, were worn and moving (`docs/154`). The first runs with the headset found four faults in `vr.sh`, all fixed: it read Monado's log
before Monado had chosen the headset; it looked for the display in `/sys/class/drm`, which this driver leaves empty
under X11; it skipped the wake-up when X still listed the output of the previous round; and it accepted a scene that
Monado had drawn in a desktop window. A step 3 run now fails unless Monado reports the headset's own display mode.

`HMD_MODE` (passed on by `host.sh create`) picks the mode: 2 is 4320x2160 at 60 Hz (default), 1 is 90 Hz, which needs the patched driver
(`patches/nvidia`). `panelstat.py` logs what the headset reports about its panel. On the stock driver: 60 Hz gives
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

`host.sh` prints the exact host commands (`RUN=1` runs them): `prep`, `check`, `cookie`, `create <step>`, `clean`.
Results go to `DATA` on the host, by default `/srv/reverb-prueba`; set it for every `host.sh` command if you want another folder.
Build the image first, with the tag `host.sh` expects (`IMAGE`, default `reverb-prueba:2`; it is never pulled):

```
./build-trees.sh ~/reverb-trees        # clones, patches and builds Monado, the player and both Basalts; about 4 GB
T=~/reverb-trees PHOTO=<360 photo.jpg> ./make-context.sh /tmp/reverb-context
docker build -t reverb-prueba:2 /tmp/reverb-context
```

Order: plug the headset in, `prep`, then per step `create`, `docker start -a reverb-prueba`, `docker rm
reverb-prueba`; `cookie` (with `XAUTHORITY` set to the X session's file) before step 3; `clean` at the end. After a reboot run `prep` again. With `RUN=1`, `create`
refuses if `check` finds a problem or the cookie is missing.
`make-context.sh` leaves `COMMITS` and `SHA256SUMS` next to the Dockerfile: they say what the binaries are.

The recording of step 1 is optional: `/data/rec` needs `mav0/` in EuRoC layout with four cameras, and `calib.json`, the Basalt
calibration of that headset. For the G2 recordings of the Monado SLAM datasets (MGO) that is `data/msd/msdmg_calib.json` of Basalt.

Step 1b needs no headset either: copy `scene-null.sh` to `/data` and create it with the same limits as step 1:
`./host.sh create gpu | sed 's|--name reverb-prueba |&--entrypoint bash |; s| gpu *$| /data/scene-null.sh 20|'`

## Limits in every step

User 10099 with no capabilities, `no-new-privileges`, no network, read-only root, no restart, 6 GB. Real-time
threads come from `--ulimit rtprio=99`, so `SYS_NICE` is not needed; CPU 0 is left out of the container because a
`--cpus` quota does not limit real-time threads. Writable: `/data` and two tmpfs.

USB: `/dev/bus/usb` is mounted because the headset re-enumerates. The device rule covers the whole USB major, so
file permissions do the limiting: a udev rule in `/run` gives group 10099 only `03f0:0580` and `045e:0659`.

hidraw: the headset's number moves while the service runs (`docs/61`), so passing only the numbers of the moment
would break the reconnection, and passing a range would hand over whatever lands there. Instead, 16 closed nodes
(mode 000) in `/dev/reverb-prueba` are mounted, and the same udev rule opens the one the headset is behind and
closes it when it leaves. `check` compares both against `/sys` and fails on any other reachable device.

## Stopping

`docker stop` ends any step: the scene first, then the service with SIGTERM, which switches the panel off. If the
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
