# Headset test container

Purpose: compare the current and the new Basalt (`docs/154`) with a worn Reverb G2 on a shared GPU host, giving
the container as little access as each step needs. For: whoever runs the test and whoever owns that host.
Status (2026-12-27, image `reverb-prueba:2`): steps 1 and 1b passed on an RTX 3060 Ti (driver 595.112.13, CDI), no
headset; the permissions tested in a container without one; the logic of steps 2 and 3 (wake, rounds, stop, panel off) tested against a scripted stand-in for the
service. Steps 2 and 3 have never run with the real headset in a container.

| Step | Command | Adds to the previous one | Passes when |
|---|---|---|---|
| 1 | `gpu` | the GPU (CDI) | `finished rc=0` (it needs `EXPECT_GPU`, default "RTX 3060 Ti", to be the card Monado selected), a `poses:` line, and `RESULT live` for old and new if `/data/rec` holds a recording |
| 1b | `scene-null.sh 20` (below) | nothing | `finished rc=0`: the real scene was drawn on the card, into no display |
| 2 | `sensors 40` | the headset's USB devices and hidraw nodes | `with tracked position` above 0 for old and new, and a latency line for each |
| 3 | `display 60`, then `ab 120` | the video output | a person sees the scene; nothing else proves it |

`host.sh` prints the exact host commands (`RUN=1` runs them): `prep`, `check`, `cookie`, `create <step>`, `clean`.
Order: plug the headset in, `prep`, then per step `create`, `docker start -a reverb-prueba`, `docker rm
reverb-prueba`; `cookie` (with `XAUTHORITY` set to the X session's file) before step 3; `clean` at the end. After a reboot run `prep` again. With `RUN=1`, `create`
refuses if `check` finds a problem or the cookie is missing.
`make-context.sh <dir>` gathers the binaries for the Dockerfile; `COMMITS` and `SHA256SUMS` there say what they are.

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

60 Hz only: 90 Hz needs the kernel module patches (`patches/nvidia/`). The panel flickers at 60 Hz by design.

## Blind comparison

`ab` runs A B B A. Which one is new is random and only in `/data/<run>/key.txt`: write the verdict before opening
it. Then `python3 -I timing.py /data/<run>/[1-4]-*` gives latency and pose rate per round.
