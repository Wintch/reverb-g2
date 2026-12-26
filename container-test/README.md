# Headset test container

Purpose: compare the current and the new Basalt (`docs/154`) with a worn Reverb G2 on a shared GPU host, giving
the container as little access as each step needs. For: whoever runs the test and whoever owns that host.
Status (2026-12-26): step 1 and the permissions tested in a container **without GPU or headset**; steps 2 and 3
have never run in a container.

| Step | Command | Adds to the previous one | Passes when |
|---|---|---|---|
| 1 | `gpu` | the GPU (CDI) | `finished rc=0`, a `poses:` line, and `RESULT live` for old and new if `/data/rec` holds a recording |
| 2 | `sensors 40` | the headset's USB devices and hidraw nodes | `with tracked position` above 0 for old and new, and a latency line for each |
| 3 | `display 60`, then `ab 120` | the video output | a person sees the scene; nothing else proves it |

`host.sh` prints the exact host commands (`RUN=1` runs them): `prep`, `create <step>`, `cookie`, `clean`.
`make-context.sh <dir>` gathers the binaries for the Dockerfile; `COMMITS` and `SHA256SUMS` there say what they are.

## Limits in every step

User 10099 with no capabilities, `no-new-privileges`, no network, read-only root, no restart, 6 GB. Real-time
threads come from `--ulimit rtprio=99`, so `SYS_NICE` is not needed. Writable: `/data` and two tmpfs.

USB: `/dev/bus/usb` is mounted because the headset re-enumerates. The device rule covers the whole USB major, so
file permissions do the limiting: a udev rule in `/run` (gone at reboot) gives group 10099 only `03f0:0580` and
`045e:0659`. **Check first that no other USB node is world-writable** (`find /dev/bus/usb -type c -perm -o+w`):
the container could open it. hidraw: nodes are created beforehand for every minor except the ones in use, so the
existing devices are not reachable at all.

## Step 3: two ways to reach the video output

- `x11` (used on our rigs without a container): Monado takes the output through the host's X server with
  `VK_EXT_acquire_xlib_display` (`comp_window_direct_nvidia.c`). It needs the X socket and its cookie, which is
  the same as controlling that session.
- `direct`: `XRT_COMPOSITOR_FORCE_VK_DISPLAY` uses only `VK_KHR_display` (`comp_window_vk_display.c`), no X at
  all. The host's graphical session has to be stopped, and the container joins the `video` group for
  `/dev/dri/card*`. **Never tried here**: the driver may keep the display for its console, and upstream marks the
  frame timing of this path as untested. `VK_DISPLAY=99` prints the list of outputs; the default is 0.

60 Hz only: 90 Hz needs the kernel module patches (`patches/nvidia/`). The panel flickers at 60 Hz by design.

## Blind comparison

`ab` runs A B B A. Which one is new is random and only in `/data/<run>/key.txt`: write the verdict before opening
it. Then `python3 -I timing.py /data/<run>/[1-4]-*` gives latency and pose rate per round.
