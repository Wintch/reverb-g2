# 155 — Release 1: what works, how it compares, what comes next (2026-12-30)

**Purpose:** say what this first release is for, what was measured, and what was not. **For:** G2 owners, players, and
OpenXR / OpenVR researchers. **Status:** Release 1, state of 2026-12-30. One rig, one headset, one wearer.

## 1. What this is for

The HP Reverb G2 is a good headset with no vendor behind it. The aim is to use it on Linux, with code anyone can read and change.

When this work began, in August 2026, Oasis, the driver that keeps these headsets working, was for Windows only. Its Linux version was
[announced on 2026-09-06](https://store.steampowered.com/news/app/3824490) as a preview and became stable with 1.0.4 on 2026-10-09. Owners now have two
ways to use a G2 on Linux: Oasis inside SteamVR, and this one, built on OpenXR with an open runtime, open tracking and an open OpenVR layer.

- **Owners:** another way to use hardware that already exists.
- **Players:** SteamVR (OpenVR) titles on Monado through xrizer, without SteamVR. OpenXR titles run on Monado directly.
- **Researchers:** an open stack where a title can be swapped under a running runtime, frames counted and recordings replayed.

Open here: Monado, Basalt and xrizer, with our changes published as [patches](../patches/); a few Monado ones are merged upstream, most are not. Not open:
NVIDIA's user-space driver (we patch its open kernel modules), the Steam client (Propagation VR needs it), and the games.

## 2. What works in Release 1

Measured on 2026-12-30: RTX 3060 Ti at a 200 W limit, 90 Hz, 2160x2160 per eye at 100 % scale, both hands in 6DoF, no
SteamVR, X11, NVIDIA 595.112.13 with patch 0004. The State column is the wearer's judgement; counts taken with nobody wearing
say so. Unless a row says otherwise, counts used a 4 ms pacer margin (default 2 ms,
[32](32-measurement-toolkit.md#late-frames-are-not-lost-frames)). **No title has been played for 30 minutes in a row yet, so none is called stable.** "Repeated" is the share of display refreshes that showed the previous app frame again.

| Title | State | Repeated refreshes (conditions) | What is needed |
|---|---|---|---|
| SUPERHOT VR | whole game passable; punches land with the grip button | 12-15 % at the default pacer margin (two runs), 0.4 % with a 4 ms margin (1,596 refreshes); both with nobody wearing, the 4 ms margin not yet worn here | patch 0158 (controller velocity) |
| Propagation VR | good (textures 3 of 3, anti-aliasing 1, post-process 0) | 0.7 % (25 s of gameplay), 2.0 % (whole session with menus and loading) | a running Steam client, hand tilt |
| The Lab | good | see below | xrizer patches 0020-0025, hand tilt |
| Star Wars: Droid Repair Bay | good | 5.7 % (13,694 refreshes, loading included) | nothing extra |
| Blast the Past | playable; **the player starts with the wrong height and position**; its own recentre key (space) puts the player in the seat, but too low | 1.1 % (37,358 refreshes, loading included) | hand tilt 0 |
| I Expect You To Die | playable | not measured | hand tilt |
| Aircar | reference title; the game draws no hands ([23](23-game-compatibility.md#current-stack)) | not measured | `WMR_STICK_DEADZONE=0.15` |

The Lab, by parts:

| Part | State | Repeated refreshes |
|---|---|---|
| Main program | good | 4.0 % (28,216 refreshes) and 10.3 % (11,098), loading included |
| Xortex, Slingshot, Longbow, Solar System, human body scan | played; the Xortex ship stays in the hand (xrizer 0024) | counted with the main program |
| Robot Repair | 90 fps | 0.4 % (7,140 refreshes), Proton logging off |
| Secret Shop | 90 fps, judged good (xrizer 0025; 1 fps before it) | 14.8 % (17,396 refreshes, about 2 of 3 minutes worn), single frames; 1.3 % with a 6 ms margin and pipelining (963 refreshes, nobody wearing) |

Per-title notes, hand tilt values and faults are in [23](23-game-compatibility.md). Hands in 6DoF need
`CONTROLLERS_6DOF=1` and both controllers on a host Bluetooth adapter ([03](03-controllers.md)). Setup is in the
[README](../README.md#getting-started) and in [`container-test/`](../container-test/README.md).

## 3. Compared with Oasis on Linux

[Oasis](https://github.com/mbucchia/Oasis-Driver-for-Windows-Mixed-Reality) runs Microsoft's Windows driver inside SteamVR
through a Wine bridge. Its column is what we measured on 2026-10-03/04 with NVIDIA 595.71.05 ([138](138-oasis-ignition-system-bt-controllers.md),
[140](140-games-and-approach-comparison.md)); newer builds were not tried. **There was no A/B with the same scene, settings and day** when this was written; a first one, on another machine, is in [160](160-this-stack-and-oasis-measured.md).

| Aspect | This project | Oasis | Better today (our judgement, no A/B) |
|---|---|---|---|
| Head tracking | Basalt SLAM; occasional divergence | Microsoft's; tracked well in every title tried (limits not measured) | Oasis |
| Hand tracking | experimental; about 65 cm from the headset; fast motion loses the hand | tracked well in the titles with working bindings (limits not measured) | Oasis |
| Controller drop or sleep | with `controllers-6dof` (patch 0119) a controller switched off and on came back by itself; without it, not recovered ([136](136-g2-controllers-system-bluetooth.md#open)) | reconnects without restarting SteamVR | not compared |
| Vibration | off by default; opt-in on host Bluetooth, not tried on hardware | works | Oasis |
| Controller link | headset radio or host adapter (6DoF results: host adapter) | host adapter required | ours, for 3DoF |
| Game compatibility | xrizer translates OpenVR; titles can expose new bugs (The Lab needed several fixes) | real SteamVR; no runtime code fixes for the titles that worked, some needed configuration; I Expect You To Die's controllers were dead (repair not verified) | Oasis |
| Titles with a result on one side only | Aircar, Droid Repair Bay, Blast the Past | Half-Life: Alyx, Batman: Arkham VR | not comparable |
| Setup | builds from source, replaces the NVIDIA driver, patches it, reboots | installs from Steam, plus udev rule, pairing and a desktop workaround | Oasis |
| Desktop | X11 (2026-12-30); Wayland DRM lease used earlier (GNOME) | KDE Plasma X11 only, on this rig | ours |
| Openness | runtime, tracker and OpenVR layer open, patches published | Microsoft driver and SteamVR closed; the Ignition bridge is MIT | ours |
| Swapping titles | Monado can stay up between titles | no comparable timing taken | not compared |

## 4. For researchers

| Task | Command or file |
|---|---|
| Swap titles with Monado running (containers) | `RUN=1 ./game.sh start <appid> <exe>` and `RUN=1 ./game.sh stop`, variables in [`container-test/`](../container-test/README.md#order) |
| Stop a Proton title completely (no container) | `scripts/game-stop.py status`, then `scripts/game-stop.py stop <appid>` |
| Count repeated refreshes | start `monado-service` with `XRT_METRICS_FILE=<file> XRT_METRICS_EARLY_FLUSH=true`, then `scripts/parse-metrics.py <file> [byte_offset]` ([32](32-measurement-toolkit.md#late-frames-are-not-lost-frames)) |
| Try a pacer margin | `U_PACING_APP_MIN_MARGIN_MS=4` in the environment of `monado-service` (`VR_ENV` in the containers) |
| Record head motion once, replay configs | `scripts/slam-analysis/record-euroc.sh [name]`, `replay-euroc.sh <dataset> <label> [KEY=VAL ...]` ([124](124-prediction-error-instrument-and-offline-replay.md)) |
| Record and replay controller tracking | record with `CONSTELLATION_TRACKER_DATA_RECORDER_OUTPUT=<file>`; replay with `ct_replay <ct-rec.bin> <out.csv>`, built from the patched tree (patch 0135, needs OpenCV) |
| Render with no headset | `scene-null.sh [seconds]`, run inside the test image ([how](../container-test/README.md)) |
| Unattended runs, **nobody wearing** | `scripts/soak-variant.py --tag base --minutes 20`, `scripts/teardown-stress.sh [cycles] [up_seconds]` |
| Log power | `scripts/power-log.sh [interval_s] [duration_s]` |

The `record-euroc.sh`, `soak-variant.py` and `teardown-stress.sh` scripts drive a host install in `~/vr` with the Wayland
launcher, not the containers. No recordings are published; record your own. A run through the two programs of The Lab and back (main, Robot Repair, main)
worked once without a crash or a Monado restart. From closing one title to the next one rendering, with Monado restarted and
recording on, took about 30-35 s (script timestamps, not a benchmark).

## 5. Performance, resources, power

**Measured, this project only** (conditions of section 2):

| Title | GPU power | GPU load | Note |
|---|---|---|---|
| Propagation VR | 193-199 W | 70-74 % | |
| The Lab, main | 164 W | 49 % | one sample |
| The Lab: Robot Repair | 177 W | 57 % | one sample |
| The Lab: Secret Shop | 66 W | 39 % | one sample, nobody wearing |
| SUPERHOT VR | 59-62 W | 40 % | nobody wearing |

- **Frame timing:** in SUPERHOT VR, a 4 ms pacer margin took repeats from 12.4-14.7 % to 0.4 % (nobody wearing, still headset,
  about 17 s per setting, up to 2 ms more latency). No script sets it; you do. It was not shown to save power. The Lab's main
  program gave 8.2 % before the margin and 4.0 % and 10.3 % with it (sessions not identical), so no gain is shown there.
- **Logging:** with Proton's `+seh,+unwind` log on, Robot Repair ran at 24 fps with 72.8 % repeats ([27](27-verbose-logging-survey.md)).
- **Tracker:** the newer Basalt went from 54.1 to 19.6 ms median camera-to-pose (one 90 s worn round each; not motion to photon,
  [154](154-basalt-805c978-evaluation-2026-12-26.md)).
- **CPU:** Monado as a whole used 240-355 % of one core in the first 6DoF session ([125](125-controller-6dof-root-cause-and-plan.md)).
- **Idle:** the panel at 90 Hz with no title draws about 60 W of GPU (measured earlier, [83](83-calibration-knobs.md)). Stop Monado when not playing.

**Since 2027-01-01 there is a first comparison with Oasis** in one game, with CPU, memory and frames: [160](160-this-stack-and-oasis-measured.md). It did not follow the protocol below, and power is still missing.

**Not measured when this chapter was written:** CPU use of the current stack in a title, CPU package or wall power for the titles above, and **any comparison of
power, CPU or frames with Oasis or Windows.** Oasis frame figures exist (1.6-3.5 % dropped in Half-Life: Alyx, 1.8 % in The Lab, 0 reprojected, because reprojection was off in those runs),
but they come from SteamVR's counter; do not set them against "repeated refreshes".

**Comparison protocol (not run yet):**

1. Same PC, card, driver, X11 session, 90 Hz, GPU power limit (read back), title build, settings and actual render size per eye.
2. Same scene and head motion, same wearer, both hands tracked, logging off, same recording state.
3. Discard 60 s of warm-up, measure 5 minutes, run A B B A with a runtime restart between arms.
4. Every 1 s: GPU power, load and clock (`nvidia-smi`), CPU package (`power-log.sh`), whole-machine CPU busy time.
5. Frames: compare only one definition, refreshes without a new app frame. Until SteamVR's per-frame data is mapped to it,
   publish power and CPU side by side and no frame percentages.

A Windows arm is possible on the same hardware, with its different driver and session stated.

## 6. Known limits

- Hands reach about 65 cm; fast movement loses them, near hands can be rejected ([03](03-controllers.md#reach)).
- Head tracking can diverge, more in dim rooms; the start position is the headset's position when tracking began
  ([23](23-game-compatibility.md#start-height-and-position)). Blast the Past starts the player at the wrong height and
  position. It is a seated game with its own recentre key, the space bar: pressed with the headset on, it moved the player from
  outside the cabin into the seat, facing forward, but the wearer found it too low. Open.
- Two USB faults on the test unit ([06](06-known-issues.md)). **The USB2 branch** (sound, panel control) drops often, 10 times in 13
  minutes on 2026-12-30: sound cuts for a few seconds and it comes back alone; sensors and cameras are on the USB3 link and go on.
  **The whole headset** can also drop off USB, which is rarer: the sensors come back (patch 0160, only in the `controllers-6dof`
  series), **the cameras do not, and Monado must be restarted.**
- 90 Hz is tested only on two RTX 3060 Ti cards. AMD and Intel are untested. A driver update removes the patches.
- Propagation VR needs the Steam client and does not run in the game container.
- The published 6DoF, Bluetooth and sound container scripts have not been run with the headset in that form.

## 7. What is next

There are no numbered releases after this one: this repository moves forward in small steps, and titles are added when they have been played and
written down. Several games loaded at once came on 2026-12-31 ([156](156-several-games-loaded-at-once.md)).

**Co-op: untested yet.** Who dares to try it? Propagation VR has a 2-player co-op as a paid DLC
([app 1487770](https://store.steampowered.com/app/1487770/)). **It has not been tried here**, neither between two of these setups
nor against Windows or Oasis. Our guess is that it can work, because the networking belongs to the game and not to the VR
runtime, so the partner's headset and system should not matter. That is reasoning, not a result: the network path under
Proton and the game's voice chat are untested. If you want to try it, on Linux or Windows,
with any headset, [open an issue](https://github.com/Wintch/reverb-g2/issues).

## 8. Credits

Projects, people and reference material, with licences: [CREDITS.md](../CREDITS.md).
