# 03 — G2 motion controllers: 6DoF, setup, limits, pairing

Purpose: entry point for the controllers. For: anyone running a G2 on Linux, and whoever works on the driver. State:
both hands track in 6DoF in games, experimental, needs patches that are not in the applied series.

## Current state

| Function | State |
|---|---|
| Buttons, sticks, triggers, grips | work ([input map](49-controller-input-map.md)) |
| Rotation (3DoF) | works with the applied series; position is estimated |
| Position (6DoF) | optical tracking by the headset's cameras; up to about 70 % of the arm, see [reach](#reach) |
| Vibration | opt-in over host Bluetooth, not validated ([136](136-g2-controllers-system-bluetooth.md)) |

6DoF was measured with both controllers on a host Bluetooth adapter ([136](136-g2-controllers-system-bluetooth.md)),
Monado 735e29e4e, Basalt 805c978, xrizer and Proton Experimental, everything in containers. It has not been measured
over the headset's own radio. Titles played with both hands include I Expect You To Die and Propagation VR (with a 50 degree
hand tilt) and Blast the Past (tilt 0); [the full list](23-game-compatibility.md#current-stack). The tilt is set with `XRIZER_HAND_TILT_FILE`
([patches/xrizer](../patches/xrizer/README.md#hand-pitch)).

## Set it up

1. **Build.** On Monado 735e29e4e, apply the 77 patches of
   [applies-on-base.txt](../patches/monado/applies-on-base.txt) and then the 83 of
   [controllers-6dof/applies-on-series.txt](../patches/monado/controllers-6dof/applies-on-series.txt), with plain `git am`:

   ```bash
   dir=/path/to/reverb-g2/patches/monado/controllers-6dof   # run inside the Monado tree, after the 77
   grep -v '^#' "$dir/applies-on-series.txt" | sed "s|^|$dir/|" | xargs git am
   ```
2. **Adapter.** Bond the controllers to a host Bluetooth adapter ([136](136-g2-controllers-system-bluetooth.md)) and put
   the adapter on a USB extension near the player. In a rear port of the computer, reports were lost for up to 1.9 s at
   playing distance; on the extension there was no hole over 0.06 s while playing. RSSI does not predict it.
3. **Controllers on** before `monado-service` starts. Keep the room light on: the reach figures were taken with it.
4. **Set these for `monado-service`** (the set that was worn):

   ```bash
   # controllers
   WMR_CONSTELLATION_CONTROLLERS=1
   WMR_CONSTELLATION_TRACKER_GRAVITY_GATE_DEG=30
   WMR_CONTROLLER_SOLVE_YAW_CORRECT=0.05
   WMR_CONSTELLATION_YAW_PRIOR_DEG=60
   WMR_CONSTELLATION_SEED_PRIOR=1
   WMR_CONSTELLATION_HOLD_MS=600000        # a lost hand stays where it was last seen
   WMR_CONSTELLATION_POS_FILTER=2
   WMR_CONTROLLER_CAM_EXPOSURE_US=2000
   WMR_CONTROLLER_POS_HORIZON_MS=50        # bounded position prediction
   WMR_CONTROLLER_POS_CAM_HOLD_MS=30       # position stays on one camera, less jitter
   WMR_CONTROLLER_GRAVITY_PULL=1           # corrects tilt while the hand moves
   # head tracking and frame pacing used with them
   WMR_CAM_TS_MID_EXPOSURE=1
   SLAM_PREDICTION_TYPE=2
   SLAM_PRED_FREEZE_POSITION=1
   SLAM_PRED_POSITION_HORIZON_MS=60
   SLAM_CORRECTION_SPREAD_MS=25
   SLAM_CORRECTION_AVG_N=3
   SLAM_QUAT_NORM_CHECK=1
   SLAM_SESSION_ANCHOR_RADIUS_CM=300
   VIT_QUEUE_DEPTH=1
   XRT_COMPOSITOR_SCALE_PERCENTAGE=85
   U_PACING_APP_PIPELINED=false
   ```

   `XRT_COMPOSITOR_SCALE_PERCENTAGE=85` was chosen for one heavy title; raise it for lighter ones (Droid Repair Bay ran at
   85-93 fps at 100 %). For the floor at your eye height add `XRT_RECENTER_HEAD_HEIGHT` and run `monado-ctl -c` once the
   headset is on ([23](23-game-compatibility.md#start-height-and-position)).

   Some worn runs also set `WMR_CONTROLLER_CAM_EXPOSURE_FILE=<file>`, a live exposure control. It starts in automatic
   mode; write `manual 2000` into the file to keep the fixed value. `CONSTELLATION_TRACKER_DATA_RECORDER_OUTPUT=<file>`
   records the camera frames' tracking data for offline replay.

Leave the LED level and the left-hand gyro options unset (see [tried and dropped](#tried-and-dropped)).

## Reach

Best round, 200 s, room light on. *Solvable*: the recorded camera frames give a pose of at least 6 LEDs under 1.5 px when
replayed without gates. *Kept*: the game received it.

| Distance to the headset | Left solvable / kept | Right solvable / kept | LEDs matched (left / right) |
|---|---|---|---|
| 15-25 cm | 31 / 23 % | no data | 7.4 / no data |
| 25-35 cm | 70 / 67 % | 82 / 78 % | 7.0 / 6.3 |
| 35-45 cm | 95 / 92 % | 96 / 93 % | 7.3 / 6.9 |
| 45-55 cm | 98 / 92 % | 89 / 83 % | 6.6 / 5.7 |
| 55-65 cm | 78 / 53 % | 73 / 57 % | 5.5 / 5.3 |
| 65-75 cm | 26 / 12 % | 22 / 9 % | 5.1 / 5.1 |

Worn, it tracks up to about 70 % of the arm in any direction (up, down, forward), and slow and medium movement is almost
perfect. Share of the time with a position newer than 0.12 s by turn rate: at 120-240 deg/s 77 % left and 82 % right; at
240-400 deg/s 60 % left and 48 % right (only 3-5 s of data at that rate).

## Limits

- **Past 65 cm** the hand is mostly lost.
- **Fast movement** loses the hand even close to the headset; it recovers quickly. At 1-2 m/s the optical tracker solves far
  fewer frames, and a shorter exposure does not help (500, 1000 and 2000 us tried).
- **The hand stands still in some frames while it moves.** Worn, SUPERHOT, 2027-01-01, with `WMR_CONTROLLER_POS_HORIZON_MS=35`: 35-36 % of the
  frames of a moving hand had the same position as the frame before. Oasis, same game and gestures: 0 %. The cameras place the hand 30 times
  a second, the newest position is mostly 36 to 84 ms old (5th to 95th percentile, median 51) when a game asks, and the horizon stops the prediction before the next one
  arrives. A simulation on recorded positions, somewhat older than those, gives the same share, and 13 % with a horizon of 60.
- **Angular velocity** is given in world space since patch 0159 (predicted orientation at 33 ms over 4 rad/s: median error
  16.1 degrees before, 1.7 after, on recordings). No wearer has judged it.
- **A headset that drops off the USB bus** gets its sensors back (patch 0160), not its tracking cameras: restart
  `monado-service` ([06](06-known-issues.md#the-headset-drops-off-usb-while-running)).
- **Near hands** can be rejected: one session had 63-90 % solvable at 15-25 cm and only 23-52 % kept. Open.
- **Tilt:** the left hand kept a tilt error over 30 degrees in about 10 % of replayed samples; wrong camera solves are
  the believed cause, not confirmed.
- **Heading recovery** (replacing a wrong trusted heading) is covered by unit tests only; it has not fired live.

## What made it usable

| Symptom | Fix |
|---|---|
| Hands frozen or tilted: the IMU fusion only corrected tilt while the controller was still | `WMR_CONTROLLER_GRAVITY_PULL=1` (default 0). In replay, right hand: tilt error over 30 degrees in 37 % of samples before, 0-1 % after |
| A hand that never appears: one solve within 15 degrees was enough to trust a heading, and a wrong one made the 60 degree prior reject every correct solve | always on: 8 consecutive agreeing frames to trust a heading, and it is replaced when rejected solves agree on another for 1 s with none accepted |
| Reports lost at playing distance | adapter placement (above) |
| Jitter between cameras | `WMR_CONTROLLER_POS_CAM_HOLD_MS=30` |
| Punches and throws not registering: the linear velocity was always zero but flagged valid | always on since patch 0158; worn in SUPERHOT VR |

## Tried and dropped

- **More camera exposure** (light on, right hand, stepped live): 1000 us 62 % tracked, 2000 us 60 %, 4000 us 12 %,
  6000 us 1 %, with 7, 18, 40 and 51 blobs per image. More exposure adds room light, not LEDs.
- **LED pulse level** (`WMR_CONTROLLER_LED_INTENSITY`). The number was read as inverse, 60 bright and 200 and more dim, because tracking fell as it rose
  (solvable 32 % at 200, 14 % at 399, right hand). **That reading is in doubt since 2027-01-02:** in the same worn sweep the blobs grow with the number (median of all blobs 10, 13 and 17 px at 60, 200 and 399),
  so the higher numbers probably give more light and lose to a size limit of the tracker ([161](161-monado-26-and-the-blob-size-limit.md)). Level 60, better than the power-on level in an earlier test, was worse
  worn in a game: losses per 10 s at 35-50 cm went from 4.1 to 8.3 (left) and 3.9 to 7.0 (right), plus 25 s with neither
  hand solvable (cause not proven). The controller keeps the last level until it is power-cycled.
- **`U_PACING_APP_EXCLUDE_SLOT_WAIT=1`**: late frames unchanged (about 64 %). `U_PACING_APP_PIPELINED=true` on top:
  55-59 %, no difference to the wearer.
- **Left-hand gyro options** (`WMR_CONTROLLER_LEFT_YAW_GYRO_INVERT`, `WMR_CONTROLLER_LEFT_GYRO_FIT`): with them the axes
  are 5 degrees off on this unit, without them 0.4-0.6 degrees. Keep them off.

## How the controllers communicate

Two paths, one driver family:

- **Headset radio** (factory bond). The controllers talk Bluetooth to the headset's own radio (2402-2480 MHz,
  [10](10-resources.md)) and their packets are tunneled through the headset's HID stream, shared with the headset's
  IMU, camera timestamps and status (`wmr_hmd_controller.c`). No pairing is needed: the bond survives power cycles, USB
  re-enumerations and OS changes.
- **Host Bluetooth adapter** (`wmr_bt_controller.c`), after re-bonding them ([136](136-g2-controllers-system-bluetooth.md);
  for Oasis/SteamVR, [138](138-oasis-ignition-system-bt-controllers.md)).

With the applied series, turn the controllers on **before** `monado-service` starts; there is no hotplug path. The
controllers-6dof series reopens a Bluetooth controller whose HID node goes away, but a paired controller with no node at
service start still gets no device.

## What the applied series fixes

Numbers and upstream status in [patches/monado](../patches/monado/README.md) and [18](18-monado-upstreaming.md).

| Area | Fix |
|---|---|
| Inputs | stick clamp and dead zone, `squeeze/click` threshold, haptic output name, input timestamps, label typos |
| Firmware reads | 3 retries with backoff, 1 ms pacing, leak fix |
| Status wait | bounded (~10 s) wait for both controllers, re-requesting once per second |
| Direct Bluetooth thread | tolerates transient read errors (gives up after 10 in a row) |
| Bindings | native `microsoft/motion_controller` profile (`patches/monado/0011`) |

The HP driver had remap tables only for the Touch and simple profiles, so no binding suggested under
`microsoft/motion_controller` ever resolved. Active-profile selection walks the driver's table in order, so an app that
also suggests `oculus/touch_controller` gets that one. The G2 has no touchpad (it has X/Y/A/B), which the generic WMR
profile cannot express; touchpad controllers are in [62](62-who-else-can-use-this.md). In the Touch
profile `menu` exists only on the left hand, and `squeeze` has only a `value` component.

Check: `monado-service`'s log shows `left: HP Reverb G2 Left Controller` / `right: ... Right Controller`;
`XRT_DEBUG_GUI=1` shows live sticks, battery and IMU per controller. Resting sticks read (0,0).

## Pairing

### Link model and bonding

Pairing is literal Bluetooth bonding between a controller and the headset radio:

- **The bond lives in the controller + headset radio pair**, one headset at a time ("Motion
  controllers only support being paired to one PC at a time"). It persists through months of power
  cycles, USB storms, port changes and OS changes (verified live: `controller-pair-check.py` reads
  `paired, offline`, VID 045e PID 066a, straight over HID with the service down).
- **Hold the battery-compartment button a few seconds** → the bond is ERASED *and* the controller
  enters discovery (slow LED pulse). From there any G2 can adopt it, like re-pairing a BT peripheral
  to a new phone. The erase is the physical button, never a host command.
- **Adoption is one controller at a time, per hand slot**: Oasis asks for each hand separately
  (*"A Left motion controller is currently paired, would you like to unpair it and pair a new Left
  motion controller now?"*, `docs/31`). Hand slots are fixed by design: the controllers broadcast
  their handedness in their BT names ("Motion controller - Left"/"- Right"), the protocol has
  per-hand channels, and the part numbers differ (right `M09967-001`, left `-002`, `docs/63`).
- **Calibration travels with the controller**: the factory calibration blocks (gyro/accel
  matrices, LED model) live in the controller and are read at every connect (`docs/47` Layer 2),
  so a re-bonded or adopted spare arrives fully calibrated. Controllers are migratable between G2
  units.
- Both controllers keep their factory Bluetooth address across an erase/re-pair; "erase" removes
  only the link key. (The addresses themselves are not reproduced in this repo; placeholders such as
  `<CTRL-BDA-A>` are used below.)

**Bench rule: on a Linux-only bench the pairing button is ONE-WAY.** Do not press it unless a
Windows machine with Oasis is available to re-pair (or the host-adapter route of `docs/136`). If
pairing is ever tested from Linux, do it deliberately: `controller-pair-check.py` before and after,
ONE controller only, a recovery path ready, the other controller left paired as a live control.

**Two ways to get a bond on Linux today:** (a) bond the controllers to a *host* Bluetooth adapter
(works, all controls confirmed, `docs/136`; Monado's `wmr_bt_controller.c` then drives them, and
Oasis/SteamVR does too, `docs/138`); (b) pair them to the *headset* radio, which still requires Windows/Oasis
(this section).

### Reading pairing state

```bash
./scripts/controller-pair-check.py [seconds]   # default 6s
```

Sends the status request (report `0x16`, subtype `0x17`) to the HoloLens Sensors device
(045e:0659) and decodes the response per controller. Works with or without `monado-service`
running (the hidraw can be opened more than once). The `0x17` status packets are actually
**streamed passively** (16 packets in 4 s with zero writes), so the request is not what produces
them. Layout: one packet per controller, byte 2 = `0x0` UNPAIRED, `0x1` OFFLINE, `0x2` ONLINE, followed by VID/PID
once paired (e.g. `17 00 02 5e 04 6a` = left, online, 045e:066a; `17 01 00 00 00 00 00` = right,
unpaired). `unlock_wmr.exe` (the Oasis "unlock" utility) was disassembled with the method of
`docs/09-oasis-driver-re.md`: its only `HidD_SetFeature` call is the same Display Enable command
Monado already sends, plus a ~6 s PnP-polling loop — it is a UI that waits for the controller, and
carries no pair command itself. The pairing traffic comes from Oasis's driver.

### The decoded PAIR protocol (from live Windows USBPcap captures of Oasis pairings)

`wmr_protocol.h` already names the BT-control subtypes, and Monado only ever sends the status query:

```c
/* Messages we can send the G2 via WMR_MS_HOLOLENS_MSG_BT_CONTROL (0x16) */
WMR_BT_CONTROL_MSG_ONLINE_STATUS  = 0x04,
WMR_BT_CONTROL_MSG_PAIR           = 0x05,
WMR_BT_CONTROL_MSG_UNPAIR         = 0x06,
WMR_BT_CONTROL_MSG_PAIRING_STATUS = 0x08,
WMR_BT_CONTROL_MSG_CMD_STATUS     = 0x09,
```

**The command, as seen on the wire (Oasis):**

```
SET_REPORT, bmRequestType 0x21, wValue=0x0316  ->  ReportID 0x16, ReportType FEATURE (3)
wIndex=2 (HoloLens Sensors HID interface), wLength=64
payload: 16 05 <hand> 00 00 ... (61 zero bytes)        hand: 00 = left, 01 = right
```

- Delivery is a HID SET_REPORT over the CONTROL endpoint, which on Linux means `HIDIOCSFEATURE`.
  `os.write()` of report 0x16 does not reach the command handler.
- Interface 2 is the only HID interface; interfaces 3/4 are vendor-specific (a WinUSB binding on
  interface 3 carries fixed-rate IMU/camera streams) and see zero host-initiated commands from
  Oasis. Every control transfer in the 444 s session targets `wIndex 2`.
- Subtypes seen: `16 09 <hand>` (CMD_STATUS) loosely interspersed with the pairing UI events (not a
  tight precursor of PAIR: gaps of 7 s, 28 s, 47 s before, 19 s after); `16 06 <hand>` (UNPAIR) once in
  one capture, left; **`16 07 00`**, undocumented, once, between a failed first attempt and the
  successful retry (a later single clean left pairing needed neither; a probe of `16 07` alone on
  an idle radio is accepted and silent, unknown meaning); the right hand has re-paired directly
  on top of an existing bond with no UNPAIR.
- Host→headset Output report `02 xx 00...` (65 bytes) is a separate channel with the fixed
  vocabulary `{04,06,07,08,0b}`: `02 08` is a dense post-enumeration burst (the config-block reader in
  `wmr_hmd.c`), not a pairing poll or heartbeat; six `02 07` frames bracket the radio's CONNECTED
  event ~8 s after PAIR (a polling-profile refresh on a new HID device, not an enter-pairing-mode
  command). Around PAIR itself (t = -2..+12 s) the only host frames are `16 05` and those `02 07`.

**Host commands in the long two-controller Oasis session** (`unlock_wmr.exe`, t in seconds; the single-hand
captures are consistent with it):

| t (s) | host → radio (report 0x16, Feature only, never Output) | radio-side result |
|---|---|---|
| 182.1 | `16 09 00` (CMD_STATUS, left) | routine status |
| 254.4 | `16 06 00` (UNPAIR, left) | `COMMAND_DELETE_NVRAM_DATA` "special case unbonding device" |
| 276.9 | `16 05 00` (PAIR, left) | inquiry started; `inquiry complete`, nothing found at 283.3 (controller not yet in discovery) |
| 370.4 | `16 07 00` (undocumented) | no attributable log line |
| 373.9 / 380.9 | `16 09 00` / `16 05 00` (retry) | `Found by address: Motion Controller - Left`, RSSI -43, same BT address as before the unbond; CONNECTED at ~389 (new link key) |
| 395.5 / 423.4 | `16 09 01` / `16 05 01` (PAIR, right) | found first try, RSSI -53, CONNECTED at ~431; no UNPAIR was sent for the right hand |

A second capture ("long", next morning) shows `16 09 00`, `16 09 01`, then `16 05 01` (right) with no unpair.

**Oasis's flow** (from its wiki): exit SteamVR → run "unlock" → replug USB when asked → it prompts **per
controller, LEFT first** → hold the hidden button until the slow pulse → OK → repeat for the right →
power-cycle both. Re-run once per computer, per headset, after pairing a new controller, after a Windows
reinstall or a GPU change. Adopting a second-hand spare (`TPC-Q077-C1`/`-C2`, `docs/63`) arrives paired to
someone else's headset or to nothing, so it currently needs this flow.

**The radio-side state machine** (the headset narrates it as ASCII on report `0x05`,
`WMR_BT_IFACE_MSG_DEBUG`, subtype 0x19; report `0x03` carries the firmware log, 8 fixed 63-byte
records after one `Dlo+` magic). One clean left pairing (host `16 05 00` at t=188.331):

| t (s) | event |
|---|---|
| 188.332 | 0x03: `Received pair request MC: 0`, `New pairingStatus: 1` (+1 ms) |
| 188.334-188.339 | 0x05: `COMMAND_SET_VISIBILITY` → `COMMAND_SET_PAIRING_MODE` ("pairing allowed 1") → `COMMAND_INQUIRY` → `inquiry started`, all within ~10 ms of the PAIR write; 0x03 `CmdStatus Success` at 188.341 |
| 189.514 | `Found by address: Motion Controller - Left`, RSSI -48 (1.2 s after the inquiry started) |
| 194.743 | `inquiry complete` (the scan always runs its full ~5.2 s) |
| 194.746-196.620 | `HIDH_COMMAND_CONNECT` → SDP → Product ID `0x066a` → HID service → IO-caps exchange → **new BR/EDR link key** → NVRAM write → encrypted → `CONNECTED`; the controller's own feature reports (`0x4`,`0x7`,`0x8`: config/calibration blobs) are then pulled |

**PAIR-to-CONNECTED is a stable ~8.3 s** (8.27, 8.3, ~7 in three captures). The first attempt in
the long capture timed out (`inquiry complete`, nothing found) because the controller was not yet in
discovery; a retry succeeded. The minimum discovery window has not been characterized.
UNPAIR (`16 06 00`) logs `HIDH_COMMAND_VIRTUAL_UNPLUG` / `COMMAND_DELETE_NVRAM_DATA`, then ~20 s of
`BTM_PAIRED_DEVICE_LINK_KEYS_REQUEST_EVT` as the old bond retries.
The `0x17` status flips UNPAIRED → OFFLINE → ONLINE within ~50 ms of the link-key event
(`17 00 00 00 00 00` → `17 00 01 5e 04 00` → `17 00 02 5e 04 6a`), a tight cross-check for
any future capture.

**The "provisioning preamble" is not a host command.** At every enumeration the radio log shows
`COMMAND_SET_LOCAL_BDA` (`WMR Embedded Host Address [<CTRL-BDA-C>]`), `COMMAND_SET_LEFT_REMOTE_BDA`
(`Provisioned MC_LEFT <<CTRL-BDA-A>>`), `COMMAND_SET_RIGHT_REMOTE_BDA` (`Provisioned MC_RIGHT
<<CTRL-BDA-B>>`), `HIDH_COMMAND_ADD` and `COMMAND_PUSH_NVRAM_DATA`. In both windows of the capture
the only host→device frames are string-descriptor boilerplate, empty interrupt re-arms and one
content-free `SET_IDLE`: the WICED radio is reloading its own NVRAM at chip init, not receiving a push.
Windows re-enumerates the sensors device too (address 2 → 5), so this appears once per enumeration.

**Capture-decoding recipe.** tshark exposes HID-class setup fields under `usbhid.setup.*`
(`bRequest`, `wValue` with `ReportID`/`ReportType`, `wIndex`, `wLength`), not `usb.setup.*`; the SET_REPORT
payload is in `usb.data_fragment` (`usbhid.data` / `usbhid.data.report_id` also work), not
`usb.capdata`. Filter `usb.bmRequestType==0x21 and usb.bus_id==2 and usb.data_fragment`, list the
distinct first-byte prefixes: the `0x16` frames stand out from the `02 08` noise (>99% of traffic).
`usbhid.data.report_id==5` recovers the radio's debug log as ASCII, `==3` the firmware log.
`usbmon` (`/sys/kernel/debug/usb/usbmon`) shows the setup bytes of what Linux itself sends, but cannot
decode an existing Windows capture. Captures are large (0.4-1.5 GB) and are not committed.

### Negative results: PAIR from Linux does not start the inquiry

`controller-pair.py` sends `{0x16, 0x05, hand}` and is the harness (correct bytes, correct delivery,
resilient reopen, passive watch). On a genuinely unpaired controller in discovery (slow pulse) it
**never pairs**: the radio's 0x05 log stays completely silent for 35-40 s windows, where Windows' identical
write produces `inquiry started` within 10 ms. Ruled out, each checked against the Windows capture
or on the wire:

- **Command bytes** (`16 05 01` / `16 05 00`): identical to Oasis.
- **Report type** (Feature vs Output), **report size** (64 bytes), **`wLength`** (64), **interface/`wIndex`** (2): identical.
  Report 0x16 is declared Output, Feature and Input in the descriptor; both control variants were tried.
- **Delivery path**: `usbmon` shows our send as `21 09 0316 0002 0040`, completion status 0, all 64 bytes
  transferred, byte-for-byte the Windows frame. The device ACKs it at the USB level and the firmware
  still does not act on it; a clean ACK does not mean dispatch.
- **Ordering and polling**: a `16 09` before PAIR, sustained `02 08` polling, single-shot, sustained
  resend, active polling, and fire-once-then-listen (each SET_REPORT re-enumerates the radio, so
  hammering interrupts a pairing in progress) all fail. A bug in an early harness (sending `02` as
  Feature, rejected on every send and forcing a re-enumeration loop) was fixed and the negative held.
- **Other USB devices/interfaces**: the presence device (03f0:0580) exchanges only a firmware-version
  query (`50 01` → ASCII `QA85QAPV1`, `QA85QBLV1`, `QA85QDPV1`) and a pair of `04 01` / `04 00`
  Display-Enable-shaped reports early on, and is silent around every PAIR; the `col01/02/03` nodes
  are Windows PnP collections inside interface 2.
- **Enum values past 0x17 looked inert** in an early `os.write` probe (all answered by the same `0x17`
  stream): that probe never reached the command handler (see delivery above) and proves nothing about
  the subtypes.
- **Enter-pairing-mode second command**: `MotionControllerHid.dll` / `MotionControllerSystem.dll`
  (the Microsoft "CrystalKey" WMR driver stack in the same DriverStore package as `HoloLensSensors.dll`)
  contain `bth_pairingProcessSendEnterPairingMode` and a gated "paired" flag in WPP-trace strings with
  no code references (a PDB/TMF would be needed), and `MotionControllerHid.dll` imports no
  `HidD_SetFeature` (it writes Output reports via async `WriteFile`). The capture shows no such command
  on the wire ("`02 xx`" traffic around PAIR is only the `02 07` connect refresh), so this lead is
  not supported.
- **Windows Settings → Bluetooth → Add device** pairs to the PC's own radio and is not the Oasis path
  (`docs/31`).

The gap is therefore not in anything visible at the USB layer. What is left is either host-side
driver or session state invisible to USBPcap/usbmon, or radio-internal state.
**Untried leads** (desk research of 2026-10-10; no PAIR was sent):

1. **Oasis 1.0.4 ships a Linux `pair_bluetooth.sh` launch option** (Steam app 3824490,
   "to pair motion controllers on Samsung Odyssey+, HP Reverb and HP Reverb G2"; the Oasis wiki says it
   works like the controller part of the Windows unlock). Not read yet. Toemmsen's Wine patch
   (`Toemmsen96/oasis-bt-patch`) concerns already-paired controllers, not PAIR.
2. **thaytan's wmr-utilities** (`gitlab.freedesktop.org/thaytan/wmr-utilities`, `hp-reverb-g2-pairing.c`,
   BSL-1.0): sends `16 05 <0|1>` once as a 64-byte Feature report, then polls `16 09 <n>` and reads the
   reply flag (0 complete, 1 pending, 3 in progress, 2 failed, 4/5 paired, 6 unpaired), then `16 08` /
   `16 04` for MAC/VID/PID/online. Same wire bytes as ours; the differences are the access path
   (default hidapi-**libusb**, which detaches usbhid and claims the interface, where we always used
   hidraw with usbhid bound) and that it reads the `0x16` replies. A flag-0 reply prints "completed"
   with no message and send errors are not checked, so only the final MAC/VID line proves success.
3. **None of our Linux attempts decoded the 0x03 firmware log or the 0x16 replies**, so "the MCU never
   dispatches the command" and "it dispatches and declines" are still indistinguishable.
   `scripts/controller-pair-v2.py` has a reader thread started before any send, decoding 0x03 (all 8
   records), 0x05, 0x16 and 0x17 into JSONL + console. Modes: `--listen`, `--status L|R`,
   `--single-pair L|R` (exactly one `16 05`, gated by `--i-understand-this-erases-the-current-bond`;
   `16 06`/`16 07` are refused at the send layer), `--windows-preamble` (replays the capture's host setup
   before PAIR), `--dry-run`, `--selftest PCAP` (17/17 against the reference capture). The `16 08` reply
   layout is taken from wmr-utilities' struct and is unverified.

**Plan, cheapest first** (one controller in discovery, Monado stopped; a controller that pairs leaves
its host-adapter bond, `docs/136` has the way back): (a) `--single-pair` watching 0x03; (b) wmr-utilities
`--pair 0 -v` with both backends; (c) `--windows-preamble`; (d) read Oasis's `pair_bluetooth.sh`.
`controller-pair.py` never wires UNPAIR (unknown bond/slot semantics; the erase is always the physical
button); `scripts/controller-pair-btlog.py` reads the 0x05 log live.

## Battery status

**The raw data already exists; the question is only surfacing it.** `wmr_controller_hp.c` and
`wmr_controller_og.c` read a raw `uint8_t battery` from the controller's HID input report
(`last_input->battery = read8(&p)`), originally exposed only through the debug GUI
(`u_var_add_u8(..., "input.battery")`; `patches/monado/0040` now also feeds it to `libmonado`, below). `wmr_hmd.c` has no battery handling, as expected for a
wired headset.

- **Monado's internal plumbing**: `xrt_device::get_battery_status(xdev, out_present, out_charging,
  out_charge)` is wired to IPC and to `libmonado` (`mnd_root_get_device_battery_status`), but every
  driver fell back to the not-implemented stub. `patches/monado/0040` wires the parsed byte into it
  (`out_charge = raw / 255`), so `libmonado` clients can query it. `scripts/controller-battery-check.py`
  is the consumer, run from `vr-launcher.py` after Monado comes up and before the game/player starts.
  Motivation: a live session went unnoticed with a dying right-controller battery until its optical
  tracking starved (dimmer LEDs, fewer blobs) and that hand anchored meters off.
- **Nothing reaches OpenXR.** The real extension is `XR_EXT_interaction_profile_battery_state_display`
  (`XR_EXT_battery_status` does not exist); Monado has no entry for it and the headers are already
  vendored, so it would need implementing in Monado's OXR layer from scratch. Only needed if something
  in-headset (a per-controller colored light, a HUD) should show battery; the pre-session `libmonado`
  check does not need it.
- **The byte-to-fraction scale is 0-255.** Confirmed in `docs/46`: Windows' own HID scaling,
  `(raw*100)/255`, equals Monado's `raw/255.0f` (patches `0040`/`0079`). What the byte means
  physically (cell chemistry, charge curve) is covered in `docs/46`. `scripts/controller-battery-check.py`
  displays percent against a visual ceiling of 208 (`min(100, raw/208)`), because raw/255 showed a
  brand-new cell as a misleading 82 %; the driver logs every change of the raw byte.
- **The Windows `using_1v2_batteries` setting** (a literal config key in `driver_oasis.dll`, found with
  `strings` + `objdump` via `scripts/xref.py`, no decompiler) gates a choice between two cached lookups
  whose result is multiplied (`mulss`) into the battery reading before it is reported as a device
  property. It reads as a chemistry *display calibration curve* (alkaline AA vs 1.2 V NiMH rechargeable
  discharge differently), not a functional setting: nothing around it touches tracking, pairing or haptics.
  Pinning down the report descriptor's logical min/max would settle the scale; not chased further.

## Auto-sleep / standby (observed, not protocol-captured)

A controller left motionless for ~15 minutes powers itself off (LED off); its solves before that point
degrade to garbage near-origin poses (1.4-1.7 px reprojection error, fitting ambient IR blobs instead of the
constellation pattern; the constellation gravity gate correctly rejects them). Re-attach of an
already-registered controller after a mid-session power-on works without a Monado restart (distinct
from the finding that *unregistered* devices at startup are not hot-added).

This is almost certainly deliberate power saving (standard for wireless VR controllers), not a defect.
No HID command or protocol byte for it has been captured: `docs/12` only documents the panel's power
on/off (`SET_FEATURE {0x04, 0x01}` / `{0x04, 0x00}`). "It's protection" is an inference from industry
behavior plus the observed symptom; a `capture-hid.sh`-style capture spanning a sleep transition would
settle it.

## Orientation

Both hands follow the OpenXR grip convention for rotation. Heading has no absolute reference (no magnetometer):
`WMR_CONTROLLER_SOLVE_YAW_CORRECT` (controllers-6dof series) pulls it towards the optical solves. The applied series
carries two left-controller gyro corrections (`0062`, `0071`), both off by default and to be left off on the unit
measured (above). All eight factory calibration matrices of the two controllers are proper rotations.

To diagnose orientation, record labelled motions (still, pitch, still, roll, still, yaw, per hand, with
`WMR_CONTROLLER_CALIBRATION_LOG=1`, controllers-6dof series) and trace a figure-8 while watching a controller gizmo: a
constant offset closes the figure, drift does not.

## Open

- Reach past 65 cm, near hands, fast movement. Leads, none of them finished:
  - a fixed delay taken off the time asked for, instead of a short horizon. Simulated with 20 ms and a horizon of 60: 2 % of frames standing still
    at medium speed, half the shake. Built, not worn, and not in the published patches. It does nothing for the large jumps, which are lost tracking;
  - a shifted search for fast hands: helps the right hand on recordings, leaves gaps on the left;
  - lights that are always on (pattern 3 of the pulse command, [re-windows/04](re-windows/04-led-model.md)), which need no timing against the cameras: never tried. Under Oasis the
    wearer sees them clearly brighter than with this stack;
  - camera gain: it buys reach and costs solve quality ([59](59-tracking-volume-and-scale-protocols.md)); not tried with the 2000 us exposure;
  - how far ahead to predict, on recordings: [125](125-controller-6dof-root-cause-and-plan.md) for the hands, [130](130-position-horizon-sweep-2026-09-23.md) for the head;
  - hare_ware's newer tracker: [135](135-hare-ware-new-constellation-branch-first-test.md), [143](143-hare-ware-clock-fix-desk-ab.md).
- Why a device sometimes owns no blobs ([126](126-constellation-blob-ownership.md)) and the yaw ghost
  ([125](125-controller-6dof-root-cause-and-plan.md)).
- Vibration: over host Bluetooth, how to stop it is unknown ([136](136-g2-controllers-system-bluetooth.md)); over the
  headset tunnel the motor command is not decoded (`controllers-6dof/0078` has the plumbing only).
- Pairing through the headset radio from Linux (above).

## Related

[46](46-battery-management.md) battery, [47](47-calibration-onboarding.md) calibration and a new unit,
[49](49-controller-input-map.md) input map, [83](83-calibration-knobs.md) knobs,
[125](125-controller-6dof-root-cause-and-plan.md) 6DoF root causes and plan,
[126](126-constellation-blob-ownership.md) blob ownership, [129](129-phase-a-exposure-led-ab-2026-09-23.md) exposure and
LED desk A/B, [136](136-g2-controllers-system-bluetooth.md) host Bluetooth.
