# 140 — Games tested and how our approach differs from Oasis (2026-10-04, ours updated 2026-12-30)

**Purpose:** the game results of both routes and how they differ. **For:** whoever chooses a route. **Status:** Oasis results
are from 2026-10-03/04 and were not re-tested; our side was updated on 2026-12-30. Release summary: [155](155-release-1.md).

Two ways of running the HP Reverb G2 on this Linux rig now have real hands-on data:

- **Ours** — the native Monado WMR driver with xrizer for OpenVR titles, our NVIDIA 90 Hz patches and the operational layer in this repo (presence, telemetry, dashboard, unattended-operation tooling). Tested August to September 2026 with a DRM-lease Wayland launch, and on 2026-12-30 in containers on X11 ([23](23-game-compatibility.md#current-stack)).
- **Oasis** — Microsoft's Windows WMR driver running under Wine/Proton through Ignition, loaded by SteamVR on KDE Plasma X11, with the controllers on the host Bluetooth adapter. First end-to-end test on 2026-10-03 (docs/138; failures catalogued in docs/139).

Short version (2026-12-30): **Oasis tracked better in our separate tests (no A/B), has vibration and needed no runtime code fixes per title; the Monado stack now plays several SteamVR titles too, is open, and of the two is the one that ran on Wayland here (August to September) and carries the operational layer (presence, thermal, dashboard).** The 2026-10-04 version said Oasis was the route for playing SteamVR games.

## 1. Games tested under Oasis + SteamVR (2026-10-03/04)

| Title (AppID) | VR API | Result | Notes |
|---|---|---|---|
| Propagation VR (1363430) | OpenVR | **works** | tracking, mapping and rumble good; felt below 90 fps at maximum quality (not measured) |
| Half-Life: Alyx (546560) | OpenVR (native Linux) | **works** | first run suffered from shader compilation; later runs good, 1.6-3.5 % dropped frames across three runs, 0 reprojected (reprojection was off); waist-in-floor until Room Setup was redone (standing only) |
| Batman: Arkham VR (502820) | OpenVR | **works** | needed a manual controller reassignment; its prefix first had to move off NTFS |
| SUPERHOT VR (617830) | OpenXR (Unity plugin) | **works** | needed the OpenXR runtime JSON pointed at SteamVR (docs/139 F6) |
| The Lab (450390) | OpenVR | **works** | 1.8 % dropped, 0 reprojected (reprojection was off) over about 7 minutes, including a hub bounce |
| I Expect You To Die (587430) | OpenVR + SteamVR Input | VR ok, **controllers dead** | Oasis ships a binding for a renamed action set; repaired with `scripts/oasis-binding-fix.py`, not yet verified in play |
| DOOM VFR (650000) | OpenVR (Wine) | **fails** | the game itself dies in `vkAcquireNextImageKHR` (`VK_ERROR_OUT_OF_DATE_KHR`) on its desktop window; cause not found |
| Blade Runner 9732 (non-Steam) | OpenVR (Unity 2017) | **starts, no VR verdict** | registers with vrserver (it never did with Monado/xrizer) but SteamVR files it as a 2D desktop game and the Steam client crashes |

Controllers: both G2 controllers on the host Bluetooth adapter, tracked and reconnecting after sleep. Not found under Oasis: SteamVR-side Windows/menu button behaviour (controller side verified), headset audio during the first game (later audio was mostly in the headset, with brief speaker flips caused by headset hub bounces).

## 2. Games tested under our Monado + xrizer stack

Full per-title notes are in docs/23.

**2026-12-30, hands in 6DoF, worn:** SUPERHOT VR, Propagation VR, The Lab, Star Wars: Droid Repair Bay, I Expect You To Die
and Blast the Past (start position wrong) were judged playable; Aircar stays the reference title. None has 30 minutes in a row.

**August to September 2026** (history; the lists below describe that stack):

- **Confirmed working** (3DoF controllers or headset 6DoF, some with Xbox pad): International Space Station Tour VR, Aliens Attack VR (second attempt), Cosmic Flow, VRSailing, SUPERHOT VR, VRChat, Propagation VR, Aircar (the reference title of the rig), Google Earth VR, Tank Mechanic Simulator VR, Interkosmos, Emergence, Blast the Past, Audio Factory, VersaillesVR.
- **Image and gameplay reached, with tracking problems or still open:** Dead Herring VR, SafeZoneVR (head drift), Hellblade VR Edition, Wolfenstein: Cyberpilot (promising, tuned later with a seated-6DoF profile), Sniper Elite VR (about 45 fps), Vertical Shift, IL DIVINO, Welcome to Chornobayivka VR.
- **Runs in 2D, never enters VR:** Dagon, Back to Dinosaur Island, Amoreon NightClub, BlazeRush, and Blade Runner 9732 (non-Steam).
- **Blocked by a named gap in our stack:** fpsVR, Microsoft Maquette, Back to Dinosaur Island 2; DOOM VFR needed OpenComposite (upstream bug).
- **Broken in reproducible xrizer/Monado ways:** Poly Runner VR, Water Bears VR, War Robots VR, Surgeon Simulator VR, Meditation VR.
- **Failed for engine/Proton reasons unrelated to the runtime:** NVIDIA VR Funhouse, InCell VR, InMind VR, World of Guns VR, Overkill VR, Dark Room VR.
- **The 2026-08-20/21 sweep with full 6DoF head SLAM plus controller constellation:** of 20 titles re-tested, 17-18 came back broken the same way (30-40 fps, play space misplaced by metres); the cause was the tracking pipeline (CPU-starved SLAM, constellation ambiguity), not the games.

**Titles tested on both stacks:** Propagation VR (works on both), The Lab and I Expect You To Die (playable on ours on 2026-12-30; under Oasis The Lab works and the I Expect You To Die controllers were dead, its repair unverified), SUPERHOT VR (works on both; Monado had a dead left menu button until a patch, Oasis needed the OpenXR runtime JSON), DOOM VFR (blocked on Monado by OpenComposite, dies in its own Vulkan acquire under Oasis), Blade Runner 9732 (2D only on Monado, registers with SteamVR under Oasis but the Steam client crashes), Batman Arkham VR is **not** in this list: it needed manual mapping under Oasis and docs/23 records no test of it on ours.

## 3. How the approaches differ

Ours as of 2026-12-30; Oasis as of 2026-10-03/04, with no same-scene A/B. Measured on the same machine and game since: [160](160-this-stack-and-oasis-measured.md) (2027-01-01).

| Aspect | Ours (Monado WMR + xrizer) | Oasis (Windows driver via Ignition + SteamVR) |
|---|---|---|
| What it is | our own patched open-source driver, fully readable and upstreamable | Microsoft's real Windows driver in a Wine bridge; third-party, closed to us, moves on its authors' schedule |
| Display path | 90 Hz with our NVIDIA patches: X11 (patch 0004, used on 2026-12-30) or DRM lease on Wayland (August to September) | SteamVR direct mode on **X11 only** (Wayland unsupported by its author); the desktop grabs the headset output, so we need a panel guard that frees it |
| Head tracking | Basalt SLAM in software; 6DoF in the titles of 2026-12-30, occasional divergence. In August to September drift and stale poses often forced a 3DoF fallback | Microsoft's tracking: head and both controllers tracked well in every title tried |
| Controller tracking | our constellation code: worn and playable in 6DoF to about 65 cm from the headset, fast motion loses the hand; needs `patches/monado/controllers-6dof/` (punches need its 0158) | Microsoft's tracking: worked from the first session (controllers anchor at first, then settle within seconds) |
| Controller link | headset-tunnelled Bluetooth, or host Bluetooth with our patches | **host Bluetooth adapter mandatory** (the headset's radio does not work on Linux); controllers sleep after about 5-30 s still and have to be woken |
| LED brightness | power-on level in use ([docs/03](03-controllers.md)); patch 0112 (`patches/monado/controllers-6dof/`) can set it on host-BT controllers | bright from the start (Oasis drives the LEDs itself) |
| Haptics | report format reverse-engineered by us (docs/136): manual hidraw writes vibrate; the driver option `WMR_BT_HAPTICS` (`patches/monado/controllers-6dof/` 0120) is not tried on hardware | works under Oasis; its waveform indices not captured |
| OpenVR titles | xrizer translates OpenVR to OpenXR; each title can expose a new bug (The Lab needed fixes, patches 0020-0025) | real SteamVR: games see a standard runtime, and Alyx, Propagation, The Lab, Batman ran without runtime fixes |
| OpenXR titles | Monado native | works once the Monado runtime JSON that 49 launch options pin points at SteamVR |
| Input mapping | xrizer profiles plus our mapping notes | SteamVR Input with per-game bindings shipped by Oasis; a game update that renames an action set silently kills input (I Expect You To Die) |
| Frame delivery | 90 Hz with head and hands in 6DoF, 0.4-15 % repeated refreshes depending on title and pacer margin ([155](155-release-1.md)). In August, heavy sessions ran at 30-40 fps | 90 fps target held: 1.6-3.5 % dropped, 0 reprojected (reprojection was off) in the runs we measured. SteamVR's counter, not comparable with ours |
| Floor / recenter | our global recenter patch; eye height set with `XRT_RECENTER_HEAD_HEIGHT` and `monado-ctl -c` (patch 0156, worn in two games); without it the origin is where tracking started | SteamVR Room Setup (standing only, controller on the real floor) |
| Headset audio | both speakers and the microphone verified on 2026-12-30; drops with the headset's USB2 branch | works through the same USB audio; speaker flips whenever the headset hub bounces |
| Presence, thermal telemetry, dashboard | ours; used on the August to September launch, not re-checked in the containers | none; SteamVR kiosk settings only |
| Fragile points | USB2 hub drops cut the sound for a few seconds, tracking goes on; if the whole headset drops off USB, the sensors recover (patch 0160, only in the `controllers-6dof` series) and the cameras need a Monado restart ([06](06-known-issues.md#the-headset-drops-off-usb-while-running)) | the same hub storms leave the driver with a stale HID handle (a session restart is the fix), SteamVR safe mode blocks drivers after a crash, `setcap` on the compositor launcher after each SteamVR update, desktop-game mode crashes Steam |
| Upstream path | MRs open on Monado | none; issues to Ignition possible |

Both approaches are limited by the same physical fault: the headset's USB hub bounced about 70 times (71 bounces) in the Oasis session (docs/139 F1), and the visor-end connector reseat is still outstanding.

## 4. Recommendation

Revised 2026-12-30.

- **Least setup, best tracking, or a title only recorded there:** Oasis on X11 (`scripts/jack-in-oasis-x11.sh up`), controllers on the host adapter. `up` also swaps the OpenXR runtime JSON and repairs the controller bindings. Keep Proton prefixes off NTFS libraries: new ones fail there with `Errno 22`.
- **Open code, the titles of section 2, unattended operation, presence and telemetry, anything we must patch or upstream:** the Monado stack.
- **A hybrid** (Oasis controllers with Monado display) stays a fallback and was not needed.

## 5. Open items

Hub storms and the visor-end reseat; the DOOM VFR Vulkan acquire; the Blade Runner 9732 desktop-game crash (find the setting that stops the Desktop Game Pointer or start the exe outside Steam); verifying the repaired I Expect You To Die binding; frame rate at maximum quality on either stack; a comparison of power (CPU and frames: [160](160-this-stack-and-oasis-measured.md)); SteamVR-side menu/Windows buttons; capturing Oasis' haptic writes.

## 6. Pre-test strategy analysis (2026-09-07, before any hands-on test)

Written from primary sources only (Steam announcement of 2026-09-06, Ignition/PSVR2Toolkit repos); the hands-on results above confirm or replace each point.

- **What the two paths are.** Path A = Oasis + Ignition (the real Windows WMR driver in a Wine bridge, MIT-licensed bridge, Supremium's Wine USB bring-up). Path B = the native Monado `wmr` driver plus this repo's operational layer.
- **What Path A required and promised** (from the announcement, "for advanced users, very limited technical support"): Oasis on `preview`, SteamVR on `beta`, the udev rule, native Steam, Proton Experimental for the bridge. The author's tested configurations were all X11 ("I had no success with Wayland, therefore I do not recommend using Oasis with Wayland"). The headset's built-in Bluetooth was "not functional (being looked into)", so a PC-side adapter is needed. No Omnicept eye tracking.
  **Confirmed by testing:** X11-only (docs/138), host Bluetooth mandatory (docs/138), and on this NVIDIA + G2 rig only KDE Plasma X11 with a panel guard got a picture.
- **Ceiling of Path A.** Bounded by things outside this lab: how fast Ignition/Oasis close their own gaps (Wayland, built-in BT), and how well a Wine-hosted Windows driver can integrate with a Linux-native operational layer (presence, thermal, dashboard would need a parallel reimplementation or Monado tooling running alongside, and two runtimes cannot share one DRM lease and the USB devices). It becomes feature-complete as a driver, not operationally complete as a system.
  **Confirmed:** none of the operational layer exists on Path A (table in section 3).
- **Ceiling of Path B.** Bounded by this lab's engineering time and Monado review cycles; the remaining work was scoped: LED intensity (done later, lab patch 0112 in patches/monado/controllers-6dof/, docs/136), constellation robustness to ambient light (structural; docs/125-126), a native Bluetooth pairing route (done over the host adapter, docs/136), and a compositor-level fix for DRM-lease recovery.
- **The two projects solve different problems.** Oasis is a driver-completeness play; the operational layer (presence, thermal safety, per-title power caps, dashboard) is orthogonal and would be needed on top of any driver. Genuinely redundant if Oasis matured: the controller-pairing reverse engineering. Possibly less urgent: our own constellation tracking quality (Oasis' Windows-proven tracking worked from the first session, section 3).
- **Dependency health at the time** (last real activity): Ignition and Oasis days to months, Monado `main` days, xrizer days (nothing near the compositor path), Basalt about 45 days, OpenComposite over a year (the bug that blocks DOOM VFR open with no replies), Space Calibrator forks about 9 months. "We control our stack" also means nobody else maintains its dormant parts.
- **Context that changed the stakes:** Microsoft ends Mixed Reality Portal / WMR-for-SteamVR support for consumer editions on 2026-11-01 (written before that date), after which Oasis is the only forward path for a G2 on Windows as well, and the Windows-side reference captures this project relies on cannot be regenerated without it (docs/31 describes the Windows bring-up).
- **Oasis auto-updated on the Windows install on 2026-09-06** and was first suspected for the panel flicker that followed; docs/112 exonerated it (two unrelated causes: `hmd-vk`'s test pattern and an xrizer brightness gain of 1.25x). The side lesson stands: an unattended update of a closed-source driver on a machine you depend on can start a multi-hour investigation.
