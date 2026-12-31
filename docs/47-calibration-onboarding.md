# 47 — Calibration of the headset and the controllers, and what to check on a new G2

**Purpose:** say what calibration exists, what is applied automatically, what the user can adjust and how, and what is
missing. **For:** anyone setting up a G2 on this stack. **Status:** 2026-12-30, checked against the source; the
procedures marked *not tried* have not been run on the headset.

Related: [docs/03](03-controllers.md) (controller setup and 6DoF), [docs/83](83-calibration-knobs.md) (every option and
its default).

There is no calibration to run before first use. The factory data is stored in the headset and in each controller and is
read by the driver. What is left to the user is mostly the floor height, the eye distance and, in some games, the hand
pitch.

"6DoF series" below means [`patches/monado/controllers-6dof/`](../patches/monado/controllers-6dof/), which is not part
of the applied Monado series.

## What exists

| Item | Applied automatically | User can adjust | Missing |
|---|---|---|---|
| Headset IMU | Factory mix matrix and bias (constant term only) in 3DoF; with Basalt, raw samples plus that calibration. Gyro bias re-estimated at rest in 3DoF (6DoF series only) | Nothing | Temperature terms are not used; noise and drift over temperature not measured |
| Tracking cameras | Factory intrinsics and extrinsics, to SLAM and to controller tracking | Nothing | No independent reprojection check; a possible half-pixel offset of `cx`/`cy` on the SLAM path is untested |
| Camera to IMU | Factory extrinsic (the accelerometer pose is taken as the IMU pose). The factory data has no time offset | `WMR_CAM_TS_MID_EXPOSURE=1` (off by default, part of the [6DoF controller settings](03-controllers.md#set-it-up)) | No target-based extrinsic or time calibration ([80](80-aircar-6dof-yaw-drift-plan.md)) |
| Lens distortion | Factory polynomial, per eye and per colour | `WMR_{LEFT,RIGHT}_DISPLAY_VIEW_Y_OFFSET` (vertical shift, default 0) | Never checked through the lens. The factory per-eye rotation is not used in the view poses, and its size has not been read |
| Eye distance (IPD) | **Not applied.** The slider value is read from the headset but rendering uses 63 mm | The slider, plus `OXR_DEBUG_IPD_MM` ([P3](#p3-eye-distance)) | Feeding the slider value to the views |
| Floor height | **Not measured.** The floor is put 1.6 m below the point where the headset was when tracking started | `VR_EYE_HEIGHT_M` or `XRT_TRACKING_ORIGIN_OFFSET_Y` ([P1](#p1-floor-height)); with the 6DoF series, `XRT_RECENTER_HEAD_HEIGHT` ([P2](#p2-recentre)) | A measurement |
| Start position and heading | Wherever the headset was when tracking started | Recentre ([P2](#p2-recentre)) | |
| Play-space boundary | None | Nothing | No boundary is reported to games |
| Controller IMU | Factory mix matrix and bias (constant term only). Tilt corrected at rest. With the 6DoF series: gyro bias re-estimated at rest, tilt taken at start | `WMR_CONTROLLER_GRAVITY_PULL=1` corrects tilt while moving (6DoF series, default 0) | Accelerometer bias and scale check, gyro scale check. The gyro bias is not saved between sessions, and nothing observes heading |
| Controller LEDs against IMU | 6DoF series: factory LED model, and a fixed half-turn about X between the model and the IMU | Nothing | Nothing known |
| Stick centres | None. The sticks carry no centre calibration | `WMR_STICK_DEADZONE`; `WMR_STICK_AUTOCENTER=1` (6DoF series) ([P5](#p5-sticks)) | |
| Hand pose in games | The grip pose of the driver, which is not separated from the aim pose | Pitch only, `XRIZER_HAND_TILT_FILE` ([P4](#p4-hand-pitch)) | Position, roll and yaw of the hand; per-wearer setup |

Notes:

- **Controller factory data is cached.** It is read from the controller once and then from
  `~/.config/monado/wmr/controller-*.json`; delete that file to read it again. It travels with the controller, so a
  re-paired or spare controller brings its own ([docs/03](03-controllers.md#pairing)).
- **Windows:** we found no user-run controller calibration there either. Windows keeps its own cache of the controller
  data, which can be deleted so that it is rebuilt ([31](31-windows-bringup-and-errors.md)).
- **Model-wide corrections are not per-unit calibration.** They are driver code and defaults that apply to every G2.
  The exception is the left-hand gyro options (patches 0062 and 0071): leave them off. On the unit measured with 6DoF
  controllers the axes are 5 degrees off with them and 0.4-0.6 degrees without
  ([docs/03](03-controllers.md#tried-and-dropped)).
- **HMD gyro mounting error** (`WMR_HMD_GYRO_MOUNT_FIX`): a measured 9 % leak did not hold on two later passes (slope
  under 0.3 % over 9518 degrees of yaw). Keep it off.

## Procedures

### P1. Floor height

*Not tried from a table start.*

The driver takes the headset to be 1.6 m above the floor when tracking starts. Starting from a table makes the player
appear too high in standing games.

1. Choose where the headset is when tracking starts (on your head, or a fixed spot on a table) and measure from the
   floor to the lenses there: `h` in metres.
2. With `scripts/jack-in-wayland.sh`: set `VR_EYE_HEIGHT_M=<h>` (or `EYE_HEIGHT_STANDING_M` / `EYE_HEIGHT_SEATED_M` in
   `~/vr/vr-profile.conf`). With anything else: give `monado-service` `XRT_TRACKING_ORIGIN_OFFSET_Y=<h - 1.6>` (in the
   [container test](../container-test/README.md), through `VR_ENV`).
3. Start from that same spot every time.
4. Check in the headset: a controller laid on the real floor should appear on the virtual floor.

With the 6DoF series the floor can instead be set from your eye height once the headset is on
([23](23-game-compatibility.md#start-height-and-position)).

### P2. Recentre

In games running through xrizer, this resets heading and horizontal position; in standing games the floor stays
where the runtime has it.

- Hold the menu button for 3 s, or
- touch the file named by `XRIZER_RECENTER_FILE` (default `$HOME/vr/logs/xrizer-recenter`).

See [xrizer patches](../patches/xrizer/README.md) 0001, 0004, 0008 and 0009.

To set the floor too (6DoF series, patch 0156): give `monado-service` `XRT_RECENTER_HEAD_HEIGHT=<eye height in m>` and
run `monado-ctl -c` once the headset is on ([23](23-game-compatibility.md#start-height-and-position)). Worn.

### P3. Eye distance

*Not tried.*

1. Set the slider on the headset to your eyes.
2. Read the value in mm and set `OXR_DEBUG_IPD_MM=<whole mm>` in the environment of the **game** (the OpenXR client),
   not of `monado-service`.

### P4. Hand pitch

Point `XRIZER_HAND_TILT_FILE` to a file with `<app id or default> <degrees>` lines; a positive value raises the hands,
and the file is re-read while the game runs. Format and values used so far:
[xrizer patches](../patches/xrizer/README.md#hand-pitch).

### P5. Sticks

The launcher sets `WMR_STICK_DEADZONE=0.15` (the driver default is 0). With the 6DoF series,
`WMR_STICK_AUTOCENTER=1` measures each stick's centre in the first 5 s: do not touch the sticks, then read the
`stick autocenter ... offset=` log lines. An offset of 0.25 or more points to a worn stick.

### P6. Controller IMU at rest

*Not run as a procedure.* Needs the 6DoF series and `XRT_LOG=info`.

1. Turn both controllers on, start the session and set them still.
2. Stay under 30 s without motion: after that the firmware sends zeroed IMU fields.
3. Read `gyro bias auto-estimate` (deg/min) and the `accel=` value of the `gyro_bias_auto` lines marked `STILL`
   (gravity is 9.81 m/s²). Repeat cold and warm.

The lines name an internal address, not the hand. References: gyro bias at rest has measured 72 deg/min (left) and 20
deg/min (right) ([125](125-controller-6dof-root-cause-and-plan.md)); still samples in game logs have read up to 10.3
m/s², which is not a controlled test.

### P7. A new unit (about 10 minutes)

1. **USB census 5/5** (`lsusb`: 04b4:6504, 04b4:6506, 045e:0659, 03f0:0580, 0bda:4c15). Suspect the cable and port
   before the unit ([22](22-cable-connector-diagnosis.md)).
2. Start with the launcher defaults. Check `Using builder wmr`, `Reading left/right controller config`, and the
   factory calibration lines with `det=1.000000`.
3. Sticks ([P5](#p5-sticks)).
4. Worn, 2 minutes: head rotation is immediate; a figure of eight with each controller returns to the start; the axes
   match the motion.
5. Floor and eye distance ([P1](#p1-floor-height), [P3](#p3-eye-distance)).

Batteries are per cell, not per unit ([46](46-battery-management.md)).

## Pending, in order of expected benefit

The order is a judgement, not a measurement.

1. **Floor height**: run P1 and confirm it in the headset. Setting the floor at recentre exists ([P2](#p2-recentre)), but
   nothing in this repository triggers it.
2. **Controller IMU at rest** (P6), with the hand named in the log. If the accelerometer reading is confirmed high, a
   six-orientation bias and scale fit; this needs code to log, fit and apply.
3. **Hand pose**: position and all three angles, per wearer and game.
4. **Eye distance**: check P3 worn, then use the slider value in the driver. Small for eyes near 63 mm.
5. **Per-eye alignment**: read the factory eye rotations; if they are not negligible, apply them and check a straight
   grid through the lens.
6. **Camera half-pixel**: offline replay of the same recording with and without -0.5 on `cx`/`cy`, on the SLAM path only
   (controller tracking already uses the same pixel convention as the factory values).
7. **Camera and camera-IMU calibration against a target** (Basalt's `basalt_calibrate` and `basalt_calibrate_imu`).
8. **Gyro scale** on a turntable ([38](38-turntable-test-fixture.md)) and IMU drift over temperature.
9. **Play-space boundary** (safety, not tracking quality).
