# 23 — Game compatibility status

SteamVR (OpenVR) games on this headset through Monado and [xrizer](https://github.com/Supreeeme/xrizer), without SteamVR.
A title counts as working only after somebody played it with the headset on. The summary of Release 1 is in
[155](155-release-1.md). Titles run with SteamVR and the Oasis
driver instead are in [140](140-games-and-approach-comparison.md); the ones not tried here are listed at the end.

## At a glance

| State | Titles |
|---|---|
| [Played on the current stack](#current-stack) (2026-12-30) | Propagation VR, SUPERHOT VR, The Lab, I Expect You To Die, Blast the Past, Star Wars: Droid Repair Bay, Aircar |
| [Worked](#working) on the 2026-08 stack, not re-tested since | Tank Mechanic Simulator VR, Google Earth VR, VRChat, Emergence, Interkosmos, Audio Factory, VersaillesVR, ISS Tour VR, Aliens Attack VR, Cosmic Flow, VRSailing, Dreams of Dali, Dead Herring VR |
| [Partly worked](#partly-working) | Hellblade VR, Wolfenstein: Cyberpilot, Sniper Elite VR, Vertical Shift, SafeZoneVR, Reelease, Aperture Hand Lab, Welcome to Chornobayivka VR, IL DIVINO, Steam 360 Video Player |
| [Do not work](#not-working) | 22 titles, each with its cause |

"3DoF hands": the controllers rotate, their position is estimated. "6DoF hands": the headset's cameras track their
position. 6DoF hands are playable to about 65 cm from the headset and need
[`patches/monado/controllers-6dof/`](../patches/monado/README.md#controllers-6dof-controllers-in-6dof), built with
`CONTROLLERS_6DOF=1`; see [03](03-controllers.md) and the [container steps](../container-test/README.md#hands-in-6dof).

**Stack:** Monado 735e29e4e with 76 patches (plus the 81 of `controllers-6dof` for 6DoF hands), Basalt 805c978, xrizer with 25
patches, Proton Experimental 11.0, NVIDIA 595.112.13 with patch 0004, X11, RTX 3060 Ti at 200 W.

## Current stack

Release 1 table and comparison: [155](155-release-1.md). All in containers, except that Propagation VR needs a running Steam client. A title is **stable** after 30 minutes played
in a row; none has reached that yet. The minutes are approximate totals of 2026-12-30, not one run. "Playable" is the
wearer's judgement. Hand tilt is the pitch added to both hands with
[`XRIZER_HAND_TILT_FILE`](../patches/xrizer/README.md#hand-pitch); it only reaches games that use OpenVR.

| Game (AppID) | Minutes | State | Known hangs and faults | What is needed |
|---|---|---|---|---|
| SUPERHOT VR ([617830](https://steamdb.info/app/617830/)) | 12 | Playable: punches land with a closed fist; passable as a whole | Without patch 0158 punches never register and the game cannot advance | Nothing extra; it uses OpenXR directly, so xrizer and hand tilt are not involved |
| Propagation VR ([1363430](https://steamdb.info/app/1363430/)) | 8 | Playable: pistol, shotgun, two-handed reload; 272 s recorded at 90 fps | Hard to aim with the arm stretched | A running Steam client, hand tilt 50. See [below](#propagation-vr) |
| The Lab ([450390](https://steamdb.info/app/450390/)), main program | 11 | Playable at 90 fps | 1 hang and 2 closes on 2026-12-30 before patches 0021 and 0023 | xrizer 0020-0023. Hand tilt 50 (set after the first session, not confirmed worn); with no tilt the hands point too far down |
| The Lab: Robot Repair | 1.5 | 90 fps, 0.4 % repeated refreshes; goes back to the main program at the end | None in one run | Proton logging must be off: it ran at 24 fps with `PROTON_LOG=1` (`docs/27`). 4 ms pacer margin (`docs/32`) |
| The Lab: Xortex | | Playable, confirmed worn | None since patch 0024 | xrizer 0024. Without it the ship goes back to its origin |
| The Lab: Secret Shop | | 90 fps, judged good; 14.8 % repeated refreshes (17,396), single frames | None recorded | xrizer 0025. Without it the part ran at 1 fps |
| Star Wars: Droid Repair Bay ([726910](https://steamdb.info/app/726910/)) | 5 | Playable; 85-93 fps at 100 % render scale (2176x2160 per eye) | None recorded | Uses OpenXR directly |
| Blast the Past ([943170](https://steamdb.info/app/943170/)) | 5 | Playable: wrecking crane, buttons, wheels, levers | The player starts with the wrong height and position | Hand tilt 0. The game is made to be played **seated** and has its own recentre, the space bar of the keyboard with the game window focused: with the headset on it put the player in the seat facing forward, but too low |
| I Expect You To Die ([587430](https://steamdb.info/app/587430/)) | 1 | Playable | None recorded | Hand tilt 50. Centres itself in its first step ("sit and look forward") |
| Aircar ([1073390](https://steamdb.info/app/1073390/)) | not noted | Reference title; the game draws no hands. With the settings of [80](80-aircar-6dof-yaw-drift-plan.md): very little delay and redraw | None recorded | `WMR_STICK_DEADZONE=0.15`. See [Aircar findings](#aircar-findings-apply-to-every-title) |

All of them except Aircar were played with both hands in 6DoF.

### Start height and position

The origin is wherever the headset was when tracking started, so a headset waiting on a table puts the player too high. Set
`XRT_RECENTER_HEAD_HEIGHT` (metres, eye height; patch 0156, off by default) and recentre once the headset is on, with
`monado-ctl -c`: the head lands at that height over the floor, facing forward. Worn: 2.42 m became 1.65 m in The Lab and
2.14 m became 1.65 m in Propagation VR. It works for OpenVR and OpenXR games alike; OpenXR games that use their own
LOCAL space also need patch 0157.

Nothing in this repository runs `monado-ctl -c` for you. The worn sessions had two private helpers doing it: one a couple of
seconds after Monado logged `User presence: WORN` (`WMR_USER_PRESENCE=1`), one on a short press of a controller's Windows
button. Both recentred height and position in SUPERHOT VR (worn).

## Before you judge a title

1. Turn the controllers on **before** `monado-service`. One turned on later is configured but stays `<none>` in the role list.
2. Ignore the first minute: shader compilation and streaming (Aircar: 3.44 % late frames cold, 0.13 % warm).
3. A `Delivered frame X ms late` line is **not** a lost frame: it compares with the pacer's estimate. Count repeated app
   frames instead ([how](32-measurement-toolkit.md#late-frames-are-not-lost-frames)); if there are many, lower
   `XRT_COMPOSITOR_SCALE_PERCENTAGE` (default 140). Set it per title: 85 % chosen for one heavy game was not needed by
   Droid Repair Bay. The "late" percentages elsewhere in this chapter are the pacer's figure.
4. `6dof` does not turn optical hand tracking on: export `WMR_CONSTELLATION_CONTROLLERS=1`, or use the `ctrl` mode. The worn
   sessions also used `WMR_CONTROLLER_GRAVITY_PULL=1` (against frozen or tilted hands) and
   `WMR_CONTROLLER_POS_CAM_HOLD_MS=30` (less jitter).
5. 6DoF hands reach about 70 % of the arm, up, down and forward. Fast movement loses the hand, even close to the headset, and it
   recovers quickly. A Bluetooth adapter in a rear port of the computer lost reports for up to 1.9 s; put it on a USB
   extension near the player.
6. Run one VR title at a time ([why](#trap-overlapping-vr-game-launches-plus-background-steam-downloads-can-hang-the-desktop)).

### Propagation VR

- **It needs the Steam client running**, or it exits with code 53. That check is not worked around, so the title does not run
  in the [game container](../container-test/README.md).
- **Head and picture:** 90 Hz. Frames the pacer logged as more than 1 ms late: 12.9 % at 100 % render scale, 6.8 % at 85 %.
- **Hands:** playable in 6DoF with a hand tilt of 50 degrees.

### Aircar findings (apply to every title)

- **Head 6DoF costs frames, and the cost is the SLAM:** 7.2-11.6 % late against 2.8 % in 3DoF. More threads is worse
  (`num-threads=3`: 10.8-11.6 % late), so `SLAM_THREADS=1` stays the default. Runs vary a lot:
  use at least three windows per data point.
- **"The view snaps back when I turn"** is a dropped frame: the compositor shows the previous one again.
- **Start the service with the headset worn, in the play position.** The origin lands wherever the headset is at that moment.
- **A resting controller used to drift** because its firmware zeroes the IMU data after about 30 s still. Patch 0035 (applied
  series) stops feeding those samples to the fusion. The gyro bias estimator of 0031 and 0033 is switched on by 0030, and
  0034 caps the prediction, both in `patches/monado/controllers-6dof/` (`scripts/drift-measure.py`).
- **Dim rooms make the head tracking diverge** ([56](56-setup-light-battery-findings.md)).

## Working

Worn on the 2026-08 stack.

| Game | AppID | Notes |
|---|---|---|
| Tank Mechanic Simulator VR | [1463010](https://steamdb.info/app/1463010/) | Excellent image, 3DoF hands. Click through a "headset not supported" warning. With 6DoF hands they pointed wrong and one session logged 405 access violations |
| Google Earth VR | [348250](https://steamdb.info/app/348250/) | Every input works in 3DoF. Draws the controller itself, useful to check its angle. In 6DoF the right hand was not tracked. About 2 minutes of map loading |
| VRChat | [438100](https://steamdb.info/app/438100/) | Real gameplay; EasyAntiCheat loads under Proton |
| Emergence | [1337820](https://steamdb.info/app/1337820/) | 0.41 % late frames warm. Route the audio to the headset by hand |
| Interkosmos | [579110](https://steamdb.info/app/579110/) | 3DoF hands, clean image |
| Audio Factory | [722590](https://steamdb.info/app/722590/) | Works. The seat is too high: Monado assumes a floor 1.6 m below the headset at start |
| VersaillesVR | [1098190](https://steamdb.info/app/1098190/) | 0.37 % late frames warm. Starts at about 2 fps and settles alone |
| International Space Station Tour VR | [797200](https://steamdb.info/app/797200/) | Clean log, 6DoF head. The heaviest content measured (8K decode) |
| Aliens Attack VR | [932190](https://steamdb.info/app/932190/) | Works; one launch exited by itself, the second was clean |
| Cosmic Flow | [1267950](https://steamdb.info/app/1267950/) | Works |
| VRSailing by BeTomorrow | [579050](https://steamdb.info/app/579050/) | Works. Used to validate the recenter patch (`patches/xrizer/0001`) |
| Dreams of Dali | [591360](https://steamdb.info/app/591360/) | Gaze only, no controllers. Heavy on the GPU ([113](113-dali-redraw-is-pose-staleness.md)) |
| Dead Herring VR | [1498490](https://steamdb.info/app/1498490/) | 80-90 fps after the pacer fix. In 6DoF the left hand jumped and the right one was absent |

## Partly working

| Game | AppID | What works, what does not |
|---|---|---|
| Hellblade: Senua's Sacrifice VR | [747350](https://steamdb.info/app/747350/) | Good first look at 45 fps, before the pacer fix. Never given a full pass |
| Wolfenstein: Cyberpilot | [1056970](https://steamdb.info/app/1056970/) | Playable at 70-80 fps with its profile in `scripts/vr-launcher.py`. Hands roughly right, about 2 m of drift on fast turns. Its VR session opens only once the headset is worn. Compare windowed and fullscreen |
| Sniper Elite VR | [752480](https://steamdb.info/app/752480/) | 87-89 fps. The driver tracks the hands, but the pointer never moves and calibration cannot be confirmed: bindings, not investigated |
| Vertical Shift | [1807480](https://steamdb.info/app/1807480/) | 66-77 fps, well placed. It never shows the controllers |
| SafeZoneVR | [1701090](https://steamdb.info/app/1701090/) | Playable, but the position drifted or started 10 m too high. Before the later tracking fixes |
| Reelease | [3609930](https://steamdb.info/app/3609930/) | Input and laser work. Position problems, before the later fixes |
| Aperture Hand Lab | [868020](https://steamdb.info/app/868020/) | Renders, then waits for the player to stand in the centre of a play area we do not define |
| Welcome to Chornobayivka VR | [2064150](https://steamdb.info/app/2064150/) | About 50 fps. The game's camera stays tilted sideways, and recentering does not fix it |
| IL DIVINO | [1165850](https://steamdb.info/app/1165850/) | One run without image, a later one with image and 45 to 30 fps |
| Steam 360 Video Player | [613220](https://steamdb.info/app/613220/) | Reaches VR, black for lack of content to play. Use our own player ([02](02-player-360.md)) |

## Not working

**Never enters VR, stays in 2D.** The game opens a VR session and drops it at once. A missing launch flag is the likely cause and
is untested. `steam -applaunch <id> <args>` does not forward arguments: they have to go in the launch options.

| Game | AppID | Notes |
|---|---|---|
| Dagon | [1481400](https://steamdb.info/app/1481400/) | No way found to switch to VR |
| Back to Dinosaur Island | [412940](https://steamdb.info/app/412940/) | CryEngine |
| Amoreon NightClub | [701100](https://steamdb.info/app/701100/) | |
| World of Guns: VR | [1111760](https://steamdb.info/app/1111760/) | Shows its VR menu flat, with a laser that never moves |
| BlazeRush | [302710](https://steamdb.info/app/302710/) | The Linux build has no VR. The Windows build under Proton is untested |
| Overkill VR | [518720](https://steamdb.info/app/518720/) | White window, nothing in the headset |
| Dark Room VR | [1394640](https://steamdb.info/app/1394640/) | Same, after a hidden first-run dialog |

**Missing or broken in xrizer.**

| Game | AppID | Cause |
|---|---|---|
| fpsVR | [908520](https://steamdb.info/app/908520/) | xrizer has no OpenVR overlay support, so no overlay application works |
| Microsoft Maquette | [967490](https://steamdb.info/app/967490/) | `GetPlayAreaSize` and `GetPlayAreaRect` are not implemented |
| Surgeon Simulator VR: Meet The Medic | [457420](https://steamdb.info/app/457420/) | Needs the old `IVRSystem_007` interface |
| Poly Runner VR | [462910](https://steamdb.info/app/462910/) | Asked forever for `IVRCompositor_013`. xrizer patch 0023 adds it: needs a new test |
| Water Bears VR | [394130](https://steamdb.info/app/394130/) | The swapchain is recreated every frame and the panel stays dark |
| War Robots VR | [672640](https://steamdb.info/app/672640/) | Waited for a "headset is worn" signal. We added it since (Monado 0075, 0087, 0116; xrizer 0003): needs a new test |
| Meditation VR | [1301850](https://steamdb.info/app/1301850/) | Healthy session, black image. One attempt |

**The game or Proton.**

| Game | AppID | Cause |
|---|---|---|
| DOOM VFR | [650000](https://steamdb.info/app/650000/) | Not run with xrizer. OpenComposite aborts on `xrCreateXDevListMNDX`, and with SteamVR and Oasis the game dies in `vkAcquireNextImageKHR` |
| NVIDIA VR Funhouse | [468700](https://steamdb.info/app/468700/) | Needs CUDA for GPU PhysX, and Proton ships an empty `nvcuda.dll`. GE-Proton11-5 with `PROTON_NVIDIA_NVCUDA=1` is untested |
| InCell VR | [396030](https://steamdb.info/app/396030/) | Linux build that calls an Oculus library that never existed on Linux. `tools/ovrplugin-stub/` moves the failure to the game's own old OpenVR library |
| InMind VR | [343740](https://steamdb.info/app/343740/) | Same library; this build has no OpenVR support at all |
| Back to Dinosaur Island 2 | [452640](https://steamdb.info/app/452640/) | Crashes on launch |
| Arkio | [1053760](https://steamdb.info/app/1053760/) | Crashes when VR is switched on. One attempt |
| Playable Alpha Demo | [3494600](https://steamdb.info/app/3494600/) | Stuck on its loading screen. One attempt |
| Blade Runner 9732 | [developer site](https://br9732.quentinlengele.com/) | Not on Steam. Started directly with Proton it never loads xrizer |

**Not a VR game:** Transmissions: Element 120 is a flat Half-Life 2 mod, although Steam marks it as VR.
**OpenVR Benchmark** ([955610](https://steamdb.info/app/955610/)) runs, but Monado's pacer caps its score, and only the first run of each process is valid.

## Not tried with Monado and xrizer

- Worked with SteamVR and the Oasis driver ([140](140-games-and-approach-comparison.md)): Half-Life: Alyx, Batman: Arkham VR
  (buttons assigned by hand).
- No recorded test at all: After the Fall, Alien: Rogue Incursion, Fallout 4 VR, Into the Radius, Pavlov, Sairento VR,
  The Walking Dead: Saints & Sinners, The Talos Principle VR, Tilt Brush, I Expect You To Die 2.

## Trap: Steam launch options edited on disk don't exist

Every title needs `XR_RUNTIME_JSON=... IPC_IGNORE_VERSION=1 PRESSURE_VESSEL_FILESYSTEMS_RW=...`. Steam reads
`localconfig.vdf` only when it starts and overwrites it when it exits, so an edit made while it runs is lost and the game falls back to
2D. Either set the options in the Steam UI, or export the three variables **before starting the Steam client**: every game
inherits them (checked in `/proc/<pid>/environ`).

## Trap: Steam silently re-adds SteamVR to openvrpaths.vrpath on every startup

A game that runs but shows nothing in the headset usually loaded SteamVR instead of xrizer. The game's own log says
`VRInitError_Init_InterfaceNotFound`. Fix: `scripts/sanity-check.sh soft --fix-vrpath`, then restart Steam. If a Proton title still picks
the old order, delete `compatdata/<appid>/pfx/drive_c/vrclient/` and its private copy of the file,
`compatdata/<appid>/pfx/drive_c/users/steamuser/AppData/Local/openvr/openvrpaths.vrpath`.

## Trap: overlapping VR game launches plus background Steam downloads can hang the desktop

Two titles at once, plus a large download, took the desktop and `monado-service` down. Before the next title:
`scripts/game-stop.py status` shows nothing running, Monado's log shows the matching `client_disconnected`, and Steam is not downloading.

## The fps ceiling was the app pacer, not the GPU, tracking or engines

In August most titles were stuck at 30, 40 or 45 fps, whatever the engine. Monado's app pacer doubled the frame period
whenever its GPU column passed 11.11 ms, and the pipelined mode added a second delay. Same title, Dead Herring VR:

| Configuration | fps |
|---|---|
| Default | 44 |
| Half the pixels | 45, so not the GPU |
| Patch 0092 | 58 |
| Patch 0092 and `U_PACING_APP_USE_MIN_FRAME_PERIOD=true` | **89-90** |

Both are in the published build and the launcher (`VR_MIN_PERIOD=0` reverts). Results recorded before this fix look worse than the title is.
