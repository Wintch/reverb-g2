# reverb-g2

Running an [HP Reverb G2](https://www.hp.com/gb-en/tech-takes/gaming/review/hp-reverb-g2-review.html)
on Linux — patches, tools, and a procedure manual covering everything from USB topology to
the NVIDIA display driver.

The headset is discontinued and Microsoft removed Windows Mixed Reality in Windows 11 24H2,
so on Windows a G2 now needs either 23H2 or [mbucchia's Oasis
driver](https://github.com/mbucchia/Oasis-Driver-for-Windows-Mixed-Reality). Good optics
going cheap on the used market, with no vendor behind them — which is the whole reason this
repo exists.

When this work began, in August 2026, Oasis had no Linux version (it was [announced on 2026-09-06](https://store.steampowered.com/news/app/3824490)).
Today there are two ways on Linux: Oasis inside SteamVR, and this repo's, an open OpenXR stack (Monado, Basalt, xrizer) that runs games without SteamVR.

**Release 1** (2026-12-30): what works, how it compares with Oasis on Linux, and what is next, in
[`docs/155`](docs/155-release-1.md).

Everything documented here was measured on a real rig. Where something does **not** work,
the manual says why and what was tried, including the conclusions that turned out to be
wrong. Several of them did.

**Scope.** The repo is named for the headset, not for an operating system, but effectively
all of the engineering here targets Linux — that is where the headset is not supported and
where the work was needed. Chapters 09, 12, 31 and `windows-kit/` are Windows-side: they exist because
reading what Windows does to the panel is how several Linux questions got answered.

## The pieces

This is not one program. It is a set of patches, scripts and a manual that make several existing projects work together with
this headset. `scripts/bootstrap-lab.sh` downloads each project at a fixed commit, applies our patches and builds it.

| Piece | What it does here | What we change |
|---|---|---|
| NVIDIA open kernel modules | Drive the headset's DisplayPort link | `0004` fixes the bug that kept the panel dark at 90 Hz; `0001`-`0003` come from Project-VR |
| [Monado](https://monado.freedesktop.org/) | The OpenXR runtime: talks to the headset and the controllers, and puts the image on the panel | 77 patches to its Windows Mixed Reality driver, tracking and frame pacing |
| [Basalt](https://gitlab.freedesktop.org/mateosss/basalt) | Works out where the head is from the headset's four cameras (6DoF); a library that Monado loads | 21 patch files: latency, memory, shutdown |
| [xrizer](https://github.com/Supreeeme/xrizer) | Lets SteamVR (OpenVR) games run on Monado, without SteamVR | 26 patches |
| hello_xr player | A 360 / VR180 / flat video and photo player, grown from the OpenXR sample program | 26 patches |

## The one rule that matters

**Verification is physical. Somebody has to put the headset on and look.**

The Vulkan/OpenXR layer reports a successful modeset and a happy 90.0 fps with the panel
completely dark. Every failure documented here is invisible from above the driver. Any
conclusion based on logs, `xrandr`, or a reported framerate is worthless on this hardware —
and this project produced four confidently wrong conclusions that were all reached that way.

## What works today (2026-12)

| Area | State |
|---|---|
| Headset display | ✅ 60 Hz via Monado direct mode, X11 and Wayland |
| 90 Hz | ✅ clean at both 90 Hz modes of the headset (4320×2160, the full panel, and 2880×1440), see below |
| Head tracking, 3DoF | ✅ solid (IMU, `WMR_SLAM=0`) |
| Head tracking, 6DoF | ✅ real Basalt SLAM, confirmed across multiple full game sessions (`docs/23`), with occasional divergence (`docs/39`, `docs/80`) |
| 360 / VR180 player | ✅ our own, built on `hello_xr`; 8K stereo at 60 fps |
| Headset audio | ✅ both speakers and the microphone (2026-12-30: a tone on each speaker, heard by a person and recorded by the headset's own microphone 30 to 60 dB above silence). The sound cuts when the headset's USB2 branch drops, see `docs/06`; `bootstrap-lab.sh deps` hides this sound card from the desktop, see below |
| Controllers, buttons and orientation | ✅ buttons, sticks and battery; orientation from the IMUs. Vibration does not work over the headset radio; on a Bluetooth adapter it is opt-in (`controllers-6dof`) |
| Controllers, position (6DoF) | ⚠️ worn and playable to about 65 cm from the headset; fast motion loses the hand, which recovers quickly. Build with `CONTROLLERS_6DOF=1` (`patches/monado/controllers-6dof/`), put both controllers on a host Bluetooth adapter near the player, and use the settings of [`docs/03`](docs/03-controllers.md) or the [container steps](container-test/README.md#hands-in-6dof) |
| SteamVR with Monado's own `driver_monado` | ❌ `driver_monado` loads and sees the G2, but is blocked acquiring the display lease; xrizer is the working path |
| SteamVR titles (via [xrizer](https://github.com/Supreeeme/xrizer)) | ✅ multiple titles confirmed working end to end, bypassing `vrmonitor` entirely, see `docs/23` |
| SteamVR with the Oasis driver, no Monado | ✅ on KDE Plasma under X11, with both controllers and rumble on a host Bluetooth adapter; a separate route, see `docs/138` and `docs/140` |
| Cable/connector | ⚠️ known marginal contact (USB2 branch + panel power); reseat procedure in `docs/22` |

## Status

- **90 Hz is solved** (2026-08-06) by `patches/nvidia/0004`. The panel flicker question is closed:
  60 Hz flickers on Windows too, and the flicker seen at 90 Hz had two software causes
  (`docs/112`).
- **2026-12-27, on another machine** (RTX 3060 Ti, driver 595.112.13, X11, Monado in a container): `0004` alone gives a clean
  90 Hz image, worn. In the same session the head tracker moved to Basalt `805c978`, with 20 ms from camera to pose
  against 54 ms before (`docs/154`). Worn again on 2026-12-30 with an
  [RTX 3060 Ti LHR](docs/63-hardware-map.md#graphics-cards) in that machine: clean 90 Hz, although this
  headset's USB2 link kept dropping and reconnecting.
- A full code review of the tooling and patches on 2026-10-12 (`docs/147`) found scripts that
  failed green and several real bugs. The fixes were built and verified on hardware
  (2026-10-13): the Monado camera teardown loop (8/8 clean), the NVIDIA 0002 lease hook
  (6/6 lease cycles, a worn check showed a 90 Hz panel), and the player's seek, frame step,
  recenter, audio hand-back and playlist.
- **Still unverified:** the neck-arm sign flip of Monado 0115 (needs a blind wearer A/B).
- **Controller position tracking**, open limits: reach past 65 cm, near hands, fast movement. Some games need a hand
  tilt, `XRIZER_HAND_TILT_FILE` ([`patches/xrizer`](patches/xrizer/README.md#hand-pitch)). Since 2026-12-30 the series also
  reports the hands' velocity (it was always zero), which SUPERHOT VR needs to register a punch (worn).
- **Games** (2026-12-30): SUPERHOT VR, Propagation VR, I Expect You To Die, Blast the Past, Droid Repair Bay and the hub of
  The Lab were judged playable by the wearer. None has been played for 30 minutes in a row yet, the bar for calling one
  stable ([`docs/23`](docs/23-game-compatibility.md#current-stack)).
- **Several games loaded, change between them** (2026-12-31): the next game is loaded while another is played, and the change takes 85 ms on
  average from the order to the first picture of the next one, against 100 to 400 ms for a blink (27 worn changes, 65 to 128 ms). Each game waits where it was
  left, the hands stay where they are. It needs a build with `CONTROLLERS_6DOF=1`; freezing the waiting game is done by scripts that are not in this repository yet. About three titles fit in 8 GB of video memory, and one title took 1.3 to 1.6 s the first time it was shown
  ([`docs/156`](docs/156-several-games-loaded-at-once.md), compared with other systems in [`docs/158`](docs/158-changing-games-elsewhere.md), where its time goes in [`docs/159`](docs/159-where-the-change-of-game-spends-its-time.md)).
- **Against Oasis on the same machine** (2026-12-31 and 2027-01-01): Oasis is ahead in hands, lost frames, delay and processor; this stack in memory and in
  changing between loaded games. With the hand prediction used in that test (35 ms; the recipe here uses 50, worn and accepted, but this share was not measured with it), a moving hand of ours
  stood still in about one frame of three; a candidate fix is not worn yet and not published ([`docs/160`](docs/160-this-stack-and-oasis-measured.md)).
- **Pairing a new controller to the headset radio** still needs Oasis on Windows. Bonding to a
  host Bluetooth adapter works on Linux (`docs/136`, `docs/03`).
- **Monado pin:** the series stays on `735e29e4e`. Monado 26.0.0 is out, and the whole series, carried to it as one change, is in
  [`patches/monado-v26`](patches/monado-v26/README.md): built and tested as published; what was worn, one night in six titles (2027-01-02), was a build of its first patch with unpublished lab
  changes on top. Not the recipe of `bootstrap-lab.sh` yet. Upstream MR status is in `docs/18`.
- `applies-on-base.txt` shows that every series applies on its pinned base (Monado 77, Basalt
  21, xrizer 26, hello_xr player 26). Monado was last checked on 2027-01-01 and Basalt on 2026-12-27; xrizer and hello_xr, with their patches 0026,
  on 2026-12-31. The full build from scratch is older than those two patches: on 2026-12-27 the four were cloned from upstream
  into an empty directory (xrizer then had 17 patches), patched and built on Debian 13 with the commands of `bootstrap-lab.sh`, and the resulting Basalt tracked
  a recording with the configuration of `scripts/`. On 2026-12-30 `deps`, `sources` and `build`
  ran in a bare Debian 13 container with a new user. That test found that `sources` failed for anyone who had never configured git,
  with an error that blamed the patches; it is fixed. Nothing built there was run, and a Debian desktop install was not tried.
  The same day `patch-nv` ran with real DKMS in containers, on drivers 595.71.05 and 595.112.13: it builds, installs and puts the patched
  module in the initrd, and a patch that does not apply or an interrupted build leaves everything as it was. The modules built there were not loaded.

## What came out of this: an NVIDIA driver bug

While chasing 90 Hz we root-caused a separate bug in the NVIDIA display driver, filed
upstream as
**[open-gpu-kernel-modules#1275](https://github.com/NVIDIA/open-gpu-kernel-modules/pull/1275)**
(still open on 2026-12-30):

> `nvDpyGetOutputColorFormatInfo()` treats "the EDID did not declare a color depth" as "the
> sink wants 6 bpc" and drives the DisplayPort link at 18 bpp. The DSI branch of the same
> function already treats that input as 8 bpc. This affects **any** DisplayPort sink that
> leaves EDID Color Bit Depth undefined — on an ordinary monitor it shows up as banding,
> which is easy to misattribute to the panel.

Full write-up in [`docs/13-bug-6bpc.md`](docs/13-bug-6bpc.md), and in the
[NVIDIA forum thread](https://forums.developer.nvidia.com/t/379240).

**It was the fix — confirmed 2026-08-06.** The patch (`patches/nvidia/0004`) stayed
unconfirmed for two extra days for a mundane reason, not a second bug: every retest after
applying it kept reusing the synthetic, injected EDID timings from the earlier
investigation instead of the panel's plain native mode.
[`docs/16-lab-vblank.md`](docs/16-lab-vblank.md) ran a careful factorial across refresh
rate, vertical blanking, and pixel clock on those injected timings and, correctly, found
none of them explained anything — the injected timings were never the actual problem. Once
the plain native EDID mode was retested with the patch applied, both native 90 Hz modes came
up clean. [`docs/13-bug-6bpc.md`](docs/13-bug-6bpc.md) separately closed the USB/HID side of
the investigation from the Windows angle: the headset's own status report is byte-identical
between Linux and Windows, including at the exact moment of a live 60↔90 Hz switch on
Windows (no special command fires). Filed as
[NVIDIA bug 5923212](docs/19-nvidia-bug-5923212-followup.md). Full three-day timeline,
including how the "still open" methodology trap was found, in
[`docs/21-project-retrospective.md`](docs/21-project-retrospective.md).

## Getting started

What you need:

- **An NVIDIA GTX 16, RTX 20 or newer card.** The 90 Hz fix is a patch to NVIDIA's *open* kernel modules, which do not support
  older cards. The 90 Hz fix is tested by us only on two RTX 3060 Ti cards (one LHR); on other NVIDIA cards it is expected to
  work, not tested ([which cards](docs/13-bug-6bpc.md#which-cards-the-fix-is-tested-on)). AMD and Intel are untested here.
- **Debian 13**, on an install you can afford to change: the `nvidia` step replaces the NVIDIA driver. If another driver version
  is already loaded, `bootstrap-lab.sh` refuses to run any step until you create `/etc/vr-lab-machine`.
- The headset with its own power supply, on a DisplayPort output of the card and a USB 3 port ([`docs/00`](docs/00-hardware-usb.md)).
- A **GNOME session on Wayland** for the launcher used below.
- Secure Boot off. With it on you would have to sign the rebuilt modules yourself, which we have not tried.
- About 15 GB of free disk, and memory for a C++ build: with 6 GB the default number of parallel jobs ran out of memory, and five
  jobs fitted. `JOBS=4 ./scripts/bootstrap-lab.sh build` limits them.
- A normal user with `sudo`, and `git`: `sudo apt install git curl`. The last component, xrizer, also needs
  [Rust from rustup](https://rustup.rs); install it before `build`.

```bash
git clone https://github.com/Wintch/reverb-g2.git
cd reverb-g2
./scripts/bootstrap-lab.sh deps      # build dependencies, udev rules
./scripts/bootstrap-lab.sh nvidia    # the pinned NVIDIA driver; reboot afterwards
./scripts/bootstrap-lab.sh sources   # clone upstream at the pinned SHAs, apply patches
./scripts/bootstrap-lab.sh build     # Basalt, Monado, hello_xr, xrizer (xrizer needs Rust from rustup)
./scripts/bootstrap-lab.sh patch-nv  # the NVIDIA patches through DKMS; reboot afterwards
```

`deps` adds your user to some groups: log out and in once afterwards. It also installs a WirePlumber rule that hides the headset's
sound card from the desktop, because on our unit it reconnects all the time; to use the headset's audio, delete
`~/.config/wireplumber/wireplumber.conf.d/51-disable-reverb-headset-audio.conf` and restart WirePlumber.

`patch-nv` installs all four NVIDIA patches unless you choose fewer; the Wayland path needs `0002`. If you only want 90 Hz on X11, `0004` is enough and
avoids the open question about `0002` described in [`patches/nvidia/README.md`](patches/nvidia/README.md):
`ONLY=0004 ./scripts/bootstrap-lab.sh patch-nv`. A driver update removes the patches without saying so; run
`scripts/nvidia-patch-guard.sh` after one.

`sources` applies each series from its `patches/<series>/applies-on-base.txt`, generated by
`scripts/check-series-apply.sh`. All four series apply in full: Monado (77 patches), Basalt (21 files), xrizer (26) and the hello_xr player (26).
The controller 6DoF series, `patches/monado/controllers-6dof/` (83 patches after the 77), is applied only with
`CONTROLLERS_6DOF=1` on `sources` (see `patches/monado/README.md`).

Read [`docs/00-hardware-usb.md`](docs/00-hardware-usb.md) first. If the companion device
`03f0:0580` is missing from `lsusb`, the problem is the USB port, not the software — and
you will waste days debugging Monado if you skip that chapter.

## Daily bring-up (the step-by-step to actually turn it on)

Every session, in this order — this is the procedure, don't improvise it:

```bash
./scripts/preflight.sh               # 5-second READY/NOT READY check, no Monado started yet
```

`preflight.sh` checks, in order: (1) all 5 headset USB devices enumerated, (2) both
controllers paired **and** online (power them on first — there is no hot-add, see
`docs/03`; without them it says NOT READY, which you can ignore if you only want to watch a video), (3) the HMD's own DP connector actually up after `panel.py activate`. If it
says NOT READY, it also prints the concrete next action — usually a cable reseat, see the
ladder in [`docs/22-cable-connector-diagnosis.md`](docs/22-cable-connector-diagnosis.md).
Don't re-diagnose this in software before reading that chapter; it's exhausted.

Once `preflight.sh` says READY:

```bash
./scripts/jack-in-wayland.sh 1 6dof  # bring up the pipeline: mode 1 (4320x2160@90), real 6DoF SLAM
./scripts/play360.sh <file-or-dir>   # the simplest test: a 360 or VR180 video
./scripts/jack-in-wayland.sh down    # stop. Always do this: a killed Monado can leave the panel lit
```

For a SteamVR game, Steam has to find xrizer instead of SteamVR (`~/.config/openvr/openvrpaths.vrpath`, which Steam rewrites
when it starts) and the game needs a launch option so that it can reach Monado from Steam's container. Both are explained in
[`docs/23`](docs/23-game-compatibility.md), with the results game by game.

Use `jack-in-wayland.sh`, not `jack-in.sh`: 90 Hz on X11 works with Monado (`container-test/`, worn), but the `jack-in.sh`
launcher itself has not been tried at 90 Hz since the fix. The Wayland one needs the **"GNOME" entry under Wayland** at the login screen specifically —
not Plasma, not "GNOME" under X11. Nothing above is verified until a human has the
headset on and looks — see the rule right above.

Source trees are not vendored. `bootstrap-lab.sh` clones upstream at the exact SHAs the
patches were generated against and applies them, so this repo stays at a few megabytes and
it is obvious which changes are ours.

## Layout

```
docs/               the manual, one chapter per procedure
patches/nvidia/     open kernel module patches, incl. the 6 bpc fix
patches/monado/     WMR driver, tracking and pacing patches (+ controllers-6dof/)
patches/basalt/     SLAM fixes and instrumentation
patches/xrizer/     OpenVR-on-OpenXR fixes for SteamVR titles
patches/hello_xr-player/   the 360/VR180 viewer
scripts/            tooling: bring-up, EDID surgery, HID capture, diagnostics
container-test/     a headset test in a container, for a shared GPU host
experiments/vblank/ an example NVKMS EDID-override config
forum-attachments/  the headset's EDID (serial zeroed) and decode, as posted to NVIDIA
windows-kit/        Windows-side bring-up and capture tools
tools/              ovrplugin-stub: a do-nothing OVRPlugin for native Unity VR games
CREDITS.md          projects, people and material this rests on
web/                the credits and licenses page
```

Scripts and docs are under the MIT [LICENSE](LICENSE), except the Basalt configurations and the Hyprland diff in `scripts/`,
which follow those projects' licences ([`LICENSES/`](LICENSES/)). Each patch under `patches/` is under the licence of the project it
patches, and some are by other authors (named in the patch header).

## The manual

Hardware and bring-up

| | |
|---|---|
| [00](docs/00-hardware-usb.md) | USB topology, the SuperSpeed/USB2 split, and why it breaks |
| [01](docs/01-bringup-monado.md) | Building and running Monado + Basalt |
| [22](docs/22-cable-connector-diagnosis.md) | Link anatomy and piece-by-piece diagnosis of cable, connector and power |
| [63](docs/63-hardware-map.md) | Hardware map: every part we can name, and every one we cannot |
| [24](docs/24-safe-system-updates.md) | Keeping the install up to date without losing VR |
| [43](docs/43-autostart-modes.md) | Autostart modes and logging teardown |
| [46](docs/46-battery-management.md) | Battery management and the charge advisor |
| [47](docs/47-calibration-onboarding.md) | Calibration and onboarding: what is per-unit, what to check on a new G2 |

The 90 Hz work and the NVIDIA bug

| | |
|---|---|
| [04](docs/04-lab-90hz.md) | The 90 Hz lab: separate install, patched driver, test protocol |
| [13](docs/13-bug-6bpc.md) | The 6 bpc clamp: root cause and patch |
| [14](docs/14-nvidia-report.md) | The report filed with NVIDIA |
| [16](docs/16-lab-vblank.md) | The vblank factorial: injected timings (its conclusion was wrong) |
| [19](docs/19-nvidia-bug-5923212-followup.md) | Follow-up for the NVIDIA 60 Hz-only bug thread |
| [21](docs/21-project-retrospective.md) | Project retrospective: machines, timeline, fixes, credits |
| [112](docs/112-flicker-resolved-two-causes.md) | Flicker resolved: two causes, neither the panel |
| [51](docs/51-nvidia-display-allowlist-mismatch.md) | NVIDIA direct-mode allowlist mismatch |

Tracking, controllers, protocol

| | |
|---|---|
| [03](docs/03-controllers.md) | Controller state and the 6DoF roadmap |
| [12](docs/12-g2-protocol.md) | The G2's own protocol, from USB captures |
| [09](docs/09-oasis-driver-re.md) | What Windows sends the panel, from the Oasis driver |
| [34](docs/34-tracking-quaternions-slam.md) | 6DoF tracking, visual-inertial SLAM, quaternion math reference |
| [39](docs/39-slam-collapse-root-cause.md), [44](docs/44-clock-domain-skew.md), [40](docs/40-constellation-search-cpu-blowup.md) | SLAM pose-rate collapse, camera clock skew, constellation search CPU blow-up |
| [49](docs/49-controller-input-map.md) | Controller input map and the legacy-API buttons-dead bug |
| [83](docs/83-calibration-knobs.md) | Calibration and tuning knob catalog |
| [124](docs/124-prediction-error-instrument-and-offline-replay.md) | Prediction error instrument and offline replay |
| [125](docs/125-controller-6dof-root-cause-and-plan.md), [126](docs/126-constellation-blob-ownership.md) | Controller 6DoF position: root cause, blob ownership |
| [re-windows](docs/re-windows/README.md) | Reverse-engineering notes on the Windows driver |

Content, games, Windows

| | |
|---|---|
| [02](docs/02-player-360.md) | The 360/VR180 player: projections, pipeline, measurements |
| [23](docs/23-game-compatibility.md) | Game-by-game results via xrizer |
| [140](docs/140-games-and-approach-comparison.md) | Games tested and how our approach differs from Oasis |
| [08](docs/08-passthrough-limits.md) | Passthrough and its limits |
| [31](docs/31-windows-bringup-and-errors.md) | Windows bring-up and what SteamVR errors 108 / 422 mean |
| [60](docs/60-windows-usb-storm-control.md) | The Windows control for the USB2 storm |

Method, diagnostics, upstream

| | |
|---|---|
| [06](docs/06-known-issues.md) | What does not work and why, with evidence |
| [28](docs/28-log-map.md), [29](docs/29-source-map.md) | Where every log lives; every repo and thread this depends on |
| [32](docs/32-measurement-toolkit.md), [42](docs/42-diagnostic-playbook.md) | The measurement toolkit and how the tracking bugs were found |
| [45](docs/45-display-artifact-diagnosis.md) | How to tell display artifacts apart. Never run; one step needs a 240 fps camera, which this rig does not have |
| [10](docs/10-resources.md) | External resources |
| [17](docs/17-publishing.md) | Preparing this repo for publication |
| [18](docs/18-monado-upstreaming.md) | Upstreaming the Monado patches, MR status |
| [147](docs/147-full-code-review-2026-10-12.md) | Full code review, 2026-10-12 |

More chapters (power, presence, Oasis, Basalt upstream sync, MR test reports) are in
[`docs/`](docs/).

## Reference hardware

Debian 13 (trixie) · kernel 6.12 · RTX 3060 Ti (GA104) · HP Reverb G2 (rev B) ·
Ryzen 5 5600X · NVIDIA 595.71.05 and 595.112.13 open kernel modules (Release 1 measured on 595.112.13)

## Credits

This rests on [Monado](https://gitlab.freedesktop.org/monado/monado), [Basalt](https://gitlab.freedesktop.org/mateosss/basalt),
[xrizer](https://github.com/Supreeeme/xrizer), [Project-VR](https://github.com/AshishKumar4/Project-VR),
[OpenXR-SDK-Source](https://github.com/KhronosGroup/OpenXR-SDK-Source), NVIDIA's open kernel modules and the work of the people
named in [CREDITS.md](CREDITS.md).

## Contributing

**The 90 Hz mystery is closed** (2026-08-06) — it was the NVKMS 6bpc clamp
([`patches/nvidia/0004`](patches/nvidia/0004-nvkms-do-not-clamp-to-6bpc-when-EDID-leaves-color-de.patch)),
confirmed with a clean image on real hardware at both native 90 Hz modes. A non-NVIDIA GPU
is no longer needed to make progress here — that bullet lived in this section for two days
while the root cause was still open; see
[`docs/19-nvidia-bug-5923212-followup.md`](docs/19-nvidia-bug-5923212-followup.md) and
[`docs/21-project-retrospective.md`](docs/21-project-retrospective.md) for the full story.

What would actually move this forward now:

- **A DisplayPort AUX-channel capture** (a logic analyzer on the AUX+/AUX- pins, decoding
  DPCD read/writes during a 60→90 Hz switch) is the one layer nothing in this repo has been
  able to look at yet — mainly useful now to confirm the backlight-duty hypothesis behind
  the (also resolved) flicker, not the core bug anymore.
- **More title reports through [xrizer](https://github.com/Supreeeme/xrizer)**,
  the working SteamVR path. Results go in `docs/23`.
- **Controller position tracking**: worn reports with the `patches/monado/controllers-6dof/` patches.

If you have (or can donate) an **HP Omnicept** — same headset, plus Tobii eye-tracking —
reports are welcome: Monado already treats it as a Reverb G2 at the USB level, but nobody here has tried one.
See [`docs/10-resources.md`](docs/10-resources.md#the-omnicept-the-same-headset-inside-with-an-extra-sensor).

Everything in this repo is written in English, except the Spanish and Russian translations of the dashboard and the voice prompts that some
scripts speak to the wearer, which are in Spanish. Measurements beat opinions: if you assert
something, say how you measured it.
